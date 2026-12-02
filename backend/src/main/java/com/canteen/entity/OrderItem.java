package com.canteen.entity;

import lombok.Data;

import java.math.BigDecimal;

/**
 * 订单明细实体：菜名/价格为下单时快照（防改价影响历史订单）
 */
@Data
public class OrderItem {

    private Long id;

    private Long orderId;

    private Long dishId;

    /** 菜名快照 */
    private String dishName;

    /** 菜品图片（关联 dish 表查询，不落库） */
    private String image;

    /** 价格快照 */
    private BigDecimal price;

    private Integer quantity;

    /** 下单时是否限量菜：退款时据此决定是否补库存 */
    private Integer limited;
}
