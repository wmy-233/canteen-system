package com.canteen.service.impl;

import com.canteen.common.BizException;
import com.canteen.common.PageResult;
import com.canteen.common.SecurityUtil;
import com.canteen.dto.OrderCreateDTO;
import com.canteen.entity.Dish;
import com.canteen.entity.OrderInfo;
import com.canteen.entity.Rider;
import com.canteen.entity.Stall;
import com.canteen.mapper.CouponMapper;
import com.canteen.mapper.DishMapper;
import com.canteen.mapper.OrderInfoMapper;
import com.canteen.mapper.OrderItemMapper;
import com.canteen.mapper.RiderMapper;
import com.canteen.mapper.StallMapper;
import com.canteen.mapper.UserCouponMapper;
import com.canteen.service.OrderService;
import com.canteen.service.OrderTxService;
import com.canteen.service.RedisStockService;
import com.canteen.service.RedisSupport;
import com.canteen.vo.CouponVO;
import com.canteen.vo.DishVO;
import com.canteen.vo.OrderCreateVO;
import com.canteen.vo.OrderItemVO;
import com.canteen.vo.OrderVO;
import com.github.pagehelper.PageHelper;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.redisson.client.codec.StringCodec;
import org.springframework.stereotype.Service;

import java.math.BigDecimal;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.function.Supplier;
import java.util.stream.Collectors;

/**
 * 订单实现：防超卖三重保险 + 跨档口原子批量下单
 *
 * 1) Redis DECR 预减库存（结果 < 0 直接"已抢完"，不穿透数据库）
 * 2) Redisson 分布式锁（菜品维度，按 id 排序防死锁）
 * 3) MySQL 条件更新（WHERE daily_stock >= 数量，影响行数=0 回滚）
 * Redis 不可用时自动降级，数据库条件更新依旧零超卖。
 */
@Slf4j
@Service
@RequiredArgsConstructor
public class OrderServiceImpl implements OrderService {

    private static final SecureRandom RANDOM = new SecureRandom();
    /** 配送到寝室的跑腿费（担保交易：下单冻结，送达后结算给校园配送员） */
    private static final BigDecimal DELIVERY_FEE = new BigDecimal("2.00");

    private final DishMapper dishMapper;
    private final StallMapper stallMapper;
    private final OrderInfoMapper orderInfoMapper;
    private final OrderItemMapper orderItemMapper;
    private final RiderMapper riderMapper;
    private final CouponMapper couponMapper;
    private final UserCouponMapper userCouponMapper;
    private final OrderTxService orderTxService;
    private final RedisStockService redisStockService;
    private final RedisSupport redisSupport;
    private final com.canteen.common.MessageSender messageSender;

    @Override
    public OrderCreateVO create(OrderCreateDTO dto) {
        Long userId = SecurityUtil.getUserId();
        OrderTxService.OrderContext ctx = prepare(dto, userId, true);

        // 第一重：Redis 预减库存（仅限量菜）
        List<Dish> limited = limitedDishes(ctx.dishes);
        List<Long> preDecreased = new ArrayList<>();
        for (Dish dish : limited) {
            int qty = quantityOf(dto, dish.getId());
            if (!redisStockService.tryDecrease(dish.getId(), qty)) {
                for (Long id : preDecreased) {
                    redisStockService.restore(id, quantityOf(dto, id));
                }
                String name = ctx.dishes.stream().filter(d -> d.getId().equals(dish.getId()))
                        .map(DishVO::getName).findFirst().orElse("菜品");
                throw new BizException("《" + name + "》已抢完");
            }
            preDecreased.add(dish.getId());
        }

        // 第二重锁 + 第三重条件更新（事务内）
        List<Long> lockIds = limited.stream().map(Dish::getId)
                .sorted(Comparator.naturalOrder()).collect(Collectors.toList());
        OrderInfo order;
        try {
            order = runWithLocks(lockIds, 0, () -> orderTxService.createOrderInTransaction(
                    userId, dto, ctx.dishes, null,
                    ctx.couponUserCouponId, ctx.total, ctx.discount, ctx.pay, ctx.deliveryFee));
        } catch (RuntimeException e) {
            for (Long id : preDecreased) {
                redisStockService.restore(id, quantityOf(dto, id));
            }
            if (e instanceof BizException) throw (BizException) e;
            log.error("下单事务失败: userId={}, 原因: {}", userId, e.getMessage(), e);
            throw e;
        }

        addRankScores(ctx);
        OrderCreateVO vo = toVO(order, ctx);
        log.info("下单成功: userId={}, orderNo={}, pay={}", userId, order.getOrderNo(), ctx.pay);
        return vo;
    }

