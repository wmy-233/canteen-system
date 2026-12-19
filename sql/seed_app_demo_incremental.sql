-- 给 Android 演示端补数据的增量脚本（可重复执行，不 TRUNCATE、不删旧数据）
-- 目标：统计页有近 7/30 天趋势；骑手端有待抢单、配送中、已送达和跑腿收入。
-- 提示：近 30 天订单趋势现已由后端启动时的 DemoDataInitializer 自动按当天日期补齐；
--       本脚本主要补充骑手单、评价、投诉、消息等配套演示数据，可按需重复执行。
-- 推荐执行（避免 PowerShell 管道把中文变成 ?）：
--   docker cp sql/seed_app_demo_incremental.sql canteen-mysql:/tmp/seed_app_demo_incremental.sql
--   docker exec canteen-mysql mysql --default-character-set=utf8mb4 -uroot -p123456 canteen -e "SOURCE /tmp/seed_app_demo_incremental.sql;"

USE canteen;
SET NAMES utf8mb4;

START TRANSACTION;

-- ---------------------------------------------------------------------------
-- 1. 近 30 天自取单：每天 2 单，默认 7 天窗口也有 14 单，趋势图不再空。
--    每单必须有 order_item，否则 StatsMapper 的 trend/top-dishes 查不到。
-- ---------------------------------------------------------------------------
INSERT INTO order_info
    (order_no, user_id, stall_id, total_amount, discount_amount, pay_amount,
     delivery_fee, user_coupon_id, batch_no, pickup_code, status, delivery_type,
     rider_id, delivery_status, delivery_location, create_time)
SELECT
    CONCAT('CTDEMO', DATE_FORMAT(day, '%Y%m%d'), LPAD(slot, 2, '0')),
    4,
    IF(slot = 1, 1, 2),
    IF(slot = 1, 23.00, 16.00),
    0.00,
    IF(slot = 1, 23.00, 16.00),
    0.00,
    NULL,
    CONCAT('DEMO-SLOT-', slot),
    CONCAT('D', DATE_FORMAT(day, '%m%d'), LPAD(slot, 2, '0')),
    1,
    0,
    NULL,
    NULL,
    NULL,
    IF(day = CURDATE(),
       NOW() - INTERVAL (slot * 10) MINUTE,
       TIMESTAMP(day, IF(slot = 1, '11:30:00', '17:30:00')))
FROM (
    SELECT DATE_SUB(CURDATE(), INTERVAL (tens.n * 10 + ones.n) DAY) AS day
    FROM (SELECT 0 n UNION ALL SELECT 1 UNION ALL SELECT 2) tens
    CROSS JOIN (
        SELECT 0 n UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4
        UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9
    ) ones
    WHERE tens.n * 10 + ones.n BETWEEN 0 AND 29
) days
CROSS JOIN (SELECT 1 AS slot UNION ALL SELECT 2 AS slot) slots
WHERE NOT EXISTS (
    SELECT 1 FROM order_info existing
    WHERE existing.order_no = CONCAT('CTDEMO', DATE_FORMAT(day, '%Y%m%d'), LPAD(slot, 2, '0'))
);

INSERT INTO order_item (order_id, dish_id, dish_name, price, quantity, limited)
SELECT o.id, m.dish_id, m.dish_name, m.price, m.qty, 0
FROM order_info o
JOIN (
    SELECT 1 AS slot, 1 AS dish_id, '宫保鸡丁' AS dish_name, 12.00 AS price, 1 AS qty
    UNION ALL SELECT 1, 2, '辣椒炒肉', 11.00, 1
    UNION ALL SELECT 2, 8, '牛肉拉面', 13.00, 1
    UNION ALL SELECT 2, 12, '烤肠', 3.00, 1
) m ON o.batch_no = CONCAT('DEMO-SLOT-', m.slot)
WHERE o.order_no LIKE 'CTDEMO%'
  AND NOT EXISTS (
      SELECT 1 FROM order_item oi
      WHERE oi.order_id = o.id AND oi.dish_id = m.dish_id
  );

-- ---------------------------------------------------------------------------
-- 2. 骑手端配送单：2 单待抢、1 单配送中、2 单已送达。
--    rider_id=1 对应 rider1；待抢单必须 rider_id 为空且 delivery_status=0。
-- ---------------------------------------------------------------------------
INSERT INTO order_info
    (order_no, user_id, stall_id, total_amount, discount_amount, pay_amount,
     delivery_fee, user_coupon_id, batch_no, pickup_code, status, delivery_type,
     rider_id, delivery_status, delivery_location, create_time)
