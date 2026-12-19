package com.canteen.task;

import lombok.AllArgsConstructor;
import lombok.Data;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.jdbc.support.KeyHolder;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

import java.math.BigDecimal;
import java.sql.PreparedStatement;
import java.sql.Statement;
import java.sql.Timestamp;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.Set;
import java.util.concurrent.atomic.AtomicBoolean;

/**
 * 演示数据自动补齐器（答辩演示用）。
 *
 * <p>统计接口全部查真实订单表，因此这里只往 order_info / order_item 写入真实订单行，
 * 不伪造任何接口返回值；学生端当天新下的单会与这些历史单一起正常出现在商家/管理端。</p>
 *
 * <p>启动时重建最近 30 天数据；之后每小时检查一次，跨过 0 点会自动补当天订单，
 * 所以即使后端从答辩前一天一直开着，答辩当天（如 20/21 号）趋势图也有数据。</p>
 *
 * <p>只处理 DEMOSTAT 前缀的订单，学生真实下单不受影响。
 * 可通过 application.yml 的 {@code canteen.demo.enabled} 关闭。</p>
 */
@Slf4j
@Component
@RequiredArgsConstructor
@ConditionalOnProperty(name = "canteen.demo.enabled", havingValue = "true")
public class DemoDataInitializer implements ApplicationRunner {

    private static final String PREFIX = "DEMOSTAT";
    private static final int DAYS = 30;

    private final JdbcTemplate jdbcTemplate;
    private final PlatformTransactionManager txManager;
    private final AtomicBoolean running = new AtomicBoolean(false);

    @Override
    public void run(ApplicationArguments args) {
        execute(true, "启动补齐");
    }

    /** 每小时第 5 分钟补一次：跨天当天自动有数据，不用手动跑脚本 */
    @Scheduled(cron = "${canteen.demo.cron:0 5 * * * ?}")
    public void topUp() {
        execute(false, "定时补齐");
    }

    private void execute(boolean rebuild, String scene) {
        if (!running.compareAndSet(false, true)) {
            log.warn("[演示数据] {}仍在执行，本次跳过", scene);
            return;
        }
        try {
            int[] result = new TransactionTemplate(txManager).execute(status -> ensureRecent(rebuild));
            if (result[0] > 0) {
                log.info("[演示数据] {}：新增 {} 单 / {} 条明细", scene, result[0], result[1]);
            }
        } catch (Exception e) {
            // 演示数据只是锦上添花：任何异常都不能影响系统正常运行
            log.warn("[演示数据] {}跳过（不影响系统运行）: {}", scene, e.getMessage());
        } finally {
            running.set(false);
        }
    }

