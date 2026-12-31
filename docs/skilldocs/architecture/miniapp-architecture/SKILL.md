---
name: miniapp-architecture
description: 通用 uni-app Vue3 微信小程序工程蓝图：工程骨架、请求层、登录会话、API 层、页面约定、后端多端令牌网关对接与构建/自动化联调。当需要新建小程序、新增页面或接口、排查登录与鉴权问题时使用。不用于 Web 管理端或纯后端工作。
---

# 小程序架构（可复用蓝图）

技术栈固定为 uni-app CLI + Vue3 + Vite + TypeScript，源码 `src/`，编译产物 `dist/dev/mp-weixin`。按「工程骨架 → 请求层 → 登录会话 → API 层 → 页面约定 → 后端对接 → 构建联调」落地；细节查 `references/`。

## 1. 工程骨架

```text
<project>/
  .npmrc                  registry=https://registry.npmmirror.com
  .env.development        VITE_APP_TITLE / VITE_API_BASE=http://127.0.0.1:8080 / VITE_USE_MOCK=false
  .env.production         VITE_APP_TITLE / VITE_API_BASE=https://<网关域名> / VITE_USE_MOCK=false
  package.json            dev:mp-weixin / build:mp-weixin / type-check
  vite.config.ts          plugins:[uni()]
  tsconfig.json           paths @/* -> src/*，types @dcloudio/types + vite/client，strict
  src/
    main.ts               createSSRApp(App) + createPinia()
    App.vue               仅生命周期日志，不做鉴权
    manifest.json         mp-weixin.appid、setting{urlCheck:false,es6:true,minified:true}、vueVersion:"3"
    pages.json            页面路由 + tabBar + globalStyle
    config.ts             USE_MOCK = import.meta.env.VITE_USE_MOCK === 'true'
    env.d.ts              ImportMetaEnv 声明 VITE_APP_TITLE / VITE_API_BASE / VITE_USE_MOCK
    utils/request.ts      uni.request 封装 + 会话存储 + 401 跳登录
    utils/assets.ts       设计图 base64 内联常量（避免运行时读静态图）
    api/<域>.ts           端点、类型、VO→UI 映射集中声明
    mock/data.ts          mock 用户、状态字典、原因选项
    components/TabBar.vue 自定义底部栏（按角色过滤）
    pages/<域>/<页面>.vue  <script setup lang="ts">
    static/               设计图源文件
```

依赖版本参考：uni-app `3.0.0-4060620250520001`、vue `^3.4.21`、vite `5.2.8`、typescript `^5.4.5`、pinia `^2.1.7`、sass、vue-tsc。脚本固定为 `dev:mp-weixin`（`uni.js -p mp-weixin`）、`build:mp-weixin`、`type-check`。

细节见 `references/project-setup.md`。

## 2. 请求层约定

统一放在 `src/utils/request.ts`，页面与 api 层只调用它，不直接 `uni.request`。

- `BASE_URL = import.meta.env.VITE_API_BASE || ''`，业务 URL 只写网关路径（如 `/operation/device/list`、`/auth/app/staff/login`），base 由环境变量切换。
- storage 键固定：`token`、`sessionUser`。辅助方法：`getToken/setToken/clearToken`（清 token 同时清 sessionUser）、`getSessionUser/setSessionUser`、`isAdminSession()`、`ensureLogin()`、`redirectToLogin()`。
- `redirectToLogin()`：清会话、避免登录页重复跳转、`uni.reLaunch` 到登录页。
- `request<T>({url, method, data, header, auth})`：
  - 默认 `Content-Type: application/json`，用 `compactData` 剔除 undefined/null。
  - `auth !== false` 时无 token 直接跳登录并 reject `{code:401}`；有 token 加 `Authorization: Bearer <token>`。
  - 成功条件 `statusCode === 200 && body.code === 200`，resolve `body.data`；分页接口用 `requestTable` 取 `body.rows`。
  - `body.code === 401` 跳登录并 reject；其他业务错误 `uni.showToast(msg)`；网络失败 toast「网络异常，请稍后重试」。
- 导出 `http = {get, post, put, del, table}`；匿名接口（登录、发短信）显式传 `auth:false`。

细节与代码骨架见 `references/request-and-session.md`。

## 3. 登录与会话

