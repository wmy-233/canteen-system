-- ============================================================
-- 配送单「商家接单 → 商家出餐 → 骑手抢单」状态补丁（可重复执行）
-- 新增 merchant_status：0待接单 1已接单备餐中 2已出餐待抢单（自取/堂食恒为2）
-- 存量配送单统一置为 2（已出餐），保证老订单仍可被骑手抢；
-- 新订单由后端下单逻辑明确写入 0，不再靠默认值。
-- 执行：docker cp sql/patch_merchant_accept.sql canteen-mysql:/tmp/ && 
--       docker exec canteen-mysql mysql --default-character-set=utf8mb4 -uroot -p123456 canteen -e "SOURCE /tmp/patch_merchant_accept.sql;"
-- ============================================================

SET @col := (SELECT COUNT(*) FROM information_schema.COLUMNS
             WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'order_info'
               AND COLUMN_NAME = 'merchant_status');
SET @sql := IF(@col = 0,
    'ALTER TABLE `order_info` ADD COLUMN `merchant_status` TINYINT NOT NULL DEFAULT 2 COMMENT ''配送单商家备餐：0待接单 1已接单备餐中 2已出餐待抢单（自取/堂食恒为2）'' AFTER `status`',
    'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;

-- 存量配送单直接视为已出餐，避免升级后出现「谁都抢不到」的死单
UPDATE order_info SET merchant_status = 2
WHERE delivery_type = 1 AND merchant_status <> 2;

-- 自取/堂食单不参与该状态机，统一为 2
UPDATE order_info SET merchant_status = 2
WHERE (delivery_type IS NULL OR delivery_type <> 1) AND merchant_status <> 2;