    /**
     * 跨档口原子批量下单：所有子单在同一个事务内落库。
     * 前端一次性提交多个档口的 items，任一档口失败 → 全部回滚，
     * 彻底消除"逐单提交导致 A 成功 B 失败、钱付了一半"的问题。
     */
    @Override
    public List<OrderCreateVO> createBatch(List<OrderCreateDTO> dtos) {
        Long userId = SecurityUtil.getUserId();
        if (dtos == null || dtos.isEmpty()) {
            throw new BizException("下单明细不能为空");
        }
        if (dtos.size() > 10) {
            throw new BizException("一次最多提交 10 个档口");
        }
        String batchNo = "B" + LocalDateTime.now().format(java.time.format.DateTimeFormatter.ofPattern("yyyyMMddHHmmss"))
                + String.format("%04d", RANDOM.nextInt(10000));

        // 1. 逐组校验 + 算价 + 选券（纯内存，不落库）
        // 多档口时不自动选券：同一张券不能在同批次里被核销两次
        java.util.Set<Long> usedCoupons = new java.util.HashSet<>();
        List<OrderTxService.OrderContext> contexts = new ArrayList<>();
        for (OrderCreateDTO dto : dtos) {
            if (dto == null) {
                throw new BizException("下单明细不能为空");
            }
            OrderTxService.OrderContext ctx = prepare(dto, userId, dtos.size() == 1);
            if (ctx.couponUserCouponId != null && !usedCoupons.add(ctx.couponUserCouponId)) {
                ctx = new OrderTxService.OrderContext(ctx.dto, ctx.dishes, null,
                        ctx.total, BigDecimal.ZERO, ctx.total.add(ctx.deliveryFee), ctx.deliveryFee);
            }
            contexts.add(ctx);
        }

        // 2. Redis 预减按 dishId 聚合（跨组同一道菜只初始化一次）
        Map<Long, Integer> need = new LinkedHashMap<>();
        for (OrderTxService.OrderContext ctx : contexts) {
            for (Dish dish : limitedDishes(ctx.dishes)) {
                need.merge(dish.getId(), quantityOf(ctx.dto, dish.getId()), Integer::sum);
            }
        }
        List<Long> preDecreased = new ArrayList<>();
        for (Map.Entry<Long, Integer> e : need.entrySet()) {
            if (!redisStockService.tryDecrease(e.getKey(), e.getValue())) {
                for (Long id : preDecreased) {
                    redisStockService.restore(id, need.get(id));
                }
                throw new BizException("部分菜品已抢完，请检查购物车库存后重试");
            }
            preDecreased.add(e.getKey());
        }

        // 3. 所有菜加一把锁，一个事务创建全部子单
        List<Long> lockIds = need.keySet().stream().sorted(Comparator.naturalOrder())
                .collect(Collectors.toList());
        List<OrderInfo> orders;
        try {
            orders = runWithLocks(lockIds, 0, () ->
                    orderTxService.createBatchInTransaction(userId, contexts, batchNo));
        } catch (RuntimeException ex) {
            for (Long id : preDecreased) {
                redisStockService.restore(id, need.get(id));
            }
            if (ex instanceof BizException) throw (BizException) ex;
            log.error("批量下单事务失败: userId={}, batch={}, 原因: {}", userId, batchNo, ex.getMessage(), ex);
            throw ex;
        }

        // 4. 热销榜加分
        for (OrderTxService.OrderContext ctx : contexts) {
            addRankScores(ctx);
        }
        List<OrderCreateVO> result = new ArrayList<>();
        for (int i = 0; i < orders.size(); i++) {
            result.add(toVO(orders.get(i), contexts.get(i)));
        }
        log.info("批量下单成功: userId={}, batch={}, 子单数={}", userId, batchNo, result.size());
        return result;
    }