- 登录页 `pages/login/login`：账号密码表单 → 匿名调用登录接口 → `setToken(access_token)` → `setSessionUser(user)` → toast → `uni.reLaunch` 到首页。
- 会话结构示例 `{id, name, account, role, roleType:'admin'|'dealer'}`，放 storage 即可，页面不强制引入 Pinia store。
- 鉴权守卫：首屏页 `onShow` 调 `ensureLogin()`；其余页面依赖请求层无 token/401 兜底跳转，不逐页写守卫。
- 退出登录：`showModal` 确认 → 尽力调用登出接口（失败忽略）→ `clearToken()` → `uni.reLaunch` 登录页。
- 角色差异：`isAdminSession()` 控制 TabBar 项、工作台分组、首页样式；**真实权限与数据域必须在服务端判定**，前端隐藏按钮只是体验优化。

细节见 `references/request-and-session.md`。

## 4. API 层与 Mock

- 每个业务域一个 `src/api/<域>.ts`，集中声明端点、请求/响应类型、后端 VO 到页面模型的映射。
- 类型字段与后端 VO 同名同义，可选字段用 `?` 兼容 mock 字面量；展示值（日期、剩余天数、状态文案）由后端返回或 `computed` 派生，禁止硬编码业务数字。
- `USE_MOCK` 为 true 时在 api 层分支返回 mock，页面不写 mock 分支；mock 数据放 `src/mock/data.ts`，字段同名同义。
- 分页接口用 `http.table`，错误提示与登录跳转统一交给请求层。

## 5. 页面与组件约定

- 路径 `src/pages/<域>/<页面>.vue`，`<script setup lang="ts">`，用 `ref/computed`。
- 数据加载：列表与需刷新页放 `onShow`；带参详情页、预填页放 `onLoad(options)`。
- 写操作成功返回：`getCurrentPages().length > 1 ? uni.navigateBack() : uni.reLaunch('/pages/index/index')`。
- 状态行、标签样式在 `computed` 拼装，模板只展示；缺字段给显式回退。
- 自定义 TabBar：需要按角色隐藏 tab 时，隐藏原生 tabBar（tab 页 `onShow` 调 `uni.hideTabBar`），用 `components/TabBar.vue` 渲染，项上标 `adminOnly` 由 `isAdminSession()` 过滤，切换用 `uni.switchTab`。
- 扫码：`uni.scanCode({scanType:['barCode','qrCode']})`；`onLoad` 收到 `code/query` 时自动触发处理，便于分享与自动化进入；MAC 正则 `^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$`。无 BLE 通信需求时不要引入蓝牙 API。
- 静态图：设计图转 base64 内联到 `utils/assets.ts`，模板用常量引用；`static/` 仅留源文件。
- 短信倒计时用 `setInterval` 每秒递减，页面卸载清理定时器。

细节见 `references/pages-and-components.md`。

## 6. 后端对接约定

- 登录端点：员工/管理端小程序用 `POST /auth/app/staff/login {account,password}`，后端复用 `sys_user`，校验端授权（如 `client_scope` 包含当前端、`account_type` 属于该端允许集合），签发 `aud=miniapp` 令牌，返回 `{access_token, user}`。
- 请求基地址是网关（如 `http://127.0.0.1:8080`）；管理端小程序业务路径直接写 `/operation/...`、`/dashboard/overview`、`/device/...`、`/auth/app/...`，**不要再加 `/app` 前缀**（`/app` 前缀专供 C 端 APP）。
- 网关要注册对应路由前缀，并在 `AuthFilter` 中把该端可访问路径加入共享集合或新端路径集合；匿名路径（登录、短信）在代码匿名列表与 Nacos `security.ignore.whites` 两处同步。
- 服务端新建 `<端>app` 包：controller 继承 `BaseController`，返回 `AjaxResult` 或 `TableDataInfo`；写操作通过 `requireXxxUser()` 取当前用户；专属路径注册 `AppAudInterceptor(<aud>, "<提示>")` 做二次受众校验；与其他端共享的路径用 `@RequiresPermissions`。
- 数据域按账号类型/归属过滤（如经销商只查自己名下设备），时间边界、状态流转、工单号规则都放服务端。
- 实时遥测走分析库/只读库（如 GaussDB）时用独立数据源且查询放事务外，避免事务连接绑定主库导致数据源切换失效。

细节见 `references/backend-integration.md`。

## 7. 构建、联调与自动化

