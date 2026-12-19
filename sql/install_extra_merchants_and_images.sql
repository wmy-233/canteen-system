-- ============================================================
-- 一键补充：新增商家/档口/菜品 + 全部 56 张菜品图片路径
-- 来源：patch_extra_merchants.sql + scripts/dish-images.sql(20) + patch_extra_dish-images.sql(36)
-- 图片文件见项目根目录 dish-images-all/ 或 backend/src/main/resources/static/img/
-- 可重复执行：INSERT IGNORE + UPDATE 覆盖相同路径，不会重复插入
-- ============================================================
-- ============================================================
-- 扩充演示商家与菜品 patch_extra_merchants.sql
-- 新增：6 个商家账号、6 个档口、5 个菜品分类、36 道菜
-- 密码统一 123456（沿用 init_data.sql 的 BCrypt 密文）
-- 图片字段 image 全部留 NULL，后续自行放图到
--   backend/src/main/resources/static/img/
-- 再用 UPDATE dish SET image='/img/xxx.jpg' WHERE id=...; 补齐
-- 本脚本使用 INSERT IGNORE + 显式 ID，可重复执行，不会覆盖已有数据
-- ============================================================
USE canteen;
SET NAMES utf8mb4;

-- 1) 新增菜品分类（延续现有 1-5）
INSERT IGNORE INTO dish-category (id, name, sort) VALUES
(6,  '烧腊卤味', 6),
(7,  '早餐面点', 7),
(8,  '甜品冷饮', 8),
(9,  '烧烤夜宵', 9),
(10, '地方特色', 10);

-- 2) 新增商家账号（用户 ID 7-12）
INSERT IGNORE INTO `user` (id, username, password, nickname, phone, balance, status) VALUES
(7,  'merchant3', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '粤味师傅',   '13800000005', 0.00, 1),
(8,  'merchant4', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '西北面馆老板', '13800000006', 0.00, 1),
(9,  'merchant5', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '江南小厨',   '13800000007', 0.00, 1),
(10, 'merchant6', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '早餐铺主',   '13800000008', 0.00, 1),
(11, 'merchant7', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '甜品师',     '13800000009', 0.00, 1),
(12, 'merchant8', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '夜宵烧烤',   '13800000010', 0.00, 1);

INSERT IGNORE INTO user_role (user_id, role_id)
SELECT u.id, r.id FROM `user` u
JOIN `role` r ON r.role_code = 'MERCHANT'
WHERE u.username IN ('merchant3','merchant4','merchant5','merchant6','merchant7','merchant8');

-- 3) 新增档口（ID 4-9，全部设为营业，学生端可见）
INSERT IGNORE INTO stall (id, canteen_id, merchant_user_id, name, status) VALUES
(4, 1, 7,  '广式烧腊', 1),
(5, 1, 8,  '西北面馆', 1),
(6, 2, 9,  '江南小炒', 1),
(7, 1, 10, '营养早餐', 1),
(8, 2, 11, '甜品饮品', 1),
(9, 2, 12, '烧烤夜宵', 1);