    /** 校验 + 算价 + 选券，供单笔与批量共用 */
    private OrderTxService.OrderContext prepare(OrderCreateDTO dto, Long userId, boolean allowAutoCoupon) {
        List<OrderCreateDTO.Item> items = dto.getItems();
        if (items == null || items.isEmpty()) {
            throw new BizException("下单明细不能为空");
        }
        if (items.size() > 99) {
            throw new BizException("单笔订单菜品过多");
        }
        Set<Long> seenDishIds = new HashSet<>();
        for (OrderCreateDTO.Item item : items) {
            if (item == null || item.getDishId() == null || item.getQuantity() == null) {
                throw new BizException("下单参数不完整");
            }
            if (item.getQuantity() < 1 || item.getQuantity() > 99) {
                throw new BizException("单品数量必须在 1 到 99 之间");
            }
            if (!seenDishIds.add(item.getDishId())) {
                throw new BizException("同一菜品请勿重复添加，请修改数量后下单");
            }
        }
        if (dto.getDeliveryType() == null) {
            dto.setDeliveryType(0);
        }
        if (dto.getDeliveryType() != 0 && dto.getDeliveryType() != 1 && dto.getDeliveryType() != 2) {
            throw new BizException("就餐方式非法");
        }
        if (dto.getDeliveryType() == 1 && dto.getDeliveryLocation() != null
                && dto.getDeliveryLocation().trim().length() > 100) {
            throw new BizException("送达地点过长");
        }

        // 菜品校验：在售、同档口、档口营业
        List<Long> dishIds = items.stream().map(OrderCreateDTO.Item::getDishId)
                .distinct().collect(Collectors.toList());
        List<DishVO> dishes = dishMapper.selectByIds(dishIds);
        if (dishes.size() != dishIds.size()) {
            throw new BizException("存在无效或已删除的菜品");
        }
        Long stallId = dishes.get(0).getStallId();
        for (DishVO dish : dishes) {
            if (dish.getStatus() == null || dish.getStatus() != 1) {
                throw new BizException("《" + dish.getName() + "》已下架");
            }
            if (!dish.getStallId().equals(stallId)) {
                throw new BizException("跨档口商品不能一起下单，请分开提交");
            }
            // 限量菜以 is_limited 为准：卖完后 daily_stock=0 但仍是限量菜，必须拦截
            if (isLimited(dish)) {
                int stock = dish.getDailyStock() == null ? 0 : dish.getDailyStock();
                if (quantityOf(dto, dish.getId()) > stock) {
                    throw new BizException(stock <= 0 ? "《" + dish.getName() + "》已售罄"
                            : "《" + dish.getName() + "》库存不足");
                }
            }
        }
        Stall stall = stallMapper.selectById(stallId);
        if (stall == null) throw new BizException("档口不存在");
        if (stall.getStatus() != 1) throw new BizException("档口未营业，不可下单");

        // 算价
        BigDecimal total = BigDecimal.ZERO;
        for (DishVO dish : dishes) {
            total = total.add(dish.getPrice().multiply(BigDecimal.valueOf(quantityOf(dto, dish.getId()))));
        }

        // 选券：手动优先，否则自动匹配最高可用券；同时反查 user_coupon 记录ID完成真正的核销
        CouponVO coupon;
        Long couponRecordId;
        if (dto.getCouponId() != null) {
            coupon = userCouponMapper.selectMine(userId).stream()
                    .filter(c -> c.getId().equals(dto.getCouponId()))
                    .findFirst()
                    .orElseThrow(() -> new BizException("优惠券不存在"));
            validateCouponStatus(coupon, total);
            couponRecordId = userCouponMapper.selectUnusedRecordId(userId, coupon.getId());
            if (couponRecordId == null) throw new BizException("优惠券不可用");
        } else if (allowAutoCoupon) {
            coupon = couponMapper.selectBestForUser(userId, total);
            couponRecordId = coupon == null ? null : userCouponMapper.selectUnusedRecordId(userId, coupon.getId());
        } else {
            coupon = null;
            couponRecordId = null;
        }
        BigDecimal discount = coupon != null ? coupon.getAmount() : BigDecimal.ZERO;
        // 优惠券只抵扣菜品金额，不抵扣跑腿费；跑腿费先由平台担保冻结
        BigDecimal deliveryFee = (dto.getDeliveryType() != null && dto.getDeliveryType() == 1)
                ? DELIVERY_FEE : BigDecimal.ZERO;
        BigDecimal pay = total.subtract(discount).max(BigDecimal.ZERO).add(deliveryFee);
        if (total.compareTo(BigDecimal.ZERO) <= 0 || pay.compareTo(BigDecimal.ZERO) < 0) {
            throw new BizException("订单金额异常，请检查菜品价格后重试");
        }

        return new OrderTxService.OrderContext(dto, dishes, couponRecordId, total, discount, pay, deliveryFee);
    }

