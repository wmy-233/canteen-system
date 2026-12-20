-- ============================================================
-- 智慧校园食堂点餐系统 一键初始化脚本 canteen.sql（全量单文件版）
-- 本文件已整合仓库/远端全部 SQL 脚本，Docker 首次启动只需执行本文件：
--   结构：原 schema.sql + patch_message_complaint.sql + patch_rider.sql
--         + patch_enhancements.sql + patch_merchant_accept.sql
--   数据：原 init_data.sql + install_extra_merchants_and_images.sql
--         + scripts/dish_images.sql + scripts/dish_images_19_56.sql
--         + patch_local_specialty_dishes.sql + seed_app_demo_incremental.sql
--   编码：fix_app_demo_encoding.sql 的修正已直接写成正确中文，无需再执行
--   Redis：文件末尾附 seed_app_demo_redis.txt 的热销榜命令（注释，需手动执行）
-- 图片路径统一为连字符 dish-1.jpg ~ dish-56.jpg，与后端/前端图片文件一致
-- 可反复执行：先 TRUNCATE 全部业务表再写入，重置为同一份完整演示数据
-- ============================================================
-- ============================================================
-- 一、表结构与角色（20 张表 + ADMIN/MERCHANT/STUDENT/RIDER）
-- ============================================================
CREATE DATABASE IF NOT EXISTS canteen DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
USE canteen;
-- 防止执行工具字符集不是 utf8mb4 时中文被双重编码污染（如 docker-entrypoint 默认 latin1 客户端）
SET NAMES utf8mb4;

