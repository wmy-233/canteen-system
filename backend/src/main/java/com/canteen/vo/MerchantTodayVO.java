package com.canteen.vo;

import lombok.Data;

import java.math.BigDecimal;
import java.util.List;

/**
 * 商家经营首页「今日」概览：全部从订单表实时聚合，不依赖前端翻页筛选。
 */
@Data
public class MerchantTodayVO {

    /** 今日有效营业额（不含已取消） */
    private BigDecimal turnover;

    /** 今日订单数（含已完成/待处理/取消） */
    private Integer orderCount;

    /** 今日已完成单数 */
    private Integer doneCount;

    /** 今日取消单数 */
    private Integer cancelCount;

    /** 最新 6 单（带菜品明细），供「实时订单」表格展示 */
    private List<OrderVO> recent;
}