- 开发编译：`npm run dev:mp-weixin`，产物 `dist/dev/mp-weixin`；发布构建 `npm run build:mp-weixin`；类型检查 `npm run type-check`。
- 微信开发者工具打开 `dist/dev/mp-weixin`，勾选「不校验合法域名、web-view、TLS 以及 HTTPS 证书」；本地联调 `VITE_API_BASE=http://127.0.0.1:8080`。
- 后端本地端口约定：gateway 8080 / auth 9200 / system 9201 / business 9202；启动参数按环境带 Nacos namespace；打包前先停对应进程再用 `mvn -pl modules/<模块> -am -DskipTests package -q`。
- 自动化回归：`cli.bat auto --project <dist/dev/mp-weixin> --auto-port 9421`，`miniprogram-automator` 连接 `ws://127.0.0.1:9421`。
  - 读页面数据必须 `mp.evaluate` 返回字符串再在外部 `JSON.parse`（返回嵌套对象会丢成 `{}`）。
  - 导航在 `evaluate` 内把 `wx.reLaunch/navigateTo` Promise 化并留 2–4 秒等待。
  - 登录态可用 `wx.request` 直调登录接口取 token，再 `wx.setStorageSync('token', tk)` 并写入 `sessionUser`。
  - 自动化大面积超时时重跑 `cli.bat auto` 重置会话，不要反复重连。
- 每页回归至少覆盖：登录 → 首页 → 列表 → 详情 → 扫码 → 写操作 → 退出。

细节与脚本骨架见 `references/build-and-automation.md`。

## 8. 高频避坑

| 现象 | 处理 |
|---|---|
| 请求 401 直接跳登录 | 检查 token 是否写入、`Authorization` 是否带 `Bearer `、接口是否误传 `auth:false` |
| 管理端令牌调小程序专属接口返回 200 但 `code=401` | 服务端 `AppAudInterceptor` 受众校验，属预期隔离 |
| 网关 401 但本地直连服务正常 | 路由前缀/StripPrefix、匿名路径与 Nacos 白名单未同步 |
| 小程序页面白屏/打包异常 | `pages.json` 缺路由、`manifest.json` 配置缺失、静态图未内联 |
| dev 编译产物不更新 | 杀掉旧 `vite-plugin-uni` 进程后重启编译；产物变化后仍需在开发者工具点「编译」 |
| PowerShell 长命令或中文脚本乱码 | 写成独立 ASCII `.ps1` 用 `powershell -ep bypass -f` 执行 |
| 后台进程随会话结束被杀 | 用 WMI `Win32_Process.Create` 拉起，脱离 shell 作业树 |
| 源文件读取为密文/不可编辑 | 若仓库有透明加密，改读 `dist` 明文产物核对逻辑，或用脚本读写并回读验证 |

## 9. 新小程序搭建清单

1. 初始化 uni-app CLI + Vue3 + Vite + TS 工程，配置 `.npmrc`、环境变量、`manifest.json`、`pages.json`、`tsconfig.json`。
2. 建 `utils/request.ts`、`config.ts`、`env.d.ts`，固定 `token`/`sessionUser` 存储键与 401 跳转。
3. 建登录页与首页，打通「登录 → 存 token → 拉首页数据」最小闭环。
4. 按业务域拆 `api/*.ts` 与 `mock/data.ts`，页面只消费 api。
5. 加自定义 `TabBar`（如需按角色隐藏）与扫码页、详情页、写操作页。
6. 后端配好：新端 `aud`、登录端点、网关路由与鉴权路径、`AppAudInterceptor`、业务 controller。
7. 本地联调 → `type-check` → `build:mp-weixin` → 微信开发者工具验证 → 自动化逐页回归。

逐项勾选见 `references/new-project-checklist.md`。

## 参考文件

- `references/project-setup.md`：工程骨架、依赖版本、环境变量、`manifest/pages.json/tsconfig` 配置细则。
- `references/request-and-session.md`：请求层封装、storage 键、401 跳转、登录会话与退出流程。
- `references/pages-and-components.md`：页面生命周期、返回逻辑、自定义 TabBar、扫码、静态图、定时器。
- `references/backend-integration.md`：登录端点、端隔离（aud / 拦截器）、网关路由与白名单、数据域、只读库。
- `references/build-and-automation.md`：编译构建、本地联调、miniprogram-automator 自动化与脚本注意事项。
- `references/new-project-checklist.md`：新小程序搭建逐项检查清单。