SELECT 'CTDEMORID01', 4, 1, 14.00, 0.00, 14.00, 2.00, NULL,
       'DEMO-RIDER-PENDING', NULL, 0, 1, NULL, 0, '北区宿舍 3 栋 301',
       DATE_SUB(NOW(), INTERVAL 35 MINUTE)
WHERE NOT EXISTS (SELECT 1 FROM order_info WHERE order_no = 'CTDEMORID01');

INSERT INTO order_info
    (order_no, user_id, stall_id, total_amount, discount_amount, pay_amount,
     delivery_fee, user_coupon_id, batch_no, pickup_code, status, delivery_type,
     rider_id, delivery_status, delivery_location, create_time)
SELECT 'CTDEMORID02', 4, 2, 15.00, 0.00, 15.00, 2.00, NULL,
       'DEMO-RIDER-PENDING', NULL, 0, 1, NULL, 0, '南区食堂门口取餐点',
       DATE_SUB(NOW(), INTERVAL 18 MINUTE)
WHERE NOT EXISTS (SELECT 1 FROM order_info WHERE order_no = 'CTDEMORID02');

INSERT INTO order_info
    (order_no, user_id, stall_id, total_amount, discount_amount, pay_amount,
     delivery_fee, user_coupon_id, batch_no, pickup_code, status, delivery_type,
     rider_id, delivery_status, delivery_location, create_time)
SELECT 'CTDEMORID03', 4, 1, 14.00, 0.00, 14.00, 2.00, NULL,
       'DEMO-RIDER-ACTIVE', NULL, 0, 1, r.id, 1, '图书馆东门',
       DATE_SUB(NOW(), INTERVAL 50 MINUTE)
FROM rider r
WHERE r.user_id = 5
  AND NOT EXISTS (SELECT 1 FROM order_info WHERE order_no = 'CTDEMORID03');

INSERT INTO order_info
    (order_no, user_id, stall_id, total_amount, discount_amount, pay_amount,
     delivery_fee, user_coupon_id, batch_no, pickup_code, status, delivery_type,
     rider_id, delivery_status, delivery_location, create_time)
SELECT 'CTDEMORID04', 4, 2, 15.00, 0.00, 15.00, 2.00, NULL,
       'DEMO-RIDER-DONE', NULL, 1, 1, r.id, 2, '北区宿舍 5 栋 202',
       DATE_SUB(NOW(), INTERVAL 1 DAY)
FROM rider r
WHERE r.user_id = 5
  AND NOT EXISTS (SELECT 1 FROM order_info WHERE order_no = 'CTDEMORID04');

INSERT INTO order_info
    (order_no, user_id, stall_id, total_amount, discount_amount, pay_amount,
     delivery_fee, user_coupon_id, batch_no, pickup_code, status, delivery_type,
     rider_id, delivery_status, delivery_location, create_time)
SELECT 'CTDEMORID05', 4, 1, 14.00, 0.00, 14.00, 2.00, NULL,
       'DEMO-RIDER-DONE', NULL, 1, 1, r.id, 2, '教学楼 A 座大厅',
       DATE_SUB(NOW(), INTERVAL 2 DAY)
FROM rider r
WHERE r.user_id = 5
  AND NOT EXISTS (SELECT 1 FROM order_info WHERE order_no = 'CTDEMORID05');

INSERT INTO order_item (order_id, dish_id, dish_name, price, quantity, limited)
SELECT o.id, 1, '宫保鸡丁', 12.00, 1, 0
FROM order_info o
WHERE o.order_no IN ('CTDEMORID01', 'CTDEMORID03', 'CTDEMORID05')
  AND NOT EXISTS (SELECT 1 FROM order_item oi WHERE oi.order_id = o.id AND oi.dish_id = 1);

INSERT INTO order_item (order_id, dish_id, dish_name, price, quantity, limited)
SELECT o.id, 8, '牛肉拉面', 13.00, 1, 0
FROM order_info o
WHERE o.order_no IN ('CTDEMORID02', 'CTDEMORID04')
  AND NOT EXISTS (SELECT 1 FROM order_item oi WHERE oi.order_id = o.id AND oi.dish_id = 8);

-- ---------------------------------------------------------------------------
-- 3. 骑手钱包：给两单已送达补 type=4 跑腿费流水；余额只增加“本次新插入”的金额。
-- ---------------------------------------------------------------------------
SET @max_wallet_id = (SELECT COALESCE(MAX(id), 0) FROM wallet_record);

