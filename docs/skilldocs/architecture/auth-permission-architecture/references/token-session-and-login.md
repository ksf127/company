# 令牌、会话与登录细节

## 1. JWT 与 Redis 会话

### JWT Claims

| Claim | 说明 |
|---|---|
| `user_key` | 会话主键，管理端可用 `user_id`，终端用户可用手机号/账号 ID，保证同端唯一 |
| `aud` | 令牌受众，如 `admin` / `miniapp` / `app`，不同端必须不同 |
| `user_id` | 用户 ID |
| `username` | 登录名（展示与日志用） |
| `client_scope`（可选） | 账号可登录的端范围，用于登录时校验与网关路径隔离 |

签名密钥从环境变量或配置中心读取，禁止写死在代码/文档里；密钥轮换需考虑旧令牌失效策略。

### Redis 键规范

| 用途 | 键 | 值 / TTL |
|---|---|---|
| 登录会话 | `login_tokens:{aud}:{userKey}` | 登录用户对象（含权限集合）；TTL 720 分钟 |
| 续期阈值 | 同上 | 剩余 ≤ 120 分钟时请求自动刷新 TTL |
| 密码失败计数 | `pwd_err_cnt:{user}` 或 `pwd_err_cnt:{aud}:{account}` | 失败次数；连续 5 次锁定 10 分钟，成功登录后清除 |
| 图形验证码 | `captcha_codes:{uuid}` | 验证码答案；TTL 2 分钟，校验后删除 |
| 短信验证码 | `sms_code:{scene}:{mobile}`（示例） | 6 位数字；TTL 300 秒；发送间隔 60 秒 |
| 开放接口防重放 | `open_nonce:{appId}:{nonce}`（示例） | 短 TTL，重复即拒绝 |

令牌解析时统一去掉 `Authorization` 的 `Bearer ` 前缀；缺少、格式错误、签名不合法、过期均按 401 处理。

### 令牌生命周期必须处理的事件

- 登录：签发 JWT 并写入会话；同一用户重复登录是否允许由业务决定，多端之间互不影响（按 `aud` 分桶）。
- 请求：网关校验 JWT 后校验 Redis 会话存在；不存在即 401（支持主动踢下线）。
- 续期：剩余有效期 ≤ 阈值时刷新 TTL；可在网关或统一拦截器内完成。
- 登出：删除当前 `aud` 下的会话。
- 改密、重置密码、冻结、删除、授权时间变化、管理员强制下线：删除对应会话。
- 权限变更：刷新会话中的权限缓存或让权限重算；前端重新获取用户信息后生效。
- 终端用户：可用 `sys_user_app.token_version` 递增使旧令牌全部失效（解析时比对 claim 与会话/库中的版本号），无需维护 `userId -> token` 映射。
- 登录日志：记录成功/失败、账号、IP、UA、结果与消息；失败日志注意脱敏，不记录明文密码。

## 2. 账号体系

管理端与终端用户分表，不要混用：

| 字段 | 管理端账号 `sys_user` | 终端用户 `sys_user_app` |
|---|---|---|
| 登录名 | `user_name` | `user_name`（通常为手机号） |
| 密码 | `password`（BCrypt） | `password`（BCrypt） |
| 状态 | `status`、`del_flag` | `status`、`del_flag` |
| 端归属 | `client_scope`（如 both/app/admin/admin-only）、`is_pc_client`、`account_type`（如 internal/dealer） | 无 |
| 有效期 | `valid_time`（可空，过期禁止登录） | 无 |
| 第三方标识 | 无 | `openid`（可选） |
| 失效控制 | 删除 Redis 会话 | `token_version` 递增 + 删除会话 |
| 登录痕迹 | 登录日志表 | `login_ip`、`login_date` |

> 较老项目可能存在 `old_` 前缀历史表与无前缀新表并存，写 SQL 前以 mapper XML 与数据库实际表名为准，不要按“去前缀”想当然修改。

参考 DDL（按需增删字段）：