    @Override
    public PageResult<OrderVO> myOrders(Integer status, Integer pageNum, Integer pageSize) {
        Long userId = SecurityUtil.getUserId();
        pageNum = pageNum == null ? 1 : pageNum;
        pageSize = pageSize == null ? 10 : pageSize;
        PageHelper.startPage(pageNum, pageSize);
        List<OrderVO> list = orderInfoMapper.selectPageByUser(userId, status);
        fillItems(list);
        return PageResult.build(list, pageNum, pageSize);
    }

    @Override
    public OrderVO detail(Long orderId) {
        OrderVO vo = orderInfoMapper.selectVoById(orderId);
        if (vo == null) throw new BizException("订单不存在");
        Long userId = SecurityUtil.getUserId();
        if (!userId.equals(vo.getUserId())) throw new BizException("订单不存在");
        vo.setItems(orderItemMapper.selectByOrderId(orderId).stream()
                .map(this::toItemVo).collect(Collectors.toList()));
        return vo;
    }

    @Override
    public void cancel(Long orderId) {
        Long userId = SecurityUtil.getUserId();
        OrderInfo order = orderInfoMapper.selectById(orderId);
        if (order == null || !order.getUserId().equals(userId)) throw new BizException("订单不存在");
        if (order.getStatus() != 0) throw new BizException("仅待处理的订单可取消");
        if (order.getDeliveryType() != null && order.getDeliveryType() == 1
                && order.getDeliveryStatus() != null && order.getDeliveryStatus() >= 1) {
            throw new BizException("配送单已指派配送员，请联系管理员取消");
        }
        orderTxService.cancelOrderInTransaction(order);
        log.info("取消订单并退款: userId={}, orderNo={}", userId, order.getOrderNo());
    }

    @Override
    public PageResult<OrderVO> ordersForMerchant(Long merchantUserId, Integer status,
                                                 Integer pageNum, Integer pageSize) {
        List<Long> stallIds = stallMapper.selectByMerchantUserId(merchantUserId).stream()
                .map(Stall::getId).collect(Collectors.toList());
        if (stallIds.isEmpty()) throw new BizException("您还没有档口");
        pageNum = pageNum == null ? 1 : pageNum;
        pageSize = pageSize == null ? 10 : pageSize;
        PageHelper.startPage(pageNum, pageSize);
        List<OrderVO> list = orderInfoMapper.selectPageByStallIds(stallIds, status);
        fillItems(list);
        return PageResult.build(list, pageNum, pageSize);
    }

    @Override
    public void acceptDelivery(Long merchantUserId, Long orderId) {
        OrderInfo order = requireMerchantOrder(merchantUserId, orderId);
        if (order.getDeliveryType() == null || order.getDeliveryType() != 1) {
            throw new BizException("仅配送单需要商家接单");
        }
        if (orderInfoMapper.acceptByMerchant(orderId) == 0) {
            throw new BizException("订单状态已变化，接单失败");
        }
        messageSender.send(order.getUserId(), "商家已接单，配送员可抢单 🍳",
                "订单 " + order.getOrderNo() + " 已被档口接单，配送员现在可以抢单；商家出餐后即可送达",
                com.canteen.common.MessageSender.TYPE_ORDER);
        log.info("商家接单: orderId={}, operator={}", orderId, merchantUserId);
    }