INSERT INTO wallet_record (user_id, type, amount, ref_order_no, create_time)
SELECT 5, 4, 2.00, 'CTDEMORID04', DATE_SUB(NOW(), INTERVAL 1 DAY)
WHERE NOT EXISTS (
    SELECT 1 FROM wallet_record wr WHERE wr.user_id = 5 AND wr.ref_order_no = 'CTDEMORID04'
);

INSERT INTO wallet_record (user_id, type, amount, ref_order_no, create_time)
SELECT 5, 4, 2.00, 'CTDEMORID05', DATE_SUB(NOW(), INTERVAL 2 DAY)
WHERE NOT EXISTS (
    SELECT 1 FROM wallet_record wr WHERE wr.user_id = 5 AND wr.ref_order_no = 'CTDEMORID05'
);

UPDATE user u
SET u.balance = u.balance + (
    SELECT COALESCE(SUM(wr.amount), 0)
    FROM wallet_record wr
    WHERE wr.id > @max_wallet_id AND wr.user_id = 5 AND wr.type = 4
)
WHERE u.id = 5;

-- ---------------------------------------------------------------------------
-- 4. 评价 / 投诉 / 优惠券 / 消息：让评价、投诉、优惠券页面也有真实关联数据。
-- ---------------------------------------------------------------------------
INSERT INTO review (order_id, user_id, dish_id, score, content, create_time)
SELECT o.id, 4, 8, 5, '汤浓面筋道，配送也很快', DATE_ADD(o.create_time, INTERVAL 20 MINUTE)
FROM order_info o
WHERE o.order_no = 'CTDEMORID04'
  AND o.status = 1
  AND NOT EXISTS (SELECT 1 FROM review rv WHERE rv.order_id = o.id AND rv.dish_id = 8);

INSERT INTO complaint
    (order_id, student_user_id, stall_id, type, content, status, escalated,
     reply, reply_time, verdict, result, refund_amount, admin_id, create_time, update_time)
SELECT o.id, 4, o.stall_id, 3, '配送地址填错了一栋，已协调骑手送达。', 1, 0,
       '已联系骑手核对并送达，感谢反馈。', DATE_ADD(o.create_time, INTERVAL 40 MINUTE),
       '已协调处理', 1, 0.00, 1,
       DATE_ADD(o.create_time, INTERVAL 30 MINUTE), DATE_ADD(o.create_time, INTERVAL 40 MINUTE)
FROM order_info o
WHERE o.order_no = 'CTDEMORID05'
  AND NOT EXISTS (SELECT 1 FROM complaint c WHERE c.order_id = o.id);

INSERT INTO coupon (name, threshold, amount, stock, expire_time, status)
SELECT '满30减6', 30.00, 6.00, 200, DATE_ADD(CURDATE(), INTERVAL 90 DAY), 1
WHERE NOT EXISTS (SELECT 1 FROM coupon WHERE name = '满30减6');

INSERT INTO user_coupon (user_id, coupon_id, used, create_time)
SELECT 4, c.id, 0, NOW()
FROM coupon c
WHERE c.name = '满30减6'
  AND NOT EXISTS (
      SELECT 1 FROM user_coupon uc WHERE uc.user_id = 4 AND uc.coupon_id = c.id
  );

INSERT INTO sys_message (user_id, title, content, type, is_read, create_time)
SELECT 4, '配送单已送达', '订单 CTDEMORID04 已送达北区宿舍 5 栋 202。', 4, 0, NOW()
WHERE NOT EXISTS (
    SELECT 1 FROM sys_message WHERE user_id = 4 AND title = '配送单已送达'
);

INSERT INTO sys_operation_log
    (operator, module, action, method, params, cost_ms, success, error, create_time)
SELECT 'admin', '管理', '查看', 'StatsController.overview()', '{}', 12, 1, '', NOW()
WHERE NOT EXISTS (
    SELECT 1 FROM sys_operation_log
    WHERE operator = 'admin' AND module = '管理' AND action = '查看' AND method = 'StatsController.overview()'
);

COMMIT;

-- 方便核对：执行后可直接看这几行结果
SELECT 'order_info' AS tbl, COUNT(*) AS total FROM order_info
UNION ALL SELECT 'order_item', COUNT(*) FROM order_item
UNION ALL SELECT 'delivery_pending', COUNT(*) FROM order_info WHERE delivery_type = 1 AND delivery_status = 0
UNION ALL SELECT 'delivery_mine', COUNT(*) FROM order_info WHERE delivery_type = 1 AND rider_id = 1
UNION ALL SELECT 'review', COUNT(*) FROM review
UNION ALL SELECT 'complaint', COUNT(*) FROM complaint;
