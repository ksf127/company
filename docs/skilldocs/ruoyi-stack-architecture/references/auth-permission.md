# 登录与权限架构

覆盖双账号体系、JWT 与 Redis 会话、网关认证链、RBAC 权限点，以及 401/403 排查。

## 1. 双账号体系

| 体系 | 表 | 登录入口 | token 的 `aud` |
|---|---|---|---|
| PC 管理端（Sys） | `sys_user` | `/auth/login` | （PC 端） |
| 小程序 / App（App/C 端） | `sys_user_app` | `/auth/app/staff/login`、`/auth/app/login/password` | `miniapp` / `app` |

- 两套账号表独立，角色与权限可复用同一套 RBAC 表（按用户类型隔离授权）。
- 短信：`/auth/app/sms/send`、`/auth/app/sms/verify`；图形验证码：`GET /code`。
- 开放接口（第三方）走网关的开放接口路由 + 验签，不使用用户 token。

## 2. 令牌与会话

- JWT claims：`user_key`、`aud`、`user_id`、`username`。
- Redis 会话 key：`login_tokens:{aud}:{userKey}`；TTL 720 分钟；剩余有效期 ≤120 分钟时请求会刷新过期时间。
- 密码错误计数：`pwd_err_cnt:{user}`，连续 5 次锁定 10 分钟。
- 登出：删除 Redis 会话；token 本身无状态，但网关每次请求都校验 Redis 会话。
- 多端登录互不影响（按 `aud` 区分 key），同一端重复登录以最后签发的会话为准。

## 3. 网关认证链（AuthFilter）

`gateway` 的 `AuthFilter` 按顺序执行，任一步失败即返回：

1. 开放接口验签（仅开放接口路径）；
2. 内置匿名路径放行（登录、验证码、健康检查等）；
3. Nacos 白名单放行（按 profile 配置）；
4. 无 token → `401`；
5. 按 `aud` 做路径隔离（如 `aud=app` 的 token 不能访问管理端接口）；
6. Redis 会话校验（不存在 / 过期 → `401`）；
7. 注入用户头（`user_id`、`username`、`user_key`，供下游服务读取）。

相关过滤器：`ValidateCodeFilter`（验证码）、`BlackListUrlFilter`（黑名单）、`OpenApiRouteFilter`（开放接口路由）。

## 4. RBAC 权限

- 表：`sys_user`、`sys_role`、`sys_menu`、`sys_dept`、`sys_post` 及用户-角色、角色-菜单关联表。
- 权限点格式：`模块:资源:动作`，如 `system:user:add`。
- 后端：`@RequiresPermissions("模块:资源:动作")` 控制接口；`@InnerAuth` 限制服务间调用；`@DataScope` 做数据权限（按部门/区域过滤 SQL）。
- 前端：`getInfo()` 返回 `permissions` 与 `roles`；`getRouters()` 返回菜单树动态挂路由；按钮用 `v-hasPermi` / `v-hasRole`。
- 超管：`admin` 默认拥有 `*:*:*`；不要给普通角色配通配权限。
- 菜单类型：目录（M）、菜单（C）、按钮（F）；按钮的权限标识就是权限点。

## 5. 排查手册

| 现象 | 优先检查 |
|---|---|
| 所有接口 401 | Redis 是否可连；会话 key 是否被清；网关的 profile/namespace 是否与 auth 一致 |
| 某端 403 / 401 | token 的 `aud` 与请求路径是否匹配；跨端串用 token 会被网关按 aud 拦截 |
| 登录报密码错误 | `sys_user` / `sys_user_app` 是否对应正确体系；`pwd_err_cnt:{user}` 是否已达 5 次被锁 |
| 新接口 401 | 是否遗漏白名单（仅匿名接口需要）；是否带了 `Authorization` 头 |
| 按钮不显示 | 菜单按钮权限标识与后端 `@RequiresPermissions` 不一致；角色未授权；菜单 F 类型未加 |
| 菜单不显示 | 菜单未分配给角色；新增菜单后未重新登录/未刷新 permission store |
| 数据看不到 | `@DataScope` 数据权限按部门过滤；检查用户所在部门与数据归属 |
| 服务间调用 403 | 内部接口需要 `@InnerAuth` 且调用方通过 Feign 透传内部头 |

## 6. 安全约定

- 口令不写进代码、配置仓库与文档；测试账号由部署 skill 管理。
- 登录、短信、验证码接口必须限流（Sentinel）；错误提示不区分「用户不存在」与「密码错误」以外的内部信息。
- 验证码校验后立即从 Redis 删除，防重放。
- 开放接口验签时钟偏差设上限，签名参数参与排序后计算，避免重放。