    @Override
    public void readyDelivery(Long merchantUserId, Long orderId) {
        OrderInfo order = requireMerchantOrder(merchantUserId, orderId);
        if (order.getDeliveryType() == null || order.getDeliveryType() != 1) {
            throw new BizException("仅配送单需要商家出餐");
        }
        if (orderInfoMapper.readyByMerchant(orderId) == 0) {
            throw new BizException("请先接单再出餐，或订单状态已变化");
        }
        messageSender.send(order.getUserId(), "商家已出餐，等待送达 🛵",
                "订单 " + order.getOrderNo() + " 商家已出餐，配送员取餐后即可送达你填写的地点",
                com.canteen.common.MessageSender.TYPE_ORDER);
        if (order.getRiderId() != null) {
            Rider rider = riderMapper.selectById(order.getRiderId());
            if (rider != null) {
                messageSender.send(rider.getUserId(), "商家已出餐，可以取餐送达 🛵",
                        "订单 " + order.getOrderNo() + " 商家已出餐，请到档口取餐后点「标记送达」",
                        com.canteen.common.MessageSender.TYPE_DELIVERY);
            }
        }
        log.info("商家出餐: orderId={}, operator={}", orderId, merchantUserId);
    }

    /** 商家侧通用归属校验：订单必须属于该商家的档口 */
    private OrderInfo requireMerchantOrder(Long merchantUserId, Long orderId) {
        OrderInfo order = orderInfoMapper.selectById(orderId);
        if (order == null) throw new BizException("订单不存在");
        Stall stall = stallMapper.selectById(order.getStallId());
        if (stall == null || !stall.getMerchantUserId().equals(merchantUserId)) {
            log.warn("商家越权操作被拦截: orderId={}, operator={}", orderId, merchantUserId);
            throw new BizException("只能操作本档口订单");
        }
        return order;
    }

    @Override
    public void verify(Long merchantUserId, Long orderId) {
        verify(merchantUserId, orderId, null);
    }

    @Override
    public void verify(Long merchantUserId, Long orderId, String scanPayload) {
        OrderInfo order = orderInfoMapper.selectById(orderId);
        if (order == null) throw new BizException("订单不存在");
        Stall stall = stallMapper.selectById(order.getStallId());
        if (stall == null || !stall.getMerchantUserId().equals(merchantUserId)) {
            log.warn("核销越权被拦截: orderId={}, operator={}", orderId, merchantUserId);
            throw new BizException("只能核销本档口订单");
        }
        if (order.getDeliveryType() != null && order.getDeliveryType() == 1) {
            throw new BizException("配送单由校园配送员流转，无需档口核销");
        }
        if (order.getPickupCode() == null || order.getPickupCode().trim().isEmpty()) {
            throw new BizException("订单无有效取餐码，无法核销");
        }
        if (scanPayload != null && !scanPayload.trim().isEmpty()) {
            validateScanPayload(order, scanPayload.trim());
        }
        if (orderInfoMapper.updateStatusConditional(orderId, 0, 1) == 0) {
            throw new BizException("订单状态已变化，核销失败");
        }
        messageSender.send(order.getUserId(), "你的订单已出餐 ✅",
                "档口已完成订单 " + order.getOrderNo() + "，取餐码 "
                        + order.getPickupCode() + "，请在取餐处出示该码",
                com.canteen.common.MessageSender.TYPE_ORDER);
        log.info("核销出餐: orderId={}, 取餐码={}, operator={}, 扫码校验={}", orderId,
                order.getPickupCode(), merchantUserId, scanPayload != null);
    }

    /**
     * 服务端校验：既接受学生端二维码完整载荷，也接受商家手输的 4 位取餐码。
     * 完整载荷格式：CANTEEN|订单号|取餐码|过期时间戳（允许 60 秒时钟偏差）
     */
    private void validateScanPayload(OrderInfo order, String payload) {
        // 扫码枪/手工直接输入取餐码：只要与本单一致即可出餐
        if (!payload.contains("|")) {
            if (!payload.equalsIgnoreCase(order.getPickupCode())) {
                throw new BizException("取餐码与本单不匹配");
            }
            return;
        }
        String[] parts = payload.split("\\|", -1);
        if (parts.length != 4 || !"CANTEEN".equals(parts[0])) {
            throw new BizException("二维码格式不正确");
        }
        if (!order.getOrderNo().equals(parts[1]) || !order.getPickupCode().equals(parts[2])) {
            throw new BizException("二维码与当前订单不匹配");
        }
        long expire;
        try {
            expire = Long.parseLong(parts[3]);
        } catch (NumberFormatException e) {
            throw new BizException("二维码已损坏");
        }
        long now = System.currentTimeMillis();
        if (expire < now || expire > now + 6 * 60 * 1000L) {
            throw new BizException("二维码已过期或有效期异常，请让学生重新出示");
        }
    }

