# 请求层与会话

统一封装在 `src/utils/request.ts`；页面与 `api/<域>.ts` 只调用它，**不直接 `uni.request`**。

## 1. 常量与存储键

- `BASE_URL = import.meta.env.VITE_API_BASE || ''`；业务 URL 只写网关路径（如 `/operation/device/list`、`/auth/app/staff/login`），切换环境只改环境变量。
- storage 键固定为 `token`、`sessionUser`，禁止各页面自定义键名。

## 2. 会话辅助方法

| 方法 | 行为 |
|---|---|
| `getToken()` / `setToken(t)` | 读写 `token` |
| `clearToken()` | 同时清 `token` 与 `sessionUser` |
| `getSessionUser()` / `setSessionUser(u)` | 读写 `sessionUser` |
| `isAdminSession()` | 判断当前会话角色（如 `roleType === 'admin'`），只用于展示层 |
| `ensureLogin()` | 无 token 时调用 `redirectToLogin()` 并返回 false |
| `redirectToLogin()` | 清会话 → 防重复跳转 → `uni.reLaunch` 登录页 |

`redirectToLogin()` 要点：

```ts
export function redirectToLogin() {
  clearToken()
  const pages = getCurrentPages()
  const cur = pages[pages.length - 1]?.route || ''
  if (cur.includes('pages/login')) return          // 已在登录页，避免重复跳转
  uni.reLaunch({ url: '/pages/login/login' })
}
```

## 3. request 封装

入参 `request<T>({ url, method = 'GET', data, header, auth = true })`：

1. **数据处理**：默认 `Content-Type: application/json`；用 `compactData` 剔除值为 `undefined` / `null` 的字段。
2. **鉴权**：
   - `auth !== false` 且无 token → 直接 `redirectToLogin()` 并 `reject({ code: 401 })`；
   - 有 token 时加请求头 `Authorization: Bearer <token>`。
3. **成功判定**：`statusCode === 200 && body.code === 200` → `resolve(body.data)`。
4. **失败处理**：
   - `body.code === 401` → 跳登录并 `reject`；
   - 其他业务错误 → `uni.showToast(body.msg || '操作失败')` 并 `reject`；
   - 网络/超时失败 → toast「网络异常，请稍后重试」并 `reject`。

```ts
interface RequestOptions {
  url: string
  method?: 'GET' | 'POST' | 'PUT' | 'DELETE'
  data?: Record<string, any>
  header?: Record<string, string>
  auth?: boolean
}

function compactData(data?: Record<string, any>) {
  if (!data) return data
  const out: Record<string, any> = {}
  Object.keys(data).forEach(k => {
    const v = data[k]
    if (v !== undefined && v !== null) out[k] = v
  })
  return out
}

export function request<T = any>(opts: RequestOptions): Promise<T> {
  const { url, method = 'GET', data, header = {}, auth = true } = opts
  const token = getToken()
  if (auth !== false && !token) {
    redirectToLogin()
    return Promise.reject({ code: 401 })
  }
  return new Promise<T>((resolve, reject) => {
    uni.request({
      url: `${BASE_URL}${url}`,
      method,
      data: compactData(data),
      header: {
        'Content-Type': 'application/json',
        ...(auth !== false && token ? { Authorization: `Bearer ${token}` } : {}),
        ...header,
      },
      success: (res: any) => {
        const body = res.data || {}
        if (res.statusCode === 200 && body.code === 200) return resolve(body.data)
        if (body.code === 401 || res.statusCode === 401) {
          redirectToLogin()
          return reject({ code: 401 })
        }
        uni.showToast({ title: body.msg || '操作失败', icon: 'none' })
        reject(body)
      },
      fail: () => {
        uni.showToast({ title: '网络异常，请稍后重试', icon: 'none' })
        reject({ code: -1 })
      },
    })
  })
}
```

## 4. 分页与外层导出

- 分页接口用 `requestTable`，取 `body.rows`（同时可带 `body.total`）。
- 导出 `http = { get, post, put, del, table }`，页面只调 `http.get('/x', params)` 这种形式。
- **匿名接口**（登录、发送短信等）显式传 `{ auth: false }`。

## 5. 登录与会话流转

1. 登录页 `pages/login/login`：账号密码表单 → 匿名调用登录接口 → `setToken(access_token)` → `setSessionUser(user)` → toast → `uni.reLaunch` 到首页。
2. 会话结构示例：

   ```ts
   interface SessionUser {
     id: number
     name: string
     account: string
     role: string
     roleType: 'admin' | 'dealer'   // 示例，按项目角色调整
   }
   ```

   放 storage 即可，页面不强制引入 Pinia store。
3. 鉴权守卫：
   - 首屏页 `onShow` 调 `ensureLogin()`；
   - 其余页面依赖请求层的无 token / 401 兜底跳转，不逐页写守卫。
4. 退出登录：`uni.showModal` 确认 → 尽力调用登出接口（失败忽略）→ `clearToken()` → `uni.reLaunch` 登录页。
5. 角色差异：`isAdminSession()` 只控制 TabBar 项、工作台分组、首页样式等展示层；**真实权限与数据域必须在服务端判定**。