-- 4) 新增菜品（ID 21-56，image 全部 NULL，等后续补图）
INSERT IGNORE INTO dish (id, stall_id, category_id, name, description, price, image, daily_stock, is_limited, sale_count, status) VALUES
-- 广式烧腊
(21, 4, 6, '蜜汁叉烧饭', '甜咸适口',     16.00, NULL, 0,  0, 210, 1),
(22, 4, 6, '脆皮烧鸭饭', '皮脆肉嫩',     17.00, NULL, 0,  0, 186, 1),
(23, 4, 6, '白切鸡饭',   '姜葱蘸料',     15.00, NULL, 0,  0, 143, 1),
(24, 4, 10, '腊肠煲仔饭', '每日限量 30 份（广式）', 19.00, NULL, 30, 1, 98,  1),
(25, 4, 6, '卤蛋',       '入味卤香',     2.00,  NULL, 0,  0, 260, 1),
(26, 4, 2, '清炒时蔬',   '当日时令蔬菜', 4.00,  NULL, 0,  0, 177, 1),
-- 西北面馆
(27, 5, 10, '兰州牛肉面', '汤浓面筋道（西北）', 14.00, NULL, 0,  0, 320, 1),
(28, 5, 4,  '大盘鸡拌面', '微辣份量足',   18.00, NULL, 0,  0, 145, 1),
(29, 5, 1,  '孜然羊肉',   '现炒热锅',     22.00, NULL, 0,  0, 86,  1),
(30, 5, 5,  '酸辣凉皮',   '酸辣开胃',     8.00, NULL, 0,  0, 198, 1),
(31, 5, 10, '腊汁肉夹馍', '酥饼夹肉（西北）', 9.00,  NULL, 0,  0, 231, 1),
(32, 5, 5,  '酸梅汤',     '解腻消暑',     4.00,  NULL, 0,  0, 120, 1),
-- 江南小炒
(33, 6, 10, '西湖醋鱼',   '酸甜鲜嫩（江南）', 22.00, NULL, 0,  0, 76,  1),
(34, 6, 10, '东坡肉',     '每日限量 20 份（江南）', 20.00, NULL, 20, 1, 88, 1),
(35, 6, 1,  '清炒虾仁',   '现剥鲜虾',     24.00, NULL, 0,  0, 65,  1),
(36, 6, 2,  '干煸藕丝',   '香脆微辣',     9.00,  NULL, 0,  0, 112, 1),
(37, 6, 10, '扬州炒饭',   '粒粒分明（江南）', 12.00, NULL, 0,  0, 233, 1),
(38, 6, 5,  '桂花糖藕',   '甜糯清香',     8.00,  NULL, 0,  0, 94,  1),
-- 营养早餐
(39, 7, 7,  '鲜肉小笼包', '现蒸现卖',     8.00,  NULL, 0,  0, 300, 1),
(40, 7, 7,  '现磨豆浆',   '无糖可选',     3.00,  NULL, 0,  0, 410, 1),
(41, 7, 7,  '鸡蛋灌饼',   '酥脆现做',     7.00,  NULL, 0,  0, 256, 1),
(42, 7, 7,  '小米粥',     '暖胃清淡',     4.00,  NULL, 0,  0, 199, 1),
(43, 7, 4,  '鲜肉馄饨',   '皮薄馅足',     9.00,  NULL, 0,  0, 168, 1),
(44, 7, 7,  '茶叶蛋',     '五香入味',     2.00,  NULL, 0,  0, 350, 1),
-- 甜品饮品
(45, 8, 8,  '杨枝甘露',   '芒果西柚椰浆', 12.00, NULL, 0,  0, 154, 1),
(46, 8, 8,  '双皮奶',     '嫩滑香甜',     10.00, NULL, 0,  0, 132, 1),
(47, 8, 8,  '珍珠奶茶',   'Q弹珍珠',     8.00,  NULL, 0,  0, 287, 1),
(48, 8, 8,  '冰镇绿豆汤', '解暑清甜',     5.00,  NULL, 0,  0, 176, 1),
(49, 8, 8,  '水果捞',     '每日限量 25 份', 13.00, NULL, 25, 1, 91, 1),
(50, 8, 5,  '葡式蛋挞',   '现烤酥皮',     6.00,  NULL, 0,  0, 143, 1),
-- 烧烤夜宵
(51, 9, 9,  '烤鸡翅',     '蜜汁腌制',     8.00,  NULL, 0,  0, 240, 1),
(52, 9, 9,  '蒜香烤茄子', '蒜香浓郁',     6.00,  NULL, 0,  0, 188, 1),
(53, 9, 9,  '烤玉米',     '刷酱现烤',     5.00,  NULL, 0,  0, 210, 1),
(54, 9, 9,  '蒜香生蚝',   '每日限量 30 份', 12.00, NULL, 30, 1, 77, 1),
(55, 9, 3,  '炒方便面',   '夜宵经典',     10.00, NULL, 0,  0, 156, 1),
(56, 9, 5,  '冰镇柠檬茶', '清爽解腻',     5.00,  NULL, 0,  0, 143, 1);