    // ---------------- internal ----------------

    /** 限量菜判定：以 is_limited=1 为准，max(daily_stock,0) 为剩余量（卖完后仍走条件更新，natural 0 拦截） */
    private boolean isLimited(DishVO dish) {
        return dish.getIsLimited() != null && dish.getIsLimited() == 1;
    }

    private List<Dish> limitedDishes(List<DishVO> dishes) {
        return dishes.stream().filter(this::isLimited)
                .map(d -> {
                    Dish e = new Dish();
                    e.setId(d.getId());
                    e.setDailyStock(d.getDailyStock() == null ? 0 : d.getDailyStock());
                    return e;
                }).collect(Collectors.toList());
    }

    private OrderCreateVO toVO(OrderInfo order, OrderTxService.OrderContext ctx) {
        OrderCreateVO vo = new OrderCreateVO();
        vo.setOrderId(order.getId());
        vo.setOrderNo(order.getOrderNo());
        vo.setPickupCode(order.getPickupCode());
        vo.setTotalAmount(ctx.total);
        vo.setDiscountAmount(ctx.discount);
        vo.setPayAmount(ctx.pay);
        vo.setDeliveryFee(ctx.deliveryFee);
        vo.setDeliveryLocation(order.getDeliveryLocation());
        vo.setDeliveryType(order.getDeliveryType());
        return vo;
    }

    private void addRankScores(OrderTxService.OrderContext ctx) {
        for (DishVO dish : ctx.dishes) {
            try {
                addScoreForRank(dish.getId(), quantityOf(ctx.dto, dish.getId()));
            } catch (Exception ignored) {
            }
        }
    }

    private void validateCouponStatus(CouponVO coupon, BigDecimal total) {
        if (coupon.getStatus() == null || coupon.getStatus() != 1) {
            throw new BizException("优惠券已停发");
        }
        if (coupon.getExpireTime() != null && coupon.getExpireTime().isBefore(LocalDateTime.now())) {
            throw new BizException("优惠券已过期");
        }
        if (coupon.getThreshold().compareTo(total) > 0) {
            throw new BizException("未达到满减门槛（需满 " + coupon.getThreshold() + " 元）");
        }
    }

    private void addScoreForRank(Long dishId, int quantity) {
        if (!redisSupport.isAvailable()) return;
        // StringCodec：成员为菜品 ID 明文，与种子数据及读侧口径一致（勿用默认 Kryo codec）
        redisSupport.getClient().getScoredSortedSet(DishServiceImpl.RANK_KEY, StringCodec.INSTANCE)
                .addScore(String.valueOf(dishId), quantity);
    }

    /** 多把 Redisson 锁按序获取（降级时直跑） */
    private <T> T runWithLocks(List<Long> lockIds, int index, Supplier<T> action) {
        if (index >= lockIds.size()) return action.get();
        Long dishId = lockIds.get(index);
        return redisSupport.withLock("lock:dish:stock:" + dishId, 8,
                () -> runWithLocks(lockIds, index + 1, action));
    }

    private Integer quantityOf(OrderCreateDTO dto, Long dishId) {
        for (OrderCreateDTO.Item item : dto.getItems()) {
            if (item.getDishId().equals(dishId)) return item.getQuantity();
        }
        return 0;
    }

    private void fillItems(List<OrderVO> orders) {
        for (OrderVO order : orders) {
            order.setItems(orderItemMapper.selectByOrderId(order.getId()).stream()
                    .map(this::toItemVo).collect(Collectors.toList()));
        }
    }

    private OrderItemVO toItemVo(com.canteen.entity.OrderItem item) {
        OrderItemVO vo = new OrderItemVO();
        vo.setId(item.getId());
        vo.setDishId(item.getDishId());
        vo.setDishName(item.getDishName());
        vo.setImage(item.getImage());
        vo.setPrice(item.getPrice());
        vo.setQuantity(item.getQuantity());
        vo.setSubtotal(item.getPrice().multiply(BigDecimal.valueOf(item.getQuantity())));
        return vo;
    }
}
