package com.canteen.entity;

import lombok.Data;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;

/**
 * 订单主表实体（含取餐码、状态机与配送三列）
 */
@Data
public class OrderInfo {

    private Long id;

    /** 订单号 CT+时间戳+随机 */
    private String orderNo;

    /** 下单学生 */
    private Long userId;

    /** 档口 */
    private Long stallId;

    private BigDecimal totalAmount;

    private BigDecimal discountAmount;

    private BigDecimal payAmount;

    /** 跑腿费：下单时收取并冻结在平台，送达后结算给配送员 */
    private BigDecimal deliveryFee;

    /** 下单核销的 user_coupon 记录ID（精确退券） */
    private Long userCouponId;

    /** 批量下单批次号（跨档口原子下单） */
    private String batchNo;

    /** 取餐码（自取单） */
    private String pickupCode;

    /** 取餐码所属日期（当日档口内唯一，跨天可复用） */
    private LocalDate pickupDate;

    /** 0待取餐/待处理 1已完成 2已取消 */
    private Integer status;

    /** 配送单商家备餐：0待接单 1已接单备餐中 2已出餐待抢单（自取/堂食恒为2） */
    private Integer merchantStatus;

    /** 0自取 1配送 */
    private Integer deliveryType;

    /** 配送骑手（自取单为 NULL） */
    private Long riderId;

    /** 0未分配 1配送中 2已送达（自取单为 NULL） */
    private Integer deliveryStatus;

    /** 校内送达地点（宿舍楼/图书馆/教学楼等） */
    private String deliveryLocation;

    private LocalDateTime createTime;

    private LocalDateTime updateTime;
}