```sql
CREATE TABLE sys_user (
  user_id      BIGINT       NOT NULL AUTO_INCREMENT,
  user_name    VARCHAR(64)  NOT NULL,
  password     VARCHAR(100) NOT NULL,
  status       CHAR(1)      NOT NULL DEFAULT '0',
  del_flag     CHAR(1)      NOT NULL DEFAULT '0',
  account_type VARCHAR(32)  DEFAULT NULL,
  client_scope VARCHAR(32)  DEFAULT 'both',
  valid_time   DATETIME     DEFAULT NULL,
  create_time  DATETIME     DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (user_id),
  UNIQUE KEY uk_user_name (user_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE sys_user_app (
  id            BIGINT       NOT NULL AUTO_INCREMENT,
  user_name     VARCHAR(32)  NOT NULL,
  password      VARCHAR(100) NOT NULL,
  openid        VARCHAR(128) DEFAULT NULL,
  status        CHAR(1)      NOT NULL DEFAULT '0',
  del_flag      CHAR(1)      NOT NULL DEFAULT '0',
  token_version INT          NOT NULL DEFAULT 0,
  login_ip      VARCHAR(128) DEFAULT NULL,
  login_date    DATETIME     DEFAULT NULL,
  create_time   DATETIME     DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uk_user_name (user_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
```

## 3. 登录链路

### 管理端账号密码登录

```text
POST /auth/login {username, password, code, uuid}
  1. 校验图形验证码（开关启用时；从 Redis 取 captcha_codes:{uuid}，一次有效）
  2. 检查 IP 是否在黑名单
  3. 查询账号：不存在/已删除/已冻结/超出有效期 -> 统一失败提示
  4. 检查失败计数是否达到锁定阈值 -> 直接拒绝
  5. BCrypt 校验密码；失败则计数 +1，达到 5 次锁定 10 分钟，写失败日志
  6. 成功则清失败计数
  7. 校验 client_scope 与目标端匹配（管理端应允许 PC 登录）
  8. 签发 aud=admin 的 JWT 并写 Redis 会话；写成功日志
  9. 返回 access_token、expires_in、need_change_password（弱密码/初始密码标记）等
```

账号不存在与密码错误返回同一提示，避免账号枚举。

### 多端登录端点（建议按端拆分）

| 端 | 参考端点 | 账号来源 | `aud` | 额外校验 |
|---|---|---|---|---|
| 管理端 PC | `POST /auth/login` | `sys_user` | `admin` | 图形验证码、`client_scope` 允许 PC |
| 员工端小程序 | `POST /auth/app/staff/login` | `sys_user` | `miniapp` | `client_scope` 允许、`account_type` 限制、经销商类账号必须有手机号 |
| 终端用户 | `POST /auth/app/login`、`/auth/app/login/password`、`/auth/app/sms/login`、`/auth/app/sms/register`、`/auth/app/sms/password/reset`、`/auth/app/password/change`、`DELETE /auth/app/logout` | `sys_user_app` | `app` | 手机号格式、短信验证码 scene、`token_version` |

- 各端登录响应可统一 `{access_token, expires_in, user:{...}}` 结构，员工端用户信息可含 `id/account/name/roleType/phonenumber`。
- 未开放的登录方式（如第三方一键登录）直接返回明确失败占位，不要留半成品实现。
- 终端用户短信登录时未注册手机号是否自动建号，由业务明确约定并记录在接口文档中。

### 短信验证码

- 发送：`POST /auth/app/sms/send {mobile, scene}`；`scene` 示例：`login`、`change-mobile`、`reset-password`、`bind-mobile`、`verify-mobile`，模板码按 scene 取配置。
- 校验：`POST /auth/app/sms/verify {mobile, code}`，用于改手机号等二次校验；登录/注册场景在登录接口内部消费验证码。
- 规则：6 位数字、300 秒有效、60 秒发送间隔、手机号正则 `^1[3-9]\d{9}$`、发送与校验日志脱敏（如 `138****0000`）、验证码一次性使用。
- 第三方短信密钥只从环境变量/配置中心读取。

### 图形验证码

- `GET /code` 返回 `{captchaEnabled, uuid, img}`；Redis 键 `captcha_codes:{uuid}`，2 分钟有效。
- 开关由配置控制（如 `security.captcha.enabled`）；关闭时前端隐藏验证码输入，后端跳过校验。
- 网关验证码过滤器只拦截登录/注册等明确路径，`/code` 必须在匿名放行范围内。

## 4. 登录返回示例

```json
{
  "code": 200,
  "msg": "操作成功",
  "data": {
    "access_token": "<jwt>",
    "expires_in": 43200,
    "need_change_password": false,
    "user": {
      "id": 1,
      "account": "admin",
      "name": "管理员",
      "roleType": "admin",
      "phonenumber": "138****0000"
    }
  }
}
```

## 5. 安全约束

- JWT 签名密钥、数据库口令、短信 AK/SK、第三方密钥禁止写死进代码、配置文件或文档；使用环境变量/配置中心，并在交付文档中只写变量名。
- 密码只存 BCrypt 哈希，日志、接口响应、异常信息中不得出现明文密码。
- 登录、改密、重置密码接口建议加频率限制；验证码与短信验证码都必须一次性消费。
