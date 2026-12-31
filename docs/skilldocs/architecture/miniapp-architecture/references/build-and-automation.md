# 构建、联调与自动化回归

## 1. 命令

| 用途 | 命令 | 产物 / 说明 |
|---|---|---|
| 开发编译（监听） | `npm run dev:mp-weixin` | `dist/dev/mp-weixin` |
| 发布构建 | `npm run build:mp-weixin` | `dist/build/mp-weixin` |
| 类型检查 | `npm run type-check` | 提交/联调前必跑 |

- 微信开发者工具打开 `dist/dev/mp-weixin`（开发）或 `dist/build/mp-weixin`（发布验证）。
- 本地设置勾选「不校验合法域名、web-view、TLS 以及 HTTPS 证书」。
- 本地联调 `.env.development`：`VITE_API_BASE=http://127.0.0.1:8080`，`VITE_USE_MOCK=false`。

## 2. 后端本地启动

- 端口约定：gateway 8080 / auth 9200 / system 9201 / business 9202。
- 启动参数按环境带 Nacos namespace（如 `--spring.cloud.nacos.discovery.namespace=dev`）。
- 打包前先停对应进程（避免 jar 被占用），再执行：

  ```bash
  mvn -pl modules/<模块> -am -DskipTests package -q
  ```

- 如使用独立启动脚本：`start.sh <module>` / `stop.sh <module>` / `restart.sh <module>`，`PROFILE` 只允许 `dev` / `test`。

## 3. 自动化回归（miniprogram-automator）

1. 启动自动化端口：

   ```bash
   cli.bat auto --project <dist/dev/mp-weixin> --auto-port 9421
   ```

2. 连接：

   ```js
   const automator = require('miniprogram-automator')
   const mp = await automator.connect({ wsEndpoint: 'ws://127.0.0.1:9421' })
   ```

3. 读页面数据：`mp.evaluate` **返回字符串**，外部再 `JSON.parse`——直接返回嵌套对象会丢失成 `{}`：

   ```js
   const raw = await mp.evaluate(() => {
     const p = getCurrentPages().slice(-1)[0]
     return JSON.stringify(p.data)
   })
   const data = JSON.parse(raw)
   ```

4. 导航：在 `evaluate` 内把 `wx.reLaunch / wx.navigateTo` Promise 化并留 2–4 秒等待：

   ```js
   await mp.evaluate((url) => new Promise((resolve) => {
     wx.reLaunch({ url, success: resolve, fail: resolve })
   }), '/pages/battery/list')
   await new Promise(r => setTimeout(r, 3000))
   ```

5. 注入登录态：用 `wx.request` 直调登录接口取 token，再写入 storage，比驱动登录页更稳：

   ```js
   await mp.evaluate(() => new Promise((resolve) => {
     wx.request({
       url: serviceUrl + '/auth/app/staff/login',
       method: 'POST',
       data: { account: serviceAccount, password: servicePwd },
       success: (res) => {
         const body = res.data || {}
         wx.setStorageSync('token', body.data.access_token)
         wx.setStorageSync('sessionUser', JSON.stringify(body.data.user))
         resolve(res.statusCode)
       },
     })
   }))
   ```

6. 会话重置：自动化大面积超时（导航报错、evaluate 无返回）时，重跑 `cli.bat auto` 重置会话，不要反复 `connect`。
7. 截图：`mp.screenshot({ path })`，校验文件存在且大小 > 0。

## 4. 每页回归覆盖面

每个页面至少覆盖：登录 → 首页 → 列表 → 详情 → 扫码 → 写操作 → 退出。
断言点：路由一致、页面 data 非空（如长度 ≥ 10）、关键字段文案匹配、截图非空。

## 5. 环境与脚本备注

- **PowerShell 长命令/中文乱码**：写成独立 ASCII `.ps1` 文件，用 `powershell -ep bypass -f <file.ps1>` 执行。
- **后台进程随会话结束被杀**：用 WMI `Win32_Process.Create` 拉起，脱离 shell 作业树。
- **dev 编译产物不更新**：杀掉旧 `vite-plugin-uni` 进程后重启编译；产物变化后仍需在微信开发者工具点「编译」。
- **源文件被透明加密读成密文**：改读 `dist` 明文产物核对逻辑，或用脚本读写并回读验证。
- 自动化脚本文件放 `regwork/` 等固定目录，避免混入 `src/`。
