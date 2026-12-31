# 新小程序搭建检查清单

逐项勾选；未完成项写进待办。

## 1. 工程与配置

- [ ] uni-app CLI + Vue3 + Vite + TS 工程已初始化，`src/` 结构完整
- [ ] `.npmrc` 指向 npmmirror；依赖版本按参考版本对齐
- [ ] `.env.development` / `.env.production`：`VITE_APP_TITLE`、`VITE_API_BASE`、`VITE_USE_MOCK`
- [ ] `manifest.json`：`appid`、`setting{urlCheck:false,es6:true,minified:true}`、`vueVersion:"3"`
- [ ] `pages.json`：首页在首位、tab 页注册、`globalStyle` 配置
- [ ] `tsconfig.json`：`@/*` 路径别名、`@dcloudio/types`、strict

## 2. 请求与会话

- [ ] `utils/request.ts`：`BASE_URL` 取 `VITE_API_BASE`，默认 JSON，`compactData` 去空
- [ ] storage 键固定 `token` / `sessionUser`；`clearToken` 同时清 `sessionUser`
- [ ] `Authorization: Bearer <token>` 注入；`auth:false` 仅用于匿名接口
- [ ] 成功判定 `statusCode===200 && code===200`；`code===401` 跳登录；其他错误 toast
- [ ] `redirectToLogin` 防重复跳转；`http = {get,post,put,del,table}` 已导出
- [ ] 首屏页 `onShow` 调 `ensureLogin()`

## 3. 最小闭环

- [ ] 登录页：表单 → 匿名调登录接口 → 存 token 与 user → `reLaunch` 首页
- [ ] 首页能拉取业务数据并展示
- [ ] 退出登录：确认弹窗 → 尽力调登出接口 → 清会话 → `reLaunch` 登录页
- [ ] 写操作成功返回：有上级页则 `navigateBack`，否则 `reLaunch` 首页

## 4. 业务层

- [ ] 按域拆分 `api/<域>.ts`：端点、类型、VO→UI 映射集中在 api 层
- [ ] `mock/data.ts` 字段与后端同名同义；mock 分支只在 api 层
- [ ] 展示值（日期、剩余天数、状态文案）由后端返回或 `computed` 派生
- [ ] 自定义 `TabBar.vue`（如需要）按角色过滤；tab 页 `onShow` 调 `hideTabBar`
- [ ] 扫码页：`uni.scanCode` + `onLoad` 入参自动触发 + MAC 正则
- [ ] 设计图 base64 内联到 `utils/assets.ts`，`static/` 仅留源文件
- [ ] 倒计时定时器在页面卸载时清理

## 5. 后端对接

- [ ] 新端 `aud` 已定义；登录端点返回 `{access_token, user}`
- [ ] 登录校验端授权（`client_scope`）与账号类型
- [ ] 网关路由前缀已注册；`AuthFilter` 路径集合已包含该端
- [ ] 匿名路径在代码匿名列表与 Nacos `security.ignore.whites` 两处同步
- [ ] 服务端 `<端>app` 包：继承 `BaseController`，写操作用 `requireXxxUser()`
- [ ] 专属路径注册 `AppAudInterceptor(<aud>, "<提示>")`；共享路径用 `@RequiresPermissions`
- [ ] 数据域按账号类型/归属在服务端过滤
- [ ] 分析库查询独立数据源且不在事务内

## 6. 构建与验收

- [ ] `type-check` 通过
- [ ] `dev:mp-weixin` 编译正常；开发者工具已勾选不校验域名
- [ ] `build:mp-weixin` 发布构建成功
- [ ] 自动化回归：`cli.bat auto` + `miniprogram-automator` 跑通
- [ ] 每页覆盖：登录 → 首页 → 列表 → 详情 → 扫码 → 写操作 → 退出
- [ ] 截图非空、路由一致、data 关键字段断言通过
- [ ] 跨端令牌互调专属接口被拦截（受众隔离验证）
