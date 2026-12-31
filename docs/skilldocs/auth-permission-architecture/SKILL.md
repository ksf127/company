---
name: auth-permission-architecture
description: Design or troubleshoot login, token sessions, gateway auth, RBAC menu/button permissions, data scopes and multi-client token isolation for Spring Cloud systems. Use when building or debugging auth, 401/403 or missing buttons. Not for pure frontend UI.
---

# 登录与权限架构（通用蓝图）

适用于 Spring Cloud + Nacos + Redis + MySQL 的多服务后台系统（RuoYi-Cloud 风格为参考实现，不绑定具体项目）。按「服务划分 → 令牌会话 → 登录链路 → 网关鉴权 → RBAC 与数据范围 → 前端接入 → 多端隔离 → 验收」落地。

细节按需查阅：

- 令牌、会话、登录与多端端点：`references/token-session-and-login.md`
- 网关鉴权链、路径隔离、白名单与下游二次校验：`references/gateway-auth.md`
- RBAC 表结构、权限注解、权限下发与数据范围：`references/rbac-datascope.md`
- 管理端前端接入、端到端验收与故障排查：`references/frontend-and-troubleshooting.md`

## 1. 模块划分

| 模块 | 参考端口 | 职责 |
|---|---|---|
| gateway | 8080 | 统一入口、路由转发、令牌校验、验证码/黑名单/XSS 过滤 |
| auth | 9200 | 登录、登出、刷新、注册、短信验证码、令牌签发 |
| system | 9201 | 用户/角色/菜单/部门/岗位/字典、RBAC、数据范围、终端用户账户 |
| business | 9202 | 业务接口，使用权限注解鉴权 |
| common-security | — | TokenService、鉴权注解与切面、HeaderInterceptor、SecurityUtils |
| common-datascope | — | 数据范围切面 |

端口为参考默认值，同一系统内保持统一即可。配置放配置中心并按 namespace/profile 隔离；会话放 Redis；用户与权限表在 system 对应数据源。

## 2. 核心约束（先定死，再写代码）

1. **令牌与会话分桶**：JWT 至少含 `user_key`、`aud`、`user_id`、`username`；Redis 会话键统一 `login_tokens:{aud}:{userKey}`，TTL 720 分钟，剩余 ≤120 分钟自动续期。不同端 `aud` 不同、会话隔离，互不通用。
2. **账号体系独立**：管理端账号表与终端用户账号表分开，不要混表；权限模型可共用 RBAC 表，通过用户类型区分授权范围。
3. **密码与登录安全**：BCrypt 存储；强度策略前后端一致（建议 ≥8 位且含大小写字母、数字、特殊字符）；连续失败 5 次锁 10 分钟（计数放 Redis）；登录失败统一文案避免账号枚举；记录登录日志（成功/失败、IP、UA）。
4. **失效即踢下线**：改密、冻结、删除、授权时间变化时删除对应 Redis 会话；终端用户可通过 `token_version` 递增使旧令牌失效。
5. **鉴权两处兜底**：网关做令牌/受众/路径隔离；业务服务用注解做权限点校验，并对专属端接口做受众二次校验，防止绕过网关。
6. **权限点单一口径**：格式 `模块:资源:动作`（list/query/add/edit/remove/export/import），全通符 `*:*:*`。新增权限点必须同时落到三处：菜单表 `perms`、后端注解、前端权限指令，并给角色授权。
7. **管理员判定统一**：超管角色（如 `role_key=admin`）与超管用户（如 `user_id=1`）只保留一套判定口径，避免两处不一致。
8. **凭据不落代码与文档**：JWT 签名密钥、数据库口令、短信 AK/SK、第三方密钥全部走环境变量/配置中心。

## 3. 落地顺序

### 第 1 步：模块与配置

建 gateway / auth / system / business + common-security / common-datascope；配置注册中心、配置中心、Redis、数据源；确定各端 `aud` 常量（如 `AUD_ADMIN`、`AUD_MINIAPP`、`AUD_APP`）。

### 第 2 步：令牌与登录

实现 TokenService（签发、解析、按 `aud` 分桶存储、续期、踢下线、权限缓存刷新）与 SecurityUtils；再实现登录服务与端点：

- 管理端：`POST /auth/login`（账号密码 + 图形验证码）、`POST /auth/logout`、`POST /auth/refresh`。
- 多端端点建议在同一 auth 服务按端拆分（如员工端 `/auth/app/staff/login`、终端用户 `/auth/app/login/*`），签发各自的 `aud`，校验账号的端归属字段（如 `client_scope` / `account_type`）。
- 未开放的登录方式返回明确失败，不留半成品；登录响应统一返回 `access_token`、`expires_in`、必要的用户信息与改密标记。
- 短信：6 位数字、300 秒有效、60 秒发送间隔、手机号正则校验、日志脱敏；图形验证码 2 分钟有效，开关与拦截路径走配置。

### 第 3 步：网关鉴权链