    /**
     * @param rebuild true=启动时先清空演示单按当天日期重建；false=只补缺失日期，保留已有订单状态
     */
    private int[] ensureRecent(boolean rebuild) {
        List<Long> studentIds = jdbcTemplate.queryForList(
                "SELECT id FROM `user` WHERE username = 'student' LIMIT 1", Long.class);
        Long studentId = studentIds.isEmpty() ? null : studentIds.get(0);
        List<Map<String, Object>> stallRows = jdbcTemplate.queryForList(
                "SELECT DISTINCT s.id FROM stall s JOIN dish d ON d.stall_id = s.id AND d.status = 1 " +
                        "WHERE s.status = 1 ORDER BY s.id");
        if (studentId == null || stallRows.isEmpty()) {
            log.warn("[演示数据] 未找到学生账号或营业档口，跳过补齐");
            return new int[]{0, 0};
        }

        if (rebuild) {
            jdbcTemplate.update("DELETE FROM order_item WHERE order_id IN " +
                    "(SELECT id FROM order_info WHERE order_no LIKE ?)", PREFIX + "%");
            jdbcTemplate.update("DELETE FROM order_info WHERE order_no LIKE ?", PREFIX + "%");
        }

        // 已有订单号不重复插入：定时补齐不会重置商家已核销/取消的演示单
        Set<String> existing = new HashSet<>(jdbcTemplate.queryForList(
                "SELECT order_no FROM order_info WHERE order_no LIKE ?", String.class, PREFIX + "%"));

        int orderCount = 0;
        int itemCount = 0;
        for (Map<String, Object> row : stallRows) {
            long stallId = ((Number) row.get("id")).longValue();
            List<DishRow> dishes = jdbcTemplate.query(
                    "SELECT id, name, price, is_limited AS limited FROM dish WHERE stall_id = ? AND status = 1 ORDER BY id",
                    (rs, n) -> new DishRow(rs.getLong("id"), rs.getString("name"),
                            rs.getBigDecimal("price"), rs.getInt("limited")), stallId);
            if (dishes.isEmpty()) {
                continue;
            }

            for (int back = DAYS - 1; back >= 0; back--) {
                LocalDate date = LocalDate.now().minusDays(back);
                int slots = 3 + ((back + (int) stallId) % 3);
                for (int slot = 1; slot <= slots; slot++) {
                    String orderNo = PREFIX + date.format(DateTimeFormatter.BASIC_ISO_DATE)
                            + String.format("%02d", stallId) + String.format("%02d", slot);
                    if (existing.contains(orderNo)) {
                        continue;
                    }

                    Random rnd = new Random(date.toEpochDay() * 1000 + stallId * 100 + slot);
                    LocalDateTime createTime = back == 0 ? todayTime(rnd) : mealTime(date, rnd);
                    // 今天留一单待取餐，方便商家看板演示；历史少量取消单，其余已完成
                    int status = back == 0 && slot == 1 ? 0
                            : (back > 0 && rnd.nextInt(12) == 0 ? 2 : 1);

                    List<DishRow> picked = new ArrayList<>(dishes);
                    Collections.shuffle(picked, rnd);
                    int pickCount = Math.min(picked.size(), 2 + rnd.nextInt(2));
                    List<Object[]> items = new ArrayList<>();
                    BigDecimal total = BigDecimal.ZERO;
                    for (int i = 0; i < pickCount; i++) {
                        DishRow dish = picked.get(i);
                        int quantity = 1 + rnd.nextInt(2);
                        total = total.add(dish.price.multiply(BigDecimal.valueOf(quantity)));
                        items.add(new Object[]{dish.id, dish.name, dish.price, quantity, dish.limited});
                    }

                    String batchNo = PREFIX + "-BATCH-" + date + "-" + stallId + "-" + slot;
                    String pickupCode = "S" + stallId + String.format("%02d", date.getDayOfMonth())
                            + String.format("%02d", slot);

                    long orderId = insertOrder(orderNo, studentId, stallId, total, batchNo,
                            pickupCode, status, createTime);
                    for (Object[] item : items) {
                        jdbcTemplate.update("INSERT INTO order_item " +
                                        "(order_id, dish_id, dish_name, price, quantity, limited) " +
                                        "VALUES (?, ?, ?, ?, ?, ?)",
                                orderId, item[0], item[1], item[2], item[3], item[4]);
                        itemCount++;
                    }
                    existing.add(orderNo);
                    orderCount++;
                }
            }
        }
        return new int[]{orderCount, itemCount};
    }

    private long insertOrder(String orderNo, long studentId, long stallId, BigDecimal total,
                             String batchNo, String pickupCode, int status, LocalDateTime createTime) {
        KeyHolder keyHolder = new GeneratedKeyHolder();
        jdbcTemplate.update(connection -> {
            PreparedStatement ps = connection.prepareStatement(
                    "INSERT INTO order_info (order_no, user_id, stall_id, total_amount, discount_amount, " +
                            "pay_amount, delivery_fee, user_coupon_id, batch_no, pickup_code, status, " +
                            "delivery_type, rider_id, delivery_status, delivery_location, create_time, update_time) " +
                            "VALUES (?, ?, ?, ?, 0, ?, 0, NULL, ?, ?, ?, 0, NULL, NULL, NULL, ?, ?)",
                    Statement.RETURN_GENERATED_KEYS);
            ps.setString(1, orderNo);
            ps.setLong(2, studentId);
            ps.setLong(3, stallId);
            ps.setBigDecimal(4, total);
            ps.setBigDecimal(5, total);
            ps.setString(6, batchNo);
            ps.setString(7, pickupCode);
            ps.setInt(8, status);
            ps.setTimestamp(9, Timestamp.valueOf(createTime));
            ps.setTimestamp(10, Timestamp.valueOf(createTime));
            return ps;
        }, keyHolder);
        Number key = keyHolder.getKey();
        if (key == null) {
            throw new IllegalStateException("订单插入后未返回主键: " + orderNo);
        }
        return key.longValue();
    }

    /** 今日订单放在当天 00:01 ~ 当前时刻之间，绝不出现未来时间 */
    private LocalDateTime todayTime(Random rnd) {
        LocalDateTime now = LocalDateTime.now();
        LocalDateTime start = now.toLocalDate().atStartOfDay().plusMinutes(1);
        long span = ChronoUnit.MINUTES.between(start, now);
        return span <= 1 ? start : now.minusMinutes(rnd.nextInt((int) span));
    }

    /** 历史订单分布在午餐/晚餐两个高峰，让趋势和时段更真实 */
    private LocalDateTime mealTime(LocalDate date, Random rnd) {
        LocalTime t = rnd.nextBoolean()
                ? LocalTime.of(11, 0).plusMinutes(10 + rnd.nextInt(130))
                : LocalTime.of(17, 0).plusMinutes(10 + rnd.nextInt(130));
        return date.atTime(t);
    }

    @Data
    @AllArgsConstructor
    private static class DishRow {
        private final long id;
        private final String name;
        private final BigDecimal price;
        private final int limited;
    }
}
