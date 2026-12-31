# 管理端前端接入与故障排查

## 1. 前端接入（Vue3 + Pinia 示例）

### 请求层

- `baseURL` 来自环境变量（如 `VITE_APP_BASE_API`）；开发环境由构建工具代理到网关。
- 请求拦截器附加 `Authorization: Bearer <token>`。
- 响应拦截器按业务 `code` 判断成败；`code=401` 时提示并清本地会话、跳转登录页（避免多个并发请求重复弹窗）。
- 登出时即使后端请求失败，也要清本地令牌与状态。

```ts
// 示例：axios 拦截器要点
service.interceptors.request.use((config) => {
  const token = getToken()
  if (token) config.headers.Authorization = `Bearer ${token}`
  return config
})

service.interceptors.response.use(
  (res) => {
    const { code, msg, data } = res.data
    if (code === 200) return data
    if (code === 401) {
      clearSession()
      router.push('/login')
      return Promise.reject(new Error(msg || '登录已失效'))
    }
    return Promise.reject(new Error(msg || '请求失败'))
  },
  (err) => {
    if (err.response?.status === 401) {
      clearSession()
      router.push('/login')
    }
    return Promise.reject(err)
  }
)
```

### 令牌存储

- 放在 Cookie（如 `Admin-Token`）或安全的本地存储中，记录令牌与过期信息。
- 不要只靠前端过期时间判断有效性；后端 Redis 会话失效时以接口 401 为准。
- 页面刷新后从存储恢复 token，再由路由守卫拉取用户信息。

### 登录页

- 初始化时请求 `GET /code` 获取图形验证码与 `captchaEnabled`；关闭验证码时隐藏输入框、不校验验证码字段。
- 登录成功后保存 `access_token`；若返回 `need_change_password=true`，提示或跳转改密流程。
- 支持路由 `redirect` 参数回跳；无 `redirect` 时跳默认主页。
- 登录失败提示使用后端统一文案，不在前端暗示“账号不存在”还是“密码错误”。

### 路由守卫

1. 白名单仅放登录、注册等极少数公开页。
2. 无令牌访问受保护页 → 跳登录并带 `redirect`。
3. 有令牌但 Pinia 中无角色/用户信息 → `await getUserInfo()` 获取 `{user, roles, permissions}`。
4. 再调用 `generateRoutes()` 拉取路由树并逐个 `addRoute`。
5. `getUserInfo` 失败（401/500 等）→ 清会话并跳登录。
6. 落地页优先默认首页（如 `/dashboard`）；无权限则找第一个可访问路径或跳 401 页。

### 动态路由

- 侧边栏与业务路由均由后端路由树生成，`dynamicRoutes` 保持为空，不要前后端双写一套路由。
- `filterAsyncRouter` 将布局组件（`Layout`）、父级视图（`ParentView`）、内链（`InnerLink`）映射为实际组件；其余通过 `import.meta.glob('./../../views/**/*.vue')` 按 `component` 匹配懒加载。
- 外链菜单在新窗口打开；内链按约定渲染 iframe/跳转。
- 后端返回 `component` 不存在时会出现“菜单点不开/白屏/路由告警”，需在菜单保存时校验路径存在。

### 按钮级权限指令

```ts
// v-hasPermi 示例思路
const perms = usePermissionStore().permissions
const has = (required: string[]) =>
  perms.includes('*:*:*') || required.some((p) => perms.includes(p))
```

- `v-hasPermi` 校验权限点，`v-hasRole` 校验角色；`*:*:*` 与 `admin` 全通。
- 页面没有对应按钮时无需创建按钮菜单记录；有按钮但没授权时按钮隐藏。
- 指令移除按钮 DOM 只是体验优化，安全仍靠后端接口鉴权。
- 权限变化后需刷新或重新进入页面，触发 `getInfo` 重算后权限才会更新。

## 2. 端到端验收脚本（手工）

