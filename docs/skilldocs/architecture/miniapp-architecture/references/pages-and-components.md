# 页面、组件与 API 层约定

## 1. 页面基础约定

- 路径 `src/pages/<域>/<页面>.vue`，统一 `<script setup lang="ts">`，状态用 `ref` / `computed`。
- 数据加载时机：

  | 页面类型 | 加载钩子 |
  |---|---|
  | 列表、需要返回后刷新的页面 | `onShow` |
  | 带参详情页、预填页 | `onLoad(options)` |

- 写操作成功返回：

  ```ts
  const pages = getCurrentPages()
  if (pages.length > 1) uni.navigateBack()
  else uni.reLaunch({ url: '/pages/index/index' })
  ```

- 状态行、标签文案与样式在 `computed` 拼装，模板只负责展示；缺字段给显式回退（如 `'-'` / 「未知」），不要在模板里做多级可选链判断。
- 展示用的派生值（到期日、剩余天数、状态文案、进度）由后端返回或 `computed` 计算，禁止硬编码业务数字与阈值。

## 2. 自定义 TabBar

需要按角色隐藏 tab 时：

1. 原生 tabBar 仅保留注册（tab 页仍在 `pages.json` 的 `tabBar.list` 中），在 tab 页 `onShow` 调 `uni.hideTabBar()`。
2. 用 `components/TabBar.vue` 渲染底部栏，项配置形如：

   ```ts
   const tabs = [
     { key: 'index', text: '首页', path: '/pages/index/index' },
     { key: 'workbench', text: '工作台', path: '/pages/workbench/workbench' },
     { key: 'batch', text: '批处理', path: '/pages/batch/batch', adminOnly: true },
     { key: 'mine', text: '我的', path: '/pages/mine/mine' },
   ]
   // 过滤：visibleTabs = computed(() => tabs.filter(t => !t.adminOnly || isAdminSession()))
   ```

3. 切换用 `uni.switchTab({ url })`（目标必须是 tab 页）。
4. `adminOnly` 只是体验优化，服务端仍需校验。

## 3. 扫码

- 调用：

  ```ts
  uni.scanCode({
    scanType: ['barCode', 'qrCode'],
    success: (res) => { /* res.result 为扫码内容 */ },
  })
  ```

- `onLoad` 收到 `code` / `query` 参数时自动触发处理，便于分享链接与自动化直接进入。
- MAC 校验正则：`^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$`。
- 没有 BLE 通信需求时不要引入蓝牙 API，避免额外权限与兼容问题。

## 4. 静态图与资源

- 设计图转 base64 内联到 `utils/assets.ts` 导出常量，模板用常量引用；`static/` 只保留设计图源文件。
- 原因：小程序运行时读取静态图路径易受分包/路径差异影响，内联最稳。
- 图片较大时注意分包体积；同一张图只内联一次，多处复用。

## 5. 短信倒计时

- 用 `setInterval` 每秒递减（从 60 开始），按钮在倒计时中禁用；
- 页面 `onUnload`（及必要时 `onHide`）清理定时器，避免泄漏与重复触发；
- 发送短信接口显式 `{ auth: false }`（登录前就要能发）。

## 6. API 层组织

每个业务域一个 `src/api/<域>.ts`：

```ts
// src/api/device.ts
import { http } from '@/utils/request'
import { USE_MOCK } from '@/config'
import { mockDeviceList } from '@/mock/data'

export interface DeviceVO {
  id: number
  sn: string
  status?: number
  statusText?: string
}

export const deviceApi = {
  list(params: { pageNum: number; pageSize: number }) {
    if (USE_MOCK) return Promise.resolve(mockDeviceList as any)
    return http.table<DeviceVO>('/operation/device/list', params)
  },
  detail(id: number) {
    if (USE_MOCK) return Promise.resolve(mockDeviceList[0] as any)
    return http.get<DeviceVO>(`/operation/device/${id}`)
  },
}
```

约定：
- 端点、请求/响应类型、后端 VO → 页面模型的映射集中声明在 api 文件；页面不出现字符串 URL。
- 类型字段与后端 VO 同名同义；可选字段用 `?` 兼容 mock 字面量。
- `USE_MOCK` 分支只在 api 层，页面不写 mock 判断。
- mock 数据放 `src/mock/data.ts`，字段同名同义（用户、状态字典、原因选项等）。
- 分页用 `http.table`；错误提示与登录跳转统一交给请求层。
