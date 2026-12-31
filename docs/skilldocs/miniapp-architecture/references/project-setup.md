# 工程骨架与初始化配置

uni-app CLI + Vue3 + Vite + TypeScript，微信小程序端。源码在 `src/`，编译产物 `dist/dev/mp-weixin`。
`<project>`、`<域>`、`<网关域名>` 为占位符，按新项目替换。

## 1. 初始化

```bash
# 使用 uni-app Vue3 + TS 模板初始化（模板名按当前 CLI 版本为准）
npx degit dcloudio/uni-preset-vue#vite-ts <project>
cd <project>
npm install
```

`.npmrc`：

```
registry=https://registry.npmmirror.com
```

依赖版本参考：

| 依赖 | 版本 |
|---|---|
| `@dcloudio/uni-app` 等 uni 系列 | `3.0.0-4060620250520001` |
| vue | `^3.4.21` |
| vite | `5.2.8` |
| typescript | `^5.4.5` |
| pinia | `^2.1.7` |
| sass / vue-tsc | 按脚手架默认 |

`package.json` 脚本固定：

```json
{
  "scripts": {
    "dev:mp-weixin": "uni.js -p mp-weixin",
    "build:mp-weixin": "uni.js build -p mp-weixin",
    "type-check": "vue-tsc --noEmit"
  }
}
```

## 2. 环境变量

`.env.development`：

```
VITE_APP_TITLE=<应用标题>
VITE_API_BASE=http://127.0.0.1:8080
VITE_USE_MOCK=false
```

`.env.production`：

```
VITE_APP_TITLE=<应用标题>
VITE_API_BASE=https://<网关域名>
VITE_USE_MOCK=false
```

`src/env.d.ts` 声明类型：

```ts
/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_APP_TITLE: string
  readonly VITE_API_BASE: string
  readonly VITE_USE_MOCK: string
}

interface ImportMeta {
  readonly env: ImportMetaEnv
}
```

`src/config.ts`：

```ts
export const USE_MOCK = import.meta.env.VITE_USE_MOCK === 'true'
```

## 3. vite.config.ts / tsconfig.json

```ts
import { defineConfig } from 'vite'
import uni from '@dcloudio/vite-plugin-uni'

export default defineConfig({
  plugins: [uni()],
})
```

`tsconfig.json` 要点：
- `compilerOptions.paths`: `"@/*": ["./src/*"]`；
- `types`: `["@dcloudio/types", "vite/client"]`；
- 开启 `strict`；
- `include`: `src/**/*.ts`、`src/**/*.d.ts`、`src/**/*.vue`。

## 4. manifest.json 要点

- `mp-weixin.appid`：项目对应的小程序 appid（测试号亦可）。
- `mp-weixin.setting`: `{ "urlCheck": false, "es6": true, "minified": true }`。
- `vueVersion`: `"3"`。
- 不要放与当前端无关的平台配置。

## 5. pages.json 要点

- 首页放 `pages` 第一位（也是登录后 `reLaunch` 的目标）。
- 需要原生 tabBar 时配置 `tabBar.list`；若用自定义 TabBar 按角色过滤，仍需保留 tab 页注册。
- `globalStyle` 统一导航栏样式与背景色。
- 新增页面必须在此注册，否则编译后访问报页面不存在或白屏。

## 6. src 目录职责

| 路径 | 职责 |
|---|---|
| `main.ts` | `createSSRApp(App)` + `createPinia()`，挂载应用 |
| `App.vue` | 仅放应用生命周期日志，不做鉴权 |
| `config.ts` | 读取 `VITE_USE_MOCK` 等开关 |
| `utils/request.ts` | 请求封装 + 会话存储 + 401 跳登录 |
| `utils/assets.ts` | 设计图 base64 内联常量 |
| `api/<域>.ts` | 端点、类型、VO→UI 映射 |
| `mock/data.ts` | mock 用户、状态字典、选项 |
| `components/TabBar.vue` | 自定义底部栏（按角色过滤） |
| `pages/<域>/<页面>.vue` | 页面 |
| `static/` | 设计图源文件（不直接运行时引用） |
