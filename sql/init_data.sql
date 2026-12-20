-- ============================================================
-- 智慧校园食堂点餐系统 全量演示数据 init_data.sql（v0.2 合并版）
-- 内容：原 init_data.sql（基础演示数据）
--       + patch_rider.sql 的骑手档案与待分配配送单演示数据
--       + install_extra_merchants_and_images.sql（6 商家 / 6 档口 / 5 分类 / 36 道菜 + 全部 56 张菜品图片路径）
--       + origin/main 后续 patch_local_specialty_dishes.sql 的 6 道菜归入分类10「地方特色」
-- 图片路径已按 origin/main 的 8085f65 统一为连字符命名（dish-21.jpg ~ dish-56.jpg）
-- 依赖：先执行 sql/schema.sql（建库 + 20 张表 + 4 个角色：ADMIN/MERCHANT/STUDENT/RIDER）
-- 用途：本地联调与答辩演示；可反复执行重置（先清空再插入，会清掉此前注册的账号等全部业务数据）
-- 执行完本文件即为完整数据状态，无需再执行其它 SQL
-- 演示账号密码统一 123456（BCrypt 密文，已用项目同版本
--   spring-security-crypto 5.7.11 BCryptPasswordEncoder 验证 matches 通过）
-- 菜品图片文件位于 backend/src/main/resources/static/img/（App 通过 /img/... 访问）
-- ============================================================
USE canteen;
SET NAMES utf8mb4;

-- ------------------------------------------------------------
-- 0. 清空旧数据（可反复重置；role 表由 schema.sql 管理，此处不删）
--    注意：会清掉此前通过注册接口创建的用户等全部业务数据，重置后需重新注册
-- ------------------------------------------------------------
TRUNCATE TABLE sys_operation_log;
TRUNCATE TABLE sys_message;
TRUNCATE TABLE complaint;
TRUNCATE TABLE rider;
TRUNCATE TABLE review;
TRUNCATE TABLE wallet_record;
TRUNCATE TABLE user_coupon;
TRUNCATE TABLE coupon;
TRUNCATE TABLE order_item;
TRUNCATE TABLE order_info;
TRUNCATE TABLE cart_item;
TRUNCATE TABLE dish;
TRUNCATE TABLE dish_category;
TRUNCATE TABLE stall;
TRUNCATE TABLE canteen;
TRUNCATE TABLE role_menu;
TRUNCATE TABLE menu;
TRUNCATE TABLE user_role;
TRUNCATE TABLE `user`;