-- 用户表
CREATE TABLE IF NOT EXISTS `user` (
    `id`          BIGINT PRIMARY KEY AUTO_INCREMENT COMMENT '用户ID',
    `username`    VARCHAR(50)  NOT NULL UNIQUE COMMENT '登录账号',
    `password`    VARCHAR(100) NOT NULL COMMENT '密码(BCrypt加密)',
    `nickname`    VARCHAR(50)  COMMENT '昵称',
    `phone`       VARCHAR(20)  COMMENT '手机号',
    `avatar`      VARCHAR(255) COMMENT '头像URL',
    `balance`     DECIMAL(10,2) NOT NULL DEFAULT 0 COMMENT '钱包余额',
    `status`      TINYINT      NOT NULL DEFAULT 1 COMMENT '状态 0禁用 1正常',
    `create_time` DATETIME     DEFAULT CURRENT_TIMESTAMP,
    `update_time` DATETIME     DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB COMMENT='用户表';

-- 角色表（RBAC）
CREATE TABLE IF NOT EXISTS `role` (
    `id`        BIGINT PRIMARY KEY AUTO_INCREMENT,
    `role_code` VARCHAR(30)  NOT NULL UNIQUE COMMENT 'ADMIN/MERCHANT/STUDENT/RIDER',
    `role_name` VARCHAR(50)  NOT NULL COMMENT '角色名称'
) ENGINE=InnoDB COMMENT='角色表';

-- 用户角色关联表
CREATE TABLE IF NOT EXISTS `user_role` (
    `id`      BIGINT PRIMARY KEY AUTO_INCREMENT,
    `user_id` BIGINT NOT NULL,
    `role_id` BIGINT NOT NULL,
    UNIQUE KEY `uk_user_role` (`user_id`,`role_id`)
) ENGINE=InnoDB COMMENT='用户角色关联';

-- 权限/菜单资源表
CREATE TABLE IF NOT EXISTS `menu` (
    `id`          BIGINT PRIMARY KEY AUTO_INCREMENT,
    `menu_code`   VARCHAR(50)  NOT NULL UNIQUE COMMENT '权限编码 如 dish:add',
    `menu_name`   VARCHAR(50)  NOT NULL COMMENT '权限名称',
    `path`        VARCHAR(100) COMMENT '前端路由',
    `parent_id`   BIGINT       DEFAULT 0 COMMENT '父级菜单',
    `sort`        INT          DEFAULT 0
) ENGINE=InnoDB COMMENT='权限菜单表';

-- 角色-权限关联表
CREATE TABLE IF NOT EXISTS `role_menu` (
    `id`      BIGINT PRIMARY KEY AUTO_INCREMENT,
    `role_id` BIGINT NOT NULL,
    `menu_id` BIGINT NOT NULL,
    UNIQUE KEY `uk_role_menu` (`role_id`,`menu_id`)
) ENGINE=InnoDB COMMENT='角色权限关联';

-- 食堂表
CREATE TABLE IF NOT EXISTS `canteen` (
    `id`       BIGINT PRIMARY KEY AUTO_INCREMENT,
    `name`     VARCHAR(50) NOT NULL COMMENT '食堂名称',
    `location` VARCHAR(100) COMMENT '位置'
) ENGINE=InnoDB COMMENT='食堂表';

-- 档口表
CREATE TABLE IF NOT EXISTS `stall` (
    `id`              BIGINT PRIMARY KEY AUTO_INCREMENT,
    `canteen_id`      BIGINT NOT NULL COMMENT '所属食堂',
    `merchant_user_id` BIGINT NOT NULL COMMENT '商家账号(外键user)',
    `name`            VARCHAR(50) NOT NULL COMMENT '档口名称',
    `status`          TINYINT NOT NULL DEFAULT 2 COMMENT '0停业 1营业 2待审核',
    `create_time`     DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB COMMENT='档口表';

-- 菜品分类
CREATE TABLE IF NOT EXISTS `dish_category` (
    `id`   BIGINT PRIMARY KEY AUTO_INCREMENT,
    `name` VARCHAR(30) NOT NULL COMMENT '分类名称',
    `sort` INT DEFAULT 0
) ENGINE=InnoDB COMMENT='菜品分类';

-- 菜品表
CREATE TABLE IF NOT EXISTS `dish` (
    `id`           BIGINT PRIMARY KEY AUTO_INCREMENT,
    `stall_id`     BIGINT NOT NULL COMMENT '所属档口',
    `category_id`  BIGINT NOT NULL COMMENT '分类',
    `name`         VARCHAR(50) NOT NULL COMMENT '菜品名称',
    `description`  VARCHAR(255) COMMENT '描述',
    `price`        DECIMAL(8,2) NOT NULL COMMENT '价格',
    `image`        VARCHAR(255) COMMENT '图片URL',
    `daily_stock`  INT NOT NULL DEFAULT 0 COMMENT '每日剩余限量数',
    `is_limited`   TINYINT NOT NULL DEFAULT 0 COMMENT '1限量菜 0不限量（区分卖完与不限量）',
    `sale_count`   INT NOT NULL DEFAULT 0 COMMENT '累计销量',
    `status`       TINYINT NOT NULL DEFAULT 1 COMMENT '0下架 1上架',
    `create_time`  DATETIME DEFAULT CURRENT_TIMESTAMP,
    `update_time`  DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB COMMENT='菜品表';

-- 购物车
CREATE TABLE IF NOT EXISTS `cart_item` (
    `id`      BIGINT PRIMARY KEY AUTO_INCREMENT,
    `user_id` BIGINT NOT NULL,
    `dish_id` BIGINT NOT NULL,
    `quantity` INT NOT NULL DEFAULT 1,
    `create_time` DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY `uk_user_dish` (`user_id`,`dish_id`)
) ENGINE=InnoDB COMMENT='购物车';

-- 订单主表（全量结构：已含原 patch_rider / patch_enhancements 的配送、跑腿费、批量、取餐码唯一等列与索引）
-- 就餐方式 delivery_type：0自取 1配送 2堂食；堂食复用自取单的取餐码/核销流程，跑腿费为 0，不改表结构
-- 配送单 pickup_code / pickup_date 为 NULL，rider_id / delivery_status / delivery_location 仅配送单使用
CREATE TABLE IF NOT EXISTS `order_info` (
    `id`                BIGINT PRIMARY KEY AUTO_INCREMENT,
    `order_no`          VARCHAR(32) NOT NULL UNIQUE COMMENT '订单号',
    `user_id`           BIGINT NOT NULL,
    `stall_id`          BIGINT NOT NULL COMMENT '档口',
    `total_amount`      DECIMAL(10,2) NOT NULL COMMENT '总金额',
    `discount_amount`   DECIMAL(10,2) NOT NULL DEFAULT 0 COMMENT '优惠金额',
    `pay_amount`        DECIMAL(10,2) NOT NULL COMMENT '实付金额（含跑腿费）',
    `delivery_fee`      DECIMAL(8,2) NOT NULL DEFAULT 0.00 COMMENT '跑腿费（担保交易：送达后结算给配送员）',
    `user_coupon_id`    BIGINT NULL COMMENT '下单核销的 user_coupon 记录ID（精确退券）',
    `batch_no`          VARCHAR(64) NULL COMMENT '批量下单批次号（跨档口原子下单）',
    `pickup_code`       VARCHAR(8) NULL COMMENT '取餐码（自取/堂食单；配送单为NULL）',
    `pickup_date`       DATE NULL COMMENT '取餐码所属日期（保证当日档口内唯一，跨天可复用）',
    `delivery_type`     TINYINT NOT NULL DEFAULT 0 COMMENT '0自取 1配送 2堂食',
    `rider_id`          BIGINT NULL COMMENT '配送骑手(自取/堂食单为NULL)',
    `delivery_status`   TINYINT NULL COMMENT '0未分配 1配送中 2已送达(自取/堂食单为NULL)',
    `delivery_location` VARCHAR(100) NULL COMMENT '校内送达地点(宿舍楼/图书馆/教学楼等，配送单专用)',
    `status`            TINYINT NOT NULL DEFAULT 0 COMMENT '0待取餐 1已完成 2已取消',
    `merchant_status`   TINYINT NOT NULL DEFAULT 2 COMMENT '配送单商家备餐：0待接单 1已接单备餐中 2已出餐待抢单（自取/堂食恒为2，已并入原 patch_merchant_accept.sql）',
    `create_time`       DATETIME DEFAULT CURRENT_TIMESTAMP,
    `update_time`       DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    KEY `idx_user` (`user_id`),
    KEY `idx_stall_status` (`stall_id`,`status`),
    UNIQUE KEY `uk_pickup` (`stall_id`,`pickup_date`,`pickup_code`)
) ENGINE=InnoDB COMMENT='订单主表';

-- 订单明细表
CREATE TABLE IF NOT EXISTS `order_item` (
    `id`        BIGINT PRIMARY KEY AUTO_INCREMENT,
    `order_id`  BIGINT NOT NULL,
    `dish_id`   BIGINT NOT NULL,
    `dish_name` VARCHAR(50) NOT NULL COMMENT '菜名快照',
    `price`     DECIMAL(8,2) NOT NULL COMMENT '价格快照',
    `quantity`  INT NOT NULL DEFAULT 1,
    `limited`   TINYINT NOT NULL DEFAULT 0 COMMENT '下单时是否限量菜（决定退款是否补库存）'
) ENGINE=InnoDB COMMENT='订单明细';

-- 优惠券
CREATE TABLE IF NOT EXISTS `coupon` (
    `id`          BIGINT PRIMARY KEY AUTO_INCREMENT,
    `name`        VARCHAR(50) NOT NULL,
    `threshold`   DECIMAL(8,2) NOT NULL COMMENT '满减门槛',
    `amount`      DECIMAL(8,2) NOT NULL COMMENT '减免金额',
    `stock`       INT NOT NULL DEFAULT 0 COMMENT '发放总量',
    `expire_time` DATETIME NOT NULL COMMENT '过期时间',
    `status`      TINYINT NOT NULL DEFAULT 1 COMMENT '0停发 1发放中',
    `create_time` DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB COMMENT='优惠券';

-- 用户领券（每人每券唯一：防并发重复领取）
CREATE TABLE IF NOT EXISTS `user_coupon` (
    `id`        BIGINT PRIMARY KEY AUTO_INCREMENT,
    `user_id`   BIGINT NOT NULL,
    `coupon_id` BIGINT NOT NULL,
    `used`      TINYINT NOT NULL DEFAULT 0 COMMENT '0未使用 1已使用',
    `create_time` DATETIME DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY `uk_user_coupon` (`user_id`, `coupon_id`)
) ENGINE=InnoDB COMMENT='用户领券';

-- 评价表
CREATE TABLE IF NOT EXISTS `review` (
    `id`         BIGINT PRIMARY KEY AUTO_INCREMENT,
    `order_id`   BIGINT NOT NULL,
    `user_id`    BIGINT NOT NULL,
    `dish_id`    BIGINT NOT NULL COMMENT '被评价的菜品',
    `score`      TINYINT NOT NULL COMMENT '评分1-5',
    `content`    VARCHAR(255) COMMENT '评价内容',
    `create_time` DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB COMMENT='评价表';

-- 钱包流水
CREATE TABLE IF NOT EXISTS `wallet_record` (
    `id`          BIGINT PRIMARY KEY AUTO_INCREMENT,
    `user_id`     BIGINT NOT NULL,
    `type`        TINYINT NOT NULL COMMENT '1充值 2消费 3退款 4跑腿收入 5跑腿收入冲正',
    `amount`      DECIMAL(10,2) NOT NULL,
    `ref_order_no` VARCHAR(32) COMMENT '关联订单号',
    `create_time` DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB COMMENT='钱包流水';

-- 站内消息（原 patch_message_complaint：四端铃铛消息中心）
-- type: 0系统 1订单 2入驻 3投诉 4配送；is_read: 0未读 1已读
CREATE TABLE IF NOT EXISTS `sys_message` (
    `id`          BIGINT PRIMARY KEY AUTO_INCREMENT,
    `user_id`     BIGINT NOT NULL COMMENT '接收人 user.id',
    `title`       VARCHAR(60)  NOT NULL COMMENT '消息标题',
    `content`     VARCHAR(300) NOT NULL COMMENT '消息正文',
    `type`        TINYINT NOT NULL DEFAULT 0 COMMENT '0系统 1订单 2入驻 3投诉 4配送',
    `is_read`     TINYINT NOT NULL DEFAULT 0 COMMENT '0未读 1已读',
    `create_time` DATETIME DEFAULT CURRENT_TIMESTAMP,
    KEY `idx_msg_user` (`user_id`, `is_read`)
) ENGINE=InnoDB COMMENT='站内消息';

-- 投诉工单（原 patch_message_complaint + patch_enhancements 的 escalated 列）
-- 状态机：0待处理 →(商家回应)→ 1已回应 →(管理员裁定)→ 2已裁定
-- result: 1投诉成立 0投诉不成立；refund_amount: 裁定成立时的退款金额（>0 时走钱包退给学生，写退款流水）
-- escalated: 是否因商家超时未回应升级给管理员（定时任务或手动触发）
CREATE TABLE IF NOT EXISTS `complaint` (
    `id`             BIGINT PRIMARY KEY AUTO_INCREMENT,
    `order_id`       BIGINT NOT NULL COMMENT '关联订单 order_info.id',
    `student_user_id` BIGINT NOT NULL COMMENT '投诉人',
    `stall_id`       BIGINT NOT NULL COMMENT '被投诉档口',
    `type`           TINYINT NOT NULL COMMENT '1菜品质量 2漏发缺件 3配送问题 4服务态度',
    `content`        VARCHAR(300) NOT NULL COMMENT '投诉内容',
    `status`         TINYINT NOT NULL DEFAULT 0 COMMENT '0待处理 1商家已回应 2已裁定',
    `escalated`      TINYINT NOT NULL DEFAULT 0 COMMENT '是否因商家超时未回应升级给管理员',
    `reply`          VARCHAR(300) COMMENT '商家回应说明',
    `reply_time`     DATETIME COMMENT '回应时间',
    `verdict`        VARCHAR(300) COMMENT '管理员裁定说明',
    `result`         TINYINT COMMENT '1成立 0不成立',
    `refund_amount`  DECIMAL(8,2) NOT NULL DEFAULT 0.00 COMMENT '裁定退款金额',
    `admin_id`       BIGINT COMMENT '裁定管理员',
    `create_time`    DATETIME DEFAULT CURRENT_TIMESTAMP,
    `update_time`    DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    KEY `idx_cmpl_order` (`order_id`),
    KEY `idx_cmpl_stall` (`stall_id`, `status`)
) ENGINE=InnoDB COMMENT='投诉工单';

-- 骑手档案（原 patch_rider：管理员端维护的校园配送员档案，绑定 user 登录账号）
CREATE TABLE IF NOT EXISTS `rider` (
    `id`          BIGINT PRIMARY KEY AUTO_INCREMENT,
    `user_id`     BIGINT NOT NULL COMMENT '绑定的登录账号(user表)',
    `name`        VARCHAR(30) NOT NULL COMMENT '骑手姓名',
    `phone`       VARCHAR(20) COMMENT '手机号',
    `status`      TINYINT NOT NULL DEFAULT 1 COMMENT '0停用 1在岗',
    `create_time` DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB COMMENT='骑手表';

-- AOP 操作日志（原 patch_enhancements：可追溯）
CREATE TABLE IF NOT EXISTS `sys_operation_log` (
    `id`          BIGINT PRIMARY KEY AUTO_INCREMENT,
    `operator`    VARCHAR(64)  NOT NULL DEFAULT '匿名' COMMENT '操作人账号',
    `module`      VARCHAR(64)  NOT NULL COMMENT '业务模块',
    `action`      VARCHAR(64)  NOT NULL DEFAULT '' COMMENT '操作名',
    `method`      VARCHAR(200) NOT NULL DEFAULT '' COMMENT '方法签名',
    `params`      VARCHAR(500) NOT NULL DEFAULT '' COMMENT '参数（截断）',
    `cost_ms`     INT NOT NULL DEFAULT 0 COMMENT '耗时毫秒',
    `success`     TINYINT NOT NULL DEFAULT 1 COMMENT '1成功 0失败',
    `error`       VARCHAR(300) NOT NULL DEFAULT '',
    `create_time` DATETIME DEFAULT CURRENT_TIMESTAMP,
    KEY `idx_oplog_time` (`create_time`),
    KEY `idx_oplog_operator` (`operator`)
) ENGINE=InnoDB COMMENT='AOP 操作日志（可追溯）';

-- ============================================================
-- 初始角色（原 schema 三角色 + patch_rider 的 RIDER 角色）
-- 演示账号/食堂档口/菜品/权限/优惠券/骑手/配送单等全量数据见 sql/init_data.sql（可反复重置）
-- ============================================================
INSERT IGNORE INTO `role` (`role_code`,`role_name`) VALUES
('ADMIN','管理员'),('MERCHANT','档口商家'),('STUDENT','学生'),('RIDER','校园配送员');

-- ============================================================
-- 二、全量演示数据（账号/食堂档口/菜品分类/56 道菜与图片/权限/券/骑手/订单/钱包）
-- ============================================================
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
(51, 9, 9,  '烤鸡腿',     '蜜汁腌制',     8.00,  NULL, 0,  0, 240, 1),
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

-- ============================================================
-- 三、演示增量数据（近 30 天订单、骑手单、评价/投诉/消息/操作日志、跑腿收入）
-- ============================================================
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

-- ============================================================
-- 四、附：Redis 热销榜补成员（原 sql/seed_app_demo_redis.txt，非 SQL，需手动执行）
--    PowerShell 执行方式：
--      Get-Content -Raw -Encoding UTF8 sql\seed_app_demo_redis.txt | docker exec -i canteen-redis redis-cli
-- ============================================================
-- ZADD rank:sale 500 6 335 1 314 8 254 2 231 17 210 12 190 3 176 16 158 20 143 10 121 4 98 5
-- ZREVRANGE rank:sale 0 11 WITHSCORES
