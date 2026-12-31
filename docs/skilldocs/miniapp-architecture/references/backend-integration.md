# 后端对接与多端令牌隔离

小程序端与管理端/APP 端共享一套 RuoYi-Cloud 体系时，后端需要配齐：登录端点、令牌受众（aud）、网关路由与鉴权、业务 controller。
`<aud>`、`<端>`、`<域>` 为占位符；示例值 `miniapp`、`app` 为常见取值。

## 1. 登录端点

- 员工/管理端小程序：`POST /auth/app/staff/login`，请求 `{ account, password }`，响应 `{ access_token, user }`。
- 后端校验：
  - 复用 `sys_user` 员工体系；
  - 校验端授权：`client_scope` 包含当前端（如 `both` 表示管理端与小程序都可登录）；
  - 校验账号类型属于该端允许集合（如 `account_type ∈ { internal, dealer }`）；
  - 签发 `aud=miniapp` 的令牌。
- C 端用户使用独立体系（如 `sys_user_app`）与独立登录端点，令牌 `aud=app`。两套令牌不可互用。

## 2. 请求路径约定

- 小程序请求基地址是网关（如 `http://127.0.0.1:8080`）。
- 管理端小程序业务路径直接写 `/operation/...`、`/dashboard/overview`、`/device/...`、`/auth/app/...`，**不要再加 `/app` 前缀**——`/app` 前缀专供 C 端 APP。
- 网关路由前缀要与 Nacos 路由配置一致；带 `StripPrefix` 的路由要核对转发后的实际路径。

## 3. 网关配置与白名单

1. 在 Nacos 网关路由中注册该端可访问的前缀（如 `/operation/**` → `modules-<biz>`）。
2. 在 `AuthFilter` 中把该端可访问路径加入：
   - 共享路径集合（多端都能访问的路径），或
   - 新端路径集合（仅该端可访问）。
3. 匿名路径（登录、发送短信、验证码）需**两处同步**：
   - 代码中的匿名列表（网关内置匿名路径）；
   - Nacos `security.ignore.whites`。
   只改一处会出现「本地直连正常、走网关 401」。

## 4. 服务端 controller 与受众隔离

服务端为新端新建 `<端>app` 包（例如 miniapp 端建 `miniappapp`）：

- controller 继承 `BaseController`，返回 `AjaxResult` 或 `TableDataInfo`。
- 写操作通过 `requireXxxUser()` 获取当前登录用户（从网关注入的用户头或安全上下文取），不要信任前端传的 userId。
- 专属路径注册受众拦截器：`AppAudInterceptor(<aud>, "<提示>")`，做二次受众校验，防止其他端令牌越权访问。
  - 典型现象：管理端令牌调小程序专属接口，HTTP 200 但 `code=401`——这是预期的受众隔离。
- 与其他端共享的路径用 `@RequiresPermissions("<模块>:<资源>:<动作>")` 做功能权限校验。

## 5. 数据域与业务规则

- 数据域按账号类型/归属过滤：如经销商只查自己名下设备、管理员看全量；过滤条件由服务端根据登录用户推导，不由前端传参数决定。
- 时间边界（到期、续期、统计区间）、状态流转（工单状态机）、单号生成规则全部放服务端，前端只展示。
- 列表分页、排序字段做白名单校验，防止注入。

## 6. 分析库 / 只读库查询

- 实时遥测等数据走分析库（如 GaussDB）时使用独立数据源（`@DS("<analysis>")`）。
- 查询必须放在事务外：`@Transactional` 会提前绑定主库连接，事务内切数据源不生效。
- 大查询加时间范围与 limit；接口返回做字段裁剪，避免把整表拖到小程序端。

## 7. 联调顺序

1. auth 服务起好，确认 `POST /auth/app/staff/login` 直连 9200 可返回 `{access_token, user}`。
2. 网关注册路由与白名单，确认经 8080 调登录与业务接口都通。
3. 小程序 `.env.development` 指向网关地址，`VITE_USE_MOCK=false`。
4. 用小程序端 token 调业务接口；再用其他端 token 调同一专属接口，确认被受众拦截器拒绝。