-- 菜品图片地址初始化：图片文件位于 backend/src/main/resources/static/img/dish-*.jpg
-- 在 MySQL canteen 库执行本脚本后，App 会通过相对路径 /img/dish-N.jpg 加载图片
UPDATE dish SET image='/img/dish-1.jpg' WHERE id=1;
UPDATE dish SET image='/img/dish-2.jpg' WHERE id=2;
UPDATE dish SET image='/img/dish-3.jpg' WHERE id=3;
UPDATE dish SET image='/img/dish-4.jpg' WHERE id=4;
UPDATE dish SET image='/img/dish-5.jpg' WHERE id=5;
UPDATE dish SET image='/img/dish-6.jpg' WHERE id=6;
UPDATE dish SET image='/img/dish-7.jpg' WHERE id=7;
UPDATE dish SET image='/img/dish-8.jpg' WHERE id=8;
UPDATE dish SET image='/img/dish-9.jpg' WHERE id=9;
UPDATE dish SET image='/img/dish-10.jpg' WHERE id=10;
UPDATE dish SET image='/img/dish-11.jpg' WHERE id=11;
UPDATE dish SET image='/img/dish-12.jpg' WHERE id=12;
UPDATE dish SET image='/img/dish-13.jpg' WHERE id=13;
UPDATE dish SET image='/img/dish-14.jpg' WHERE id=14;
UPDATE dish SET image='/img/dish-15.jpg' WHERE id=15;
UPDATE dish SET image='/img/dish-16.jpg' WHERE id=16;
UPDATE dish SET image='/img/dish-17.jpg' WHERE id=17;
UPDATE dish SET image='/img/dish-18.jpg' WHERE id=18;
UPDATE dish SET image='/img/dish-19.jpg' WHERE id=19;
UPDATE dish SET image='/img/dish-20.jpg' WHERE id=20;

-- ============================================================
-- 新增 36 道菜的图片路径更新 patch_extra_dish-images.sql
-- 图片文件：backend/src/main/resources/static/img/dish-21.jpg ~ dish-56.jpg
-- 只更新 image 为空的新菜，带图的不覆盖；可重复执行
-- ============================================================
USE canteen;
SET NAMES utf8mb4;

UPDATE dish SET image='/img/dish-21.jpg' WHERE id=21 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-22.jpg' WHERE id=22 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-23.jpg' WHERE id=23 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-24.jpg' WHERE id=24 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-25.jpg' WHERE id=25 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-26.jpg' WHERE id=26 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-27.jpg' WHERE id=27 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-28.jpg' WHERE id=28 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-29.jpg' WHERE id=29 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-30.jpg' WHERE id=30 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-31.jpg' WHERE id=31 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-32.jpg' WHERE id=32 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-33.jpg' WHERE id=33 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-34.jpg' WHERE id=34 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-35.jpg' WHERE id=35 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-36.jpg' WHERE id=36 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-37.jpg' WHERE id=37 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-38.jpg' WHERE id=38 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-39.jpg' WHERE id=39 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-40.jpg' WHERE id=40 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-41.jpg' WHERE id=41 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-42.jpg' WHERE id=42 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-43.jpg' WHERE id=43 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-44.jpg' WHERE id=44 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-45.jpg' WHERE id=45 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-46.jpg' WHERE id=46 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-47.jpg' WHERE id=47 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-48.jpg' WHERE id=48 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-49.jpg' WHERE id=49 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-50.jpg' WHERE id=50 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-51.jpg' WHERE id=51 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-52.jpg' WHERE id=52 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-53.jpg' WHERE id=53 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-54.jpg' WHERE id=54 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-55.jpg' WHERE id=55 AND (image IS NULL OR image='');
UPDATE dish SET image='/img/dish-56.jpg' WHERE id=56 AND (image IS NULL OR image='');
