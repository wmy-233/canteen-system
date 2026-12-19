-- 修正第一次通过 PowerShell 管道导入时被转成 "?" 的中文字段。
-- 用 docker cp 传进容器后 SOURCE，避免宿主 shell 编码影响。
USE canteen;
SET NAMES utf8mb4;

START TRANSACTION;

-- 订单明细菜名
UPDATE order_item oi
JOIN order_info o ON o.id = oi.order_id
SET oi.dish_name = CASE oi.dish_id
    WHEN 1 THEN '宫保鸡丁'
    WHEN 2 THEN '辣椒炒肉'
    WHEN 8 THEN '牛肉拉面'
    WHEN 12 THEN '烤肠'
END
WHERE o.order_no LIKE 'CTDEMO%'
  AND oi.dish_id IN (1, 2, 8, 12);

-- 配送地点
UPDATE order_info
SET delivery_location = CASE order_no
    WHEN 'CTDEMORID01' THEN '北区宿舍 3 栋 301'
    WHEN 'CTDEMORID02' THEN '南区食堂门口取餐点'
    WHEN 'CTDEMORID03' THEN '图书馆东门'
    WHEN 'CTDEMORID04' THEN '北区宿舍 5 栋 202'
    WHEN 'CTDEMORID05' THEN '教学楼 A 座大厅'
END
WHERE order_no IN ('CTDEMORID01', 'CTDEMORID02', 'CTDEMORID03', 'CTDEMORID04', 'CTDEMORID05');

-- 优惠券 / 评价 / 投诉 / 消息 / 操作日志
UPDATE coupon
SET name = '满30减6'
WHERE id = 3;

UPDATE review
SET content = '汤浓面筋道，配送也很快'
WHERE order_id = (SELECT id FROM order_info WHERE order_no = 'CTDEMORID04')
  AND dish_id = 8;

UPDATE complaint
SET content = '配送地址填错了一栋，已协调骑手送达。',
    reply = '已联系骑手核对并送达，感谢反馈。',
    verdict = '已协调处理'
WHERE id = 2;

UPDATE sys_message
SET title = '配送单已送达',
    content = '订单 CTDEMORID04 已送达北区宿舍 5 栋 202。'
WHERE id = 38;

UPDATE sys_operation_log
SET module = '管理'
WHERE id = 246;

COMMIT;

SELECT id, name FROM coupon WHERE id = 3;
SELECT id, HEX(dish_name) AS dish_name_hex FROM order_item WHERE id = 157;
SELECT id, delivery_location FROM order_info WHERE order_no = 'CTDEMORID01';