在全局过滤器中按固定顺序处理：开放接口验签 → 内置匿名路径 → 配置中心白名单（无令牌放行，带令牌仍解析注入身份头）→ 无令牌 401 → 解析 JWT 取 `aud` → 按端做路径隔离 → 校验 Redis 会话 → 向下游注入用户头并移除外来伪造头。另配验证码、黑名单、XSS 过滤器。白名单支持热更新，避免代码与配置两处长期漂移。

### 第 4 步：业务服务鉴权

- `HeaderInterceptor` 从网关头还原登录用户放入上下文；`SecurityUtils` 提供当前用户与管理员判定。
- 注解 + 切面：`@RequiresLogin`、`@RequiresPermissions`（支持 AND/OR、通配符与全通）、`@RequiresRoles`、`@InnerAuth`（仅内部 Feign 调用；内部调用自动注入来源头，如 `from-source: inner`）。
- 下游专属端接口再加受众拦截器：校验 `aud` 是否匹配本接口允许的端，拒绝时建议返回明确的业务码/消息；注意有些实现返回 HTTP 200 + 业务 `code=401`，排查时不能只看 HTTP 状态码。

### 第 5 步：RBAC 权限与数据范围

权限表至少包含用户、角色、菜单（目录/菜单/按钮）、用户角色、角色菜单、部门、角色部门、岗位、用户岗位。权限下发接口只需登录态：

- 用户信息接口：返回 `{user, roles, permissions}`；权限每次重算，变化时刷新令牌缓存。
- 路由接口：按用户角色返回路由树（name/path/component/query/meta/children）；管理员返回全部；组件路径相对 `views/`，目录、菜单、外链分别处理。
- 数据范围切面：按 `data_scope`（1 全部、2 自定义、3 本部门、4 本部门及以下、5 仅本人）在查询条件拼过滤；可叠加账号类型/产品/项目隔离。**明确角色都不匹配时的收紧策略**，不要因兜底分支缺失变成不过滤。

### 第 6 步：管理端前端接入

请求层统一加 `Authorization: Bearer <token>`，按业务 code 判成败，401 清会话跳登录；登录页支持图形验证码与改密提示；路由守卫在无角色时先拉用户信息再动态注册路由；按钮级权限用指令控制并与后端权限点一致；侧边栏与路由完全由后端下发，不要前后端双写。

### 第 7 步：多端隔离

每端独立登录端点与 `aud`；网关维护每端可访问路径集合与匿名路径；终端用户专用前缀不要与管理端共用；内部接口只允许 Feign；终端用户踢下线用 `token_version`，不维护 `userId -> token` 映射。

## 4. 端到端验收清单

1. 登录成功拿到令牌；后续请求带 `Bearer` 可访问；无令牌返回 401。
2. 用户信息 → 路由 → 菜单显示 → 按钮显隐 → 接口权限（无权限 403）。
3. 数据范围：全部、自定义、本部门、本部门及以下、仅本人各验证一次；角色不匹配时结果应收紧而非放开。
4. 跨端访问被拒：管理端令牌调终端接口、终端令牌调管理端接口、小程序令牌调非共享路径。
5. 改密/冻结/删除后旧令牌立即失效；终端用户改密后 `token_version` 递增使旧令牌失效。
6. 验证码开启/关闭、黑名单、匿名路径带令牌仍注入身份头等边界场景。
7. 新增一个菜单按钮权限点，确认菜单表、后端注解、前端指令三处一致且角色授权后生效。

## 5. 高频故障速查

| 现象 | 优先排查 |
|---|---|
| 401 令牌为空 / 已过期 | 请求头是否带 `Bearer `；Redis 会话键的 `aud` 与 `userKey` 是否命中；白名单是否绕过了令牌解析 |
| 接口 403 | 注解权限点与菜单 `perms` 是否逐字一致；角色是否勾选；权限缓存是否刷新 |
| 跨端调用返回 200 但业务 code=401 | 下游受众拦截器生效，属预期隔离；查令牌 `aud` 与目标接口允许的端 |
| 菜单点不开 / 白屏 / 路由告警 | `component` 路径不存在、`route_name` 重复、同父级 `path` 重复 |
| 按钮不显示 | 前端指令字符串与菜单 `perms` 不一致，或角色未授权 |
| 权限改了不生效 | 重新进入/刷新触发用户信息重算，或重新登录 |
| 改密后旧令牌仍可用 | 是否执行删除会话；终端用户检查 `token_version` 是否递增 |
| 验证码不显示 / 不校验 | 验证码开关、`/code` 是否匿名放行、过滤器拦截路径是否匹配 |
| 测试环境鉴权像全放开 | 白名单是否误配 `/**`；不要通过关闭鉴权来排查 |
| 菜单/角色 SQL 报字段不存在 | 核对实际表前缀（历史表与无前缀表可能混用），以 mapper XML 为准 |

更多排查与前端接入细节见 `references/frontend-and-troubleshooting.md`。
