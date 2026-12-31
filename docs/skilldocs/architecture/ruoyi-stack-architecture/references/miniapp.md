# 小程序架构（uni-app + Vue3 + Vite + TS）

面向 uni-app CLI 工程（微信小程序端），约定工程骨架、页面域、请求与会话、联调与自动化。

## 1. 工程骨架

```
<app>-miniapp/
├── src/
│   ├── pages/<域>/<页面>.vue      # 页面（script setup + ts）
│   ├── api/<域>.ts                # 接口与类型
│   ├── components/TabBar.vue      # 公共组件
│   ├── mock/data.ts               # mock 数据（字段同名同义）
│   ├── utils/request.ts           # 请求封装
│   ├── utils/figmaAssets.ts       # 原型切图资源
│   ├── config.ts                  # 环境配置
│   ├── pages.json                 # 页面注册与 tabBar
│   └── manifest.json
├── vite.config.ts
└── package.json
```

- 技术栈：uni-app CLI + Vue3 + Vite + TypeScript；编译产物 `dist/dev/mp-weixin`。
- 编译监听：`npm run dev:mp-weixin`；产物变化后仍需在微信开发者工具点「编译」。
- 页面注册：新增页面必须同步 `pages.json`（路径、标题、tabBar）。

## 2. 页面域（示例）

| 域目录 | 页面示例 |
|---|---|
| `pages/index` | 首页 / 数据总览 |
| `pages/login` | 登录（账号密码 / 扫码） |
| `pages/workbench` | 工作台入口 |
| `pages/scan` | 扫码 |
| `pages/battery` | 电池列表、详情、扫码绑定 |
| `pages/batch` | 批处理检测、检测报告、检测记录 |
| `pages/stock` | 出入库管理、入库 / 出库及记录 |
| `pages/produce` | 生产记录 |
| `pages/aftermarket` | 售后列表 / 详情、报修、退货、换货、回收 |
| `pages/maintain` | 维保开启 / 关闭及记录 |
| `pages/mine` | 我的、设置、资料、钱包、支付记录等 |

- `api/<域>.ts` 与页面域一一对应：`auth、user、dashboard、battery、batch、stock、produce、aftermarket、maintain`。
- 多端差异（管理端 / 经销商端 / C 端）共用一个工程时，按角色区分入口页面与可见菜单，不复制工程。

## 3. 请求与会话

- `config.ts` 读取环境变量：
  - `VITE_USE_MOCK`：`true` 走 `mock/data.ts`，联调时置 `false`；
  - `VITE_API_BASE`：指向 gateway，如 `http://127.0.0.1:8080`。
- `utils/request.ts` 统一封装：
  - header 携带 `Authorization: Bearer <token>`；
  - 统一处理 `code`、401 跳登录、错误 toast；
  - token 与 `sessionUser` 存本地 storage（`wx.setStorageSync` / `uni.setStorageSync`）。
- 登录接口：管理端用 `/auth/app/staff/login`（aud=miniapp），C 端用户用 `/auth/app/login/password`（aud=app），两套 token 不可混用。

## 4. 联调与自动化

1. 起后端：gateway + auth + system + 业务服务；进程参数带 `--spring.cloud.nacos.discovery.namespace=<profile>`。
2. 编译监听产出 `dist/dev/mp-weixin`。
3. 自动化：微信开发者工具 CLI

   ```bash
   cli.bat auto --project <dist/dev/mp-weixin> --auto-port 9421
   ```

   再用 `miniprogram-automator` 连接 `ws://127.0.0.1:9421`。
4. 页面断言思路：`wx.reLaunch` 跳转 → 轮询 `getCurrentPages()` 确认真实路由 → 读取 `page.data` 断言长度与关键字 → `mp.screenshot` 截图校验非空。
5. 自动化注意事项：
   - `mp.evaluate` 返回嵌套对象会丢成 `{}`，读页面数据先返回字符串再 `JSON.parse`；
   - 导航大面积超时：用 `cli.bat auto` 重置会话后重试，不要反复重连；
   - dev watcher 假死（源码改了 dist 不变）：杀旧 `vite-plugin-uni` 进程重启编译；
   - 登录态注入：`wx.request` 直取 token 写 storage，比驱动登录页稳定。

## 5. 新增页面蓝图

1. `src/pages/<域>/<页面>.vue`：`<script setup lang="ts">`，数据加载放 `onLoad/onShow`，展示派生值用 `computed`。
2. `src/api/<域>.ts` 增加接口函数与类型；mock 在 `src/mock/data.ts` 补同名同义数据。
3. `pages.json` 注册页面；如为 tab 页同步 tabBar。
4. 展示数字优先由后端返回（如到期日、剩余天数、进度），不在前端硬编码业务常量。
5. 可测试性：页面支持从路由参数进入（如 `sn` 直接触发预检），状态行在 `computed` 里拼装，模板只负责展示。
6. 联调前核对 `VITE_USE_MOCK=false`、`VITE_API_BASE` 指向 gateway。