| 序号 | 操作 | 通过标准 |
|---|---|---|
| 1 | 未登录访问受保护接口 | HTTP 401 |
| 2 | 登录页获取验证码并登录 | 返回令牌；错误密码提示统一；连续 5 次失败后锁定 10 分钟 |
| 3 | 刷新页面 | 本地令牌恢复，能自动拉取用户信息与路由 |
| 4 | 登录后访问首页 | 菜单树与后端配置一致，无控制台路由告警 |
| 5 | 无按钮权限账号查看含该按钮页面 | 按钮不显示；直接调接口返回 403 |
| 6 | 授权菜单/按钮后重新进入 | 菜单与按钮出现；接口可访问 |
| 7 | 不同 `data_scope` 账号查看列表 | 结果范围符合定义；角色不匹配时结果收紧 |
| 8 | 管理端令牌调终端接口 / 终端令牌调管理端接口 | 被拒（HTTP 401/403 或业务 code=401） |
| 9 | 修改密码/冻结账号后使用旧令牌 | 立即 401/失效 |
| 10 | 登出后重放旧令牌 | 401（Redis 会话已删除） |
| 11 | 白名单接口带令牌访问 | 正常访问，且能获取当前用户信息 |
| 12 | 验证码关闭开关 | 登录不再要求验证码，接口行为一致 |

## 3. 高频故障排查表

| 现象 | 排查重点 | 处理 |
|---|---|---|
| 401“令牌不能为空”/已过期 | 请求头是否带 `Bearer `；前端是否保存/恢复了 token；是否请求了不需要鉴权的路径 | 检查请求拦截器与存储；用 curl 带 token 复现；确认后端解析逻辑 |
| 401 但令牌明明存在 | Redis 会话键按 `aud` 是否命中（键 `login_tokens:{aud}:{userKey}`）；`aud` 缺省值是否一致；会话是否被踢 | 直接查 Redis 键；确认登录端签发的 `aud` 与网关解析一致 |
| 接口 403 | `@RequiresPermissions` 与菜单 `perms` 逐字不一致；角色未勾选；逻辑 AND/OR 用错；权限未刷新 | 对照菜单表、注解、前端指令三处；重新登录/刷新权限缓存 |
| 跨端调用 HTTP 200 但业务 code=401 | 下游受众拦截器校验 `aud` 不匹配，属预期隔离 | 用对应端的令牌调用；检查网关隔离集合与接口所属端 |
| 带 token 访问白名单接口拿不到用户 | 白名单分支直接放行，未解析令牌 | 改为白名单且带令牌时仍解析并注入身份头 |
| 菜单点不开 / 白屏 / 控制台路由告警 | `component` 相对路径不存在；`route_name` 重复；同父级 `path` 重复；组件未在 `views` 下 | 对照路由树逐项检查；前端匹配 `views/**/*.vue` 的 glob 路径大小写 |
| 按钮不显示 | `v-hasPermi` 字符串与 `perms` 不一致；角色未授权；直接改库后缓存未刷新 | 核对三处字符串；给角色勾选按钮；重新登录确认 `getInfo` 返回包含该权限 |
| 权限改了不生效 | 会话中权限缓存未更新，前端未重新拉取 `getInfo` | 刷新令牌权限缓存或重新登录；前端重新进入页面 |
| 改密后旧令牌仍可用 | 改密流程未删除 Redis 会话；终端用户 `token_version` 未递增；多端会话未全部失效 | 改密后清理对应用户会话；终端用户解析时校验版本号 |
| 验证码不显示 / 不校验 | `security.captcha.enabled` 配置；`/code` 是否匿名放行；验证码过滤器拦截路径与实际登录路径不一致；Redis 未连通 | 检查配置与网关白名单；用 curl 看 `/code` 返回；查看 Redis 键是否写入 |
| 测试环境鉴权像全放开 | 白名单误配 `/**` 或大范围前缀；测试配置关闭了鉴权 | 收紧白名单；开启鉴权排查；不要用关闭鉴权解决 401/403 |
| 登录日志/菜单角色 SQL 报字段不存在 | 库表历史前缀（如 `old_sys_*`）与无前缀表混用；改表未同步 Mapper | 以数据库实际表名与 mapper XML 为准，逐个核对 |
| 网关重启后单服务 503 | 网关路由指向的服务未启动/未注册，或服务名大小写与实际不一致 | 查注册中心实例与网关路由配置；确认业务服务已启动并注册 |
| 短信验证码 60 秒限制失效/可重放 | 验证码校验后未删除；发送间隔未用 Redis 原子操作控制 | 校验成功即删除键；发送前 SETNX/原子计数控制间隔 |

## 4. 安全复查

- JWT 密钥、数据库口令、短信 AK/SK、第三方密钥不落代码、不落文档，只从环境变量/配置中心读取。
- 登录失败提示统一；日志不记录明文密码与完整验证码。
- 每个业务接口都有登录校验 + 权限点校验；内部接口用 `@InnerAuth`；专属端接口加受众校验。
- 不匹配角色时的数据范围策略明确且已测试；越权测试覆盖跨端、跨部门与无权限账号。