-- ------------------------------------------------------------
-- 1. 演示账号（密码统一 123456）
--    ID 1-4   基础账号：
--      admin     管理员    -> ADMIN
--      merchant  川湘档口  -> MERCHANT（经营档口 1 川湘家常菜）
--      merchant2 面食档口  -> MERCHANT（经营档口 2 兰州拉面）
--      student   张同学    -> STUDENT（预置 50.00 元，第 7 节扣 2 笔配送单 26.00 后余额 24.00）
--    ID 5-6   骑手账号：rider1 在岗 / rider2 停用 -> RIDER
--    ID 7-12  扩充商家：merchant3 ~ merchant8 -> MERCHANT
-- ------------------------------------------------------------
INSERT INTO `user` (id, username, password, nickname, phone, balance, status) VALUES
(1,  'admin',     '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '系统管理员',   '13800000001', 0.00,  1),
(2,  'merchant',  '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '川湘档口老板', '13800000002', 0.00,  1),
(3,  'merchant2', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '面食档口老板', '13800000003', 0.00,  1),
(4,  'student',   '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '张同学',       '13800000004', 50.00, 1),
(5,  'rider1',    '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '配送员王小跑', '13900000001', 0.00,  1),
(6,  'rider2',    '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '配送员小李',   '13900000002', 0.00,  0),
(7,  'merchant3', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '粤味师傅',     '13800000005', 0.00,  1),
(8,  'merchant4', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '西北面馆老板', '13800000006', 0.00,  1),
(9,  'merchant5', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '江南小厨',     '13800000007', 0.00,  1),
(10, 'merchant6', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '早餐铺主',     '13800000008', 0.00,  1),
(11, 'merchant7', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '甜品师',       '13800000009', 0.00,  1),
(12, 'merchant8', '$2a$10$VELqKXzIE2tQToLUP28l3egX1kE.wBHM.c/JMK431GaaYMnHNL722', '夜宵烧烤',     '13800000010', 0.00,  1);

INSERT INTO user_role (user_id, role_id) VALUES
(1,  (SELECT id FROM `role` WHERE role_code = 'ADMIN')),
(2,  (SELECT id FROM `role` WHERE role_code = 'MERCHANT')),
(3,  (SELECT id FROM `role` WHERE role_code = 'MERCHANT')),
(4,  (SELECT id FROM `role` WHERE role_code = 'STUDENT')),
(5,  (SELECT id FROM `role` WHERE role_code = 'RIDER')),
(6,  (SELECT id FROM `role` WHERE role_code = 'RIDER')),
(7,  (SELECT id FROM `role` WHERE role_code = 'MERCHANT')),
(8,  (SELECT id FROM `role` WHERE role_code = 'MERCHANT')),
(9,  (SELECT id FROM `role` WHERE role_code = 'MERCHANT')),
(10, (SELECT id FROM `role` WHERE role_code = 'MERCHANT')),
(11, (SELECT id FROM `role` WHERE role_code = 'MERCHANT')),
(12, (SELECT id FROM `role` WHERE role_code = 'MERCHANT'));

-- ------------------------------------------------------------
-- 2. 食堂 / 档口（原 init_data 的 3 个 + 扩充的 6 个）
--    档口 1-2 营业，档口 3 状态=2 待审核（演示管理员"档口审核"流程），档口 4-9 营业
-- ------------------------------------------------------------
INSERT INTO canteen (id, name, location) VALUES
(1, '第一食堂', '教学楼 A 区北侧'),
(2, '第二食堂', '宿舍区南门');

INSERT INTO stall (id, canteen_id, merchant_user_id, name, status) VALUES
(1, 1, 2, '川湘家常菜', 1),  -- 营业
(2, 1, 3, '兰州拉面',   1),  -- 营业
(3, 2, 2, '麻辣香锅',   2),  -- 待审核（演示用）
-- 以下为扩充档口（全部营业，学生端可见）
(4, 1, 7,  '广式烧腊', 1),
(5, 1, 8,  '西北面馆', 1),
(6, 2, 9,  '江南小炒', 1),
(7, 1, 10, '营养早餐', 1),
(8, 2, 11, '甜品饮品', 1),
(9, 2, 12, '烧烤夜宵', 1);

-- ------------------------------------------------------------
-- 3. 菜品分类（1-5 基础 + 6-10 扩充）+ 全部 56 道演示菜品
--    daily_stock > 0 为限量菜（防超卖演示）；sale_count 有梯度（热销榜演示）
-- ------------------------------------------------------------
INSERT INTO dish_category (id, name, sort) VALUES
(1,  '荤菜',     1),
(2,  '素菜',     2),
(3,  '主食',     3),
(4,  '汤粉面',   4),
(5,  '小吃饮品', 5),
(6,  '烧腊卤味', 6),
(7,  '早餐面点', 7),
(8,  '甜品冷饮', 8),
(9,  '烧烤夜宵', 9),
(10, '地方特色', 10);

-- 3.1 基础 20 道菜（image 随后由第 3.3 节统一补齐；is_limited 由第 3.4 节按 daily_stock 标记）
INSERT INTO dish (id, stall_id, category_id, name, description, price, daily_stock, sale_count, status) VALUES
(1,  1, 1, '宫保鸡丁',     '微辣，花生脆',     12.00, 0,  326, 1),
(2,  1, 1, '辣椒炒肉',     '下饭神器',         11.00, 0,  254, 1),
(3,  1, 1, '红烧排骨',     '每日限量',         16.00, 30, 189, 1),
(4,  1, 2, '干煸四季豆',   '—',                7.00,  0,  121, 1),
(5,  1, 2, '麻婆豆腐',     '微辣',             8.00,  0,  98,  1),
(6,  1, 3, '米饭',         '管饱',             2.00,  0,  500, 1),
(7,  1, 5, '酸梅汤',       '解辣',             4.00,  50, 66,  1),
(8,  2, 4, '牛肉拉面',     '汤浓面筋道',       13.00, 0,  310, 1),
(9,  2, 4, '羊肉泡馍',     '限量 20 份',       18.00, 20, 45,  1),
(10, 2, 3, '炒刀削',       '—',                12.00, 0,  143, 1),
(11, 2, 2, '凉拌黄瓜',     '—',                5.00,  0,  77,  1),
(12, 2, 5, '烤肠',         '—',                3.00,  0,  210, 1),
(13, 3, 1, '麻辣香锅(荤)', '自选两荤',         20.00, 25, 88,  1),
(14, 3, 2, '麻辣香锅(素)', '自选三素',         14.00, 40, 52,  1),
(15, 3, 5, '冰粉',         '—',                5.00,  0,  95,  1),
(16, 1, 1, '糖醋里脊',     '酸甜口',           14.00, 0,  176, 1),
(17, 1, 3, '蛋炒饭',       '—',                9.00,  0,  231, 1),
(18, 2, 4, '酸汤水饺',     '—',                12.00, 60, 64,  1),
(19, 2, 1, '卤牛肉',       '每日限量',         22.00, 15, 30,  1),
(20, 3, 5, '柠檬水',       '—',                4.00,  0,  158, 1);

-- 3.2 扩充 36 道菜（ID 21-56，image 先 NULL，由第 3.3 节补图片路径）
INSERT IGNORE INTO dish (id, stall_id, category_id, name, description, price, image, daily_stock, is_limited, sale_count, status) VALUES
-- 广式烧腊
(21, 4, 6, '蜜汁叉烧饭', '甜咸适口',     16.00, NULL, 0,  0, 210, 1),
(22, 4, 6, '脆皮烧鸭饭', '皮脆肉嫩',     17.00, NULL, 0,  0, 186, 1),
(23, 4, 6, '白切鸡饭',   '姜葱蘸料',     15.00, NULL, 0,  0, 143, 1),
(24, 4, 10, '腊肠煲仔饭', '每日限量 30 份', 19.00, NULL, 30, 1, 98,  1),
(25, 4, 6, '卤蛋',       '入味卤香',     2.00,  NULL, 0,  0, 260, 1),
(26, 4, 2, '清炒时蔬',   '当日时令蔬菜', 4.00,  NULL, 0,  0, 177, 1),
-- 西北面馆
(27, 5, 10, '兰州牛肉面', '汤浓面筋道',   14.00, NULL, 0,  0, 320, 1),
(28, 5, 4,  '大盘鸡拌面', '微辣份量足',   18.00, NULL, 0,  0, 145, 1),
(29, 5, 1,  '孜然羊肉',   '现炒热锅',     22.00, NULL, 0,  0, 86,  1),
(30, 5, 5,  '酸辣凉皮',   '酸辣开胃',     8.00,  NULL, 0,  0, 198, 1),
(31, 5, 10, '腊汁肉夹馍', '酥饼夹肉',     9.00,  NULL, 0,  0, 231, 1),
(32, 5, 5,  '酸梅汤',     '解腻消暑',     4.00,  NULL, 0,  0, 120, 1),
-- 江南小炒
(33, 6, 10, '西湖醋鱼',   '酸甜鲜嫩',     22.00, NULL, 0,  0, 76,  1),
(34, 6, 10, '东坡肉',     '每日限量 20 份', 20.00, NULL, 20, 1, 88, 1),
(35, 6, 1,  '清炒虾仁',   '现剥鲜虾',     24.00, NULL, 0,  0, 65,  1),
(36, 6, 2,  '干煸藕丝',   '香脆微辣',     9.00,  NULL, 0,  0, 112, 1),
(37, 6, 10, '扬州炒饭',   '粒粒分明',     12.00, NULL, 0,  0, 233, 1),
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
(54, 9, 9,  '蒜香生蚝',   '每日限量 30 份', 12.00, NULL, 30, 1, 77,  1),
(55, 9, 3,  '炒方便面',   '夜宵经典',     10.00, NULL, 0,  0, 156, 1),
(56, 9, 5,  '冰镇柠檬茶', '清爽解腻',     5.00,  NULL, 0,  0, 143, 1);

-- 3.3 全部 56 张菜品图片路径（图片位于 backend/src/main/resources/static/img/）
--     1-20 号：dish-1.jpg ~ dish-20.jpg；21-56 号：dish-21.jpg ~ dish-56.jpg（仅空图时补，带图不覆盖）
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

-- 3.4 限量标记兜底（原 patch_enhancements）：daily_stock > 0 的菜一律标记为限量菜
UPDATE dish SET is_limited = 1 WHERE daily_stock > 0 AND is_limited = 0;

-- ------------------------------------------------------------
-- 4. 权限菜单 + 角色权限（RBAC 证据：管理员全量，商家限业务权限，学生端"登录即可"）
--    菜单 1-10 基础 + 11-12 扩充（配送员查询/配送管理，原 patch_rider），仅 ADMIN 授予
-- ------------------------------------------------------------
INSERT INTO menu (id, menu_code, menu_name, sort) VALUES
(1,  'user:list',     '用户查询',   1),
(2,  'user:ban',      '用户禁用',   2),
(3,  'stall:audit',   '档口审核',   3),
(4,  'dish:add',      '菜品新增',   4),
(5,  'dish:update',   '菜品修改',   5),
(6,  'dish:delete',   '菜品删除',   6),
(7,  'order:list',    '订单查询',   7),
(8,  'order:deliver', '订单出餐',   8),
(9,  'stats:view',    '统计报表',   9),
(10, 'coupon:grant',  '优惠券发放', 10),
(11, 'rider:list',    '配送员查询', 11),
(12, 'rider:manage',  '配送管理',   12);

-- ADMIN：全部权限
INSERT INTO role_menu (role_id, menu_id)
SELECT r.id, m.id FROM `role` r CROSS JOIN menu m WHERE r.role_code = 'ADMIN';

-- MERCHANT：仅档口经营相关权限
INSERT INTO role_menu (role_id, menu_id)
SELECT r.id, m.id FROM `role` r JOIN menu m
  ON m.menu_code IN ('dish:add', 'dish:update', 'dish:delete', 'order:list', 'order:deliver', 'stats:view')
WHERE r.role_code = 'MERCHANT';

-- ------------------------------------------------------------
-- 5. 优惠券 + 学生预置一张未使用券（学生端演示用）
-- ------------------------------------------------------------
INSERT INTO coupon (id, name, threshold, amount, stock, expire_time, status) VALUES
(1, '满10减2', 10.00, 2.00, 100, '2026-12-31 23:59:59', 1),
(2, '满20减5', 20.00, 5.00, 50,  '2026-12-31 23:59:59', 1);

INSERT INTO user_coupon (user_id, coupon_id, used) VALUES (4, 1, 0);

-- ------------------------------------------------------------
-- 6. 骑手档案（原 patch_rider 演示数据：rider1 在岗 / rider2 停用，对应 user ID 5 / 6）
-- ------------------------------------------------------------
INSERT INTO rider (id, user_id, name, phone, status) VALUES
(1, 5, '配送员王小跑', '13900000001', 1),
(2, 6, '配送员小李',   '13900000002', 0);

-- ------------------------------------------------------------
-- 7. 2 笔“待分配”配送单（原 patch_rider 演示数据，挂学生账号，便于跑腿大厅与答辩演示）
--    每笔含 2.00 跑腿费：牛肉拉面 13+2=15.00，蛋炒饭 9+2=11.00，共扣学生余额 26.00（50 → 24）
--    配送单 pickup_code 为 NULL，送达地点非空
-- ------------------------------------------------------------
INSERT INTO order_info (order_no, user_id, stall_id, total_amount, discount_amount, pay_amount, delivery_fee,
                        pickup_code, status, delivery_type, rider_id, delivery_status, delivery_location)
VALUES ('CT20261109090001', (SELECT id FROM `user` WHERE username='student'), 2,
        13.00, 0.00, 15.00, 2.00, NULL, 0, 1, NULL, 0, '北区宿舍 3 栋 201');
SET @order1 = LAST_INSERT_ID();

INSERT INTO order_item (order_id, dish_id, dish_name, price, quantity)
VALUES (@order1, 8, '牛肉拉面', 13.00, 1);

INSERT INTO order_info (order_no, user_id, stall_id, total_amount, discount_amount, pay_amount, delivery_fee,
                        pickup_code, status, delivery_type, rider_id, delivery_status, delivery_location)
VALUES ('CT20261109090002', (SELECT id FROM `user` WHERE username='student'), 1,
        9.00, 0.00, 11.00, 2.00, NULL, 0, 1, NULL, 0, '图书馆一层阅览区');
SET @order2 = LAST_INSERT_ID();

INSERT INTO order_item (order_id, dish_id, dish_name, price, quantity)
VALUES (@order2, 17, '蛋炒饭', 9.00, 1);

INSERT INTO wallet_record (user_id, type, amount, ref_order_no)
SELECT u.id, 2, 15.00, 'CT20261109090001' FROM `user` u WHERE u.username = 'student';
INSERT INTO wallet_record (user_id, type, amount, ref_order_no)
SELECT u.id, 2, 11.00, 'CT20261109090002' FROM `user` u WHERE u.username = 'student';

UPDATE `user` SET balance = balance - 26.00 WHERE username = 'student';
