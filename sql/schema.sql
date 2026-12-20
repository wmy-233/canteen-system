-- ============================================================
-- 智慧校园食堂点餐系统 数据库结构脚本 schema.sql（全量合并版 v0.2）
-- 引擎统一 InnoDB，字符集 utf8mb4
-- 说明：原 6 个 SQL 文件已合并为两个全量脚本，只需按顺序执行两步：
--   1) sql/schema.sql（本文件：建库 + 20 张表 + 4 个角色）
--   2) sql/init_data.sql（全量演示数据 + 56 张菜品图片路径，可反复执行重置）
-- docker compose up -d 首次启动会自动按 01-schema.sql → 02-init_data.sql 执行
-- 已有旧库/旧数据卷请先重建（DROP DATABASE canteen; 或 docker compose down -v）；
-- 本文件使用 CREATE TABLE IF NOT EXISTS，不会给已存在的旧表补列
--
-- 本文件已包含原 patch_message_complaint / patch_rider / patch_enhancements 的全部结构：
--   · sys_message（站内消息）、complaint（投诉工单，含 escalated）、rider（骑手档案）、
--     sys_operation_log（AOP 操作日志）
--   · order_info 配送四列：delivery_type（0自取 1配送 2堂食）/ rider_id / delivery_status / delivery_location，
--     以及 delivery_fee / user_coupon_id / batch_no / pickup_code(NULL) / pickup_date / uk_pickup
--   · dish.is_limited、order_item.limited、user_coupon.uk_user_coupon、user_coupon_id 等
--   · RIDER 角色（角色权限点在 sql/init_data.sql 初始化）
-- 另已并入 origin/main 后续 patch_merchant_accept.sql 的 order_info.merchant_status 列
-- （0待接单 1已接单备餐中 2已出餐待抢单，默认2；自取/堂食恒为2）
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
