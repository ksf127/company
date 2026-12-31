# 前端架构（Vue3 管理端 / RuoYi-Vue3）

面向 Vue3 + Vite 管理端，约定依赖版本、目录分层、页面矩阵、路由权限、请求封装、样式与构建。

## 1. 依赖与版本（参考默认）

| 依赖 | 版本 |
|---|---|
| Vue | 3.4.31 |
| Vite | 5.4 |
| Element Plus | 2.7.6 |
| Pinia | 2.x |
| Tailwind | 4.x |
| ECharts | 5.5 |
| 代码编辑器 | monaco |
| 基础脚手架 | RuoYi-Vue3 3.6.5（`package.json` 中 `name: ruoyi`） |
| 导出 | xlsx-js-style / file-saver / html2pdf |

## 2. 工程结构

```
<app>-frontend/
├── src/
│   ├── api/<域>/             # 接口函数，按业务域拆分
│   ├── assets/               # 静态资源
│   ├── components/           # 通用组件 + echarts/ + <app>/{dashboard,device,monitoring}
│   ├── layout/               # Navbar / Sidebar / TagsView / Settings / AppMain
│   ├── router/index.js       # 公共与隐藏路由
│   ├── store/modules/        # app, dict, permission, settings, tagsView, user
│   ├── directive/            # v-hasPermi / v-hasRole / v-copyText
│   ├── hooks/                # 组合式函数（useDevice / useModel / useUnit ...）
│   ├── utils/                # request, permission, auth, <app>, pdf, requestQueue
│   ├── plugins/              # auth, cache, download, modal, tab
│   ├── config/<app>/         # 业务枚举、常量
│   ├── mock/<app>/           # 本地 mock
│   └── views/<域>/           # 业务页面
├── vite.config.js
├── vite.build.local.mjs      # 本机构建覆盖
└── permission.js             # 路由守卫
```

## 3. 页面矩阵（按域组织示例）

| 域目录 | 典型页面 |
|---|---|
| `dashboard` | 首页看板 |
| `device` | 设备列表、型号、通信模块、续费、项目、调拨 |
| `fault` | 告警规则、自定义告警、故障工单、知识库、实时故障、工况回放 |
| `afterSale` | OTA 升级 |
| `operation` | 指令、围栏、健康评估、工单、报废、质保 |
| `monitoring` | 全局监控、监控大屏、实时数据 |
| `statistics` | 统计报表 |
| `system` | 系统设置全部页面、个人中心、授权隐藏页 |
| 公共 | 登录、注册、401、404 |

> 新业务页面：`views/<域>/<页面>.vue` + `api/<域>/<模块>.js`，路由不写死在 `router/index.js`，而是由后端菜单表下发。

## 4. 路由与权限

- `router/index.js` 只放公共路由与隐藏路由：`/login`、`/register`、`/401`、404、字典/授权类隐藏页。
- 业务菜单全部来自后端菜单表：`permission.js` 路由守卫流程：
  1. 检查 token → 无 token 跳登录；
  2. `getInfo()` 取用户信息与权限集合；
  3. `generateRoutes()` 调 `getRouters` 取菜单树 → 转组件 → `addRoute`；
  4. `/dashboard` 无权限时回落到首个可访问菜单。
- 按钮级权限：`v-hasPermi="['域:资源:动作']"`、`v-hasRole="['admin']"`，权限不足直接移除 DOM，不靠隐藏。
- 新增菜单后需重新登录（或清 permission store）才能看到新路由。

## 5. 请求与导出

`utils/request.js` 约定：

- `baseURL = import.meta.env.VITE_APP_BASE_API`；请求头 `Authorization: Bearer <token>`。
- 响应判定 `res.data.code || 200`，非 200 弹错误；`401` 清 token 并弹重新登录。
- `responseType` 为 `blob` / `arraybuffer` 时直接返回原始数据，不做 code 判定。
- POST / PUT 1 秒内重复提交拦截（`requestQueue`）。
- 导出：表格用 `xlsx-js-style` + `file-saver`，PDF 用 `html2pdf`；大文件导出走后端流式接口，勿在前端拼表。

## 6. 样式约定

- 列表页基准组件：`DeviceListView.vue`——左侧客户树 + `div.filter-bar` 查询区 + 紧凑表格 + 固定分页 + `.op-btns` 操作列。
- 系统设置类页面：`form.filter-bar` 四列网格布局。
- 颜色统一走 CSS 变量 `--portal-*`；主色 `#4a7dff`。禁止在页面里写散装色值。
- 表格、表单、弹窗优先用 Element Plus 已有组件，样式覆盖写在页面 scoped 或公共样式变量里。

## 7. Vite 配置与构建

- `vite.config.js`：
  - 产物 `static/js/[name]-[hash].js`，入口 `static/js/index-<hash>.js`；
  - dev 端口 8081；`/api` 代理 gateway 8080；`/areas_v3` 代理 DataV 地图；
  - 生产构建启用 gzip 预压缩。
- 本机构建用 `vite.build.local.mjs` 覆盖：
  - `minify: 'terser'`
  - `target: 'esnext'`
  - `terserOptions.maxWorkers: 0`（禁用并发，规避 esbuild / DLP 问题）
- 构建前设置 `NODE_OPTIONS=--max-old-space-size=8192`。
- 发版到服务器的流程由独立部署 skill 负责，不在本文件重复。

## 8. 常见坑

| 现象 | 原因 / 处理 |
|---|---|
| 新页面 404 | 菜单未配置或未分配角色；进系统菜单管理补菜单 ↔ 组件路径一致 |
| 按钮不显示 | 权限点不在 `getInfo().permissions`；核对菜单按钮权限标识 |
| 构建卡死 / OOM | 提高 `NODE_OPTIONS`，并保持 terser + `maxWorkers: 0` |
| 接口 401 | token 过期或端不匹配；检查 `Authorization` 头与登录端 |
| 导出乱码 | blob 响应直接走下载，不要经 axios 拦截器转 JSON |
