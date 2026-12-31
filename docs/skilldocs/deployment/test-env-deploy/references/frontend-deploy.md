# 前端发版（测试环境 nginx 静态）

把 Vue3 + Vite 前端构建产物发布到测试服务器 nginx：npm build → PowerShell 自建 tar.gz → 分块上传 + md5 → 远端解包、备份、原地覆盖、reload → 验证 → 回滚。
占位符见 SKILL.md「环境占位符」表；真实凭据不写入文档。

## 0. 环境事实（先确认）

- 工程 `<repo-root>-frontend`（Vue3 + Vite 5），构建 `npm run build:prod`（= `vite build`），产物 `dist/`（约 700 个文件，含 5 个 monaco worker）。
- 本机 npm：`<npm-cmd>`。
- nginx 是 Docker 容器，**bind mount**：宿主机 `<nginx-dir>/html` → 容器 `/usr/share/nginx/html`；`<nginx-dir>` 示例 `/home/app/nginx`。
- 服务器上**没有** `deploy-web.sh`，发布全部内联执行；短命令可内联，多行脚本用 base64。
- **入口文件名是 `static/js/index-<hash>.js`**（`build.rollupOptions.output.entryFileNames = static/js/[name]-[hash].js`），`assetsDir=assets` 下只有 monaco 的 5 个 worker。验证入口 hash 时 grep `static/js/index-`，**不是** `assets/index-`。
- 同机后端 gateway 8080 / auth 9200 / system 9201 / 业务 9202；Nacos 控制台按环境（可能未开鉴权，注意别把地址密钥写入文档）。
- 服务器上可能有需保留的静态文件（如 `device.xlsx`、`doc/`），覆盖时不能删。

## 硬规则

1. **原地覆盖，不对 `html` 目录做 `mv`/`rm -rf` 整目录操作**。bind mount 挂的是目录 inode：改名或删除重建后容器仍看旧目录，必须 `docker restart nginx` 才生效；原地覆盖只需 `nginx -s reload`。
2. **覆盖前先 `rm -rf html/assets`**，否则上次的 hash 文件残留；`device.xlsx`、`doc/` 必须保留。
3. **上传只用 `put.ps1`**（分块 + 断流重试 + BOM 已关闭）。**禁止** `scp`/`sftp`，也**禁止** `Start-Process ssh -RedirectStandardInput`。
4. 上传后先比对 md5，再 `tar -tzf` 校验包完整，最后才解包。
5. 发布前先备份 `html.bak.<时间戳>.tar.gz`，只保留最近 3 份。
6. **禁止用 Windows `tar.exe` 打包 `dist`**：本机有 DLP 透明加密，`C:\Windows\system32\tar.exe` 属非受信进程，读加密文件会拿到 `%TSD-Header-###%` 密文，tarball 损坏、远端解包得到乱码资源。**必须用 PowerShell（受信进程）自建 tar.gz**（`assets/maketar.ps1`），打完后自检 `CIPHER=0`。
7. **构建必须用 terser，不能用 esbuild 压缩**：DLP 会加密 native esbuild 经 stdio 管道传输的 ≥1MB 源码，chunk 级 esbuild transform 报 `Unexpected "%"`；换 esbuild-wasm 又会在大的 chunk（如 13.9MB `ts.worker`）minify 时 Go wasm 堆 OOM。因此 `vite.config.js` 固定：
   - `minify: 'terser'`：terser 在 node 进程内执行，不走外部 esbuild 管道；
   - `target: 'esnext'`：`resolveEsbuildTranspileOptions` 在 minify≠esbuild 且 target=esnext 时直接返回 null，跳过 chunk 级 esbuild transform；
   - `terserOptions.maxWorkers: 0`：terser 在主线程跑，避免 `Worker terminated due to reaching memory limit`。
   - 构建前设 `NODE_OPTIONS=--max-old-space-size=8192`（默认 4GB 会在 terser minify 时报 `Zone Allocation failed`）；不要再用 esbuild-wasm 代理方案（已实测 OOM）。
8. **旧构建留在 `html/` 根目录的 `index.html.gz` / `loader.css.gz` 必须删掉**：nginx 开了 `gzip_static`，会优先返回旧 `.gz`，出现「文件都换了，浏览器仍是旧 hash」。解包后先 `rm -f html/index.html`，并对 `html/*.gz` 做「新 dist 里没有同名文件就删」的清理，再 `cp -a`。
9. **ssh 的多行脚本必须 base64 传，且输出为空要重试**：直接拼 `ssh host "多行/带;的命令"` 会静默不执行（stdout/stderr 全空、exit 0）。用 `base64` 传给远端 `echo <b64> | base64 -d | bash`；**只有输出出现 `RELEASED` / `ENTRY_MATCH` 才算成功**，否则等 8s 重试（最多 4 次）。短时间大量 ssh 会被丢弃（`ssh_exchange_identification`、`The pipe has been ended.`），停 1~2 分钟恢复。

## 一键流程

### 1. 打包

```powershell
$env:NODE_OPTIONS = '--max-old-space-size=8192'
cd <repo-root>-frontend
& '<npm-cmd>' run build:prod
```

产物在 `dist/`。构建失败先看 vite 报错，**不要上传旧 `dist`**。压缩配置见硬规则 7。

### 2. 打 tar 包（PowerShell 自建，禁止 tar.exe）

用 `assets/maketar.ps1`（先把里面的 `$dist` / `$out` 改为实际路径；PowerShell 5.1 无 `System.Formats.Tar`，故手工构造 ustar 512 字节头 + GZipStream）：

```powershell
powershell -ep bypass -f <deploy-tmp>\maketar.ps1
# 输出：FILECOUNT=<n> OUT_SIZE=<bytes> MD5=<md5>
```

自检必须做：完整解包一遍并逐条检查内容头 7 字节是否 `%TSD-He`，要求 **`CIPHER=0`**（思路：GZipStream 解压到内存，按 512 字节头解析 name/size，跳 padding 逐条判断）。

### 3. 上传

```powershell
powershell -ep bypass -f <deploy-tmp>\put.ps1 <repo-root>-frontend\dist.tar.gz /tmp/dist.tar.gz
powershell -ep bypass -f <deploy-tmp>\sshx.ps1 "md5sum /tmp/dist.tar.gz"
```

校验本地 `(Get-FileHash dist.tar.gz -Algorithm MD5).Hash.ToLower()` 与远端一致再继续；`sshx.ps1` 的噪声取 `^[0-9a-f]{32}` 那行。

### 4. 解包 + 备份 + 原地覆盖 + reload（base64 传）

```bash
cd <nginx-dir>
tar -tzf /tmp/dist.tar.gz >/dev/null
TS=$(date +%Y%m%d_%H%M%S)
rm -rf html_new && mkdir -p html_new
tar -xzf /tmp/dist.tar.gz -C html_new
[ -f html_new/index.html ] || { echo "NO index.html"; exit 1; }
EXPECT=$(grep -o 'static/js/index-[A-Za-z0-9_-]*\.js' html_new/index.html | head -1)
echo "EXPECT=$EXPECT"
tar -czf html.bak.$TS.tar.gz -C <nginx-dir> html
rm -rf html/assets
rm -f html/index.html
for f in html/*.gz; do [ -e "$f" ] || continue; b=$(basename "$f"); [ -f "html_new/$b" ] || rm -f "$f"; done
cp -a html_new/. html/
[ -f html/index.html ] || { echo "COPY_FAIL"; exit 1; }
rm -rf html_new /tmp/dist.tar.gz
ls -1t html.bak.*.tar.gz 2>/dev/null | tail -n +4 | xargs -r rm -f
docker exec nginx nginx -s reload
GOT=$(curl -s http://127.0.0.1/index.html | grep -o 'static/js/index-[A-Za-z0-9_-]*\.js' | head -1)
if [ "$EXPECT" = "$GOT" ]; then echo ENTRY_MATCH; else echo "ENTRY_MISMATCH EXPECT=$EXPECT GOT=$GOT"; fi
echo "RELEASED $TS"
```

入口 hash 比对在**远端**做（`EXPECT` 取自解包后的 `html_new/index.html`，`GOT` 取自 curl 实际返回），不依赖本地读 `dist/index.html`（本地 `.html`/`.js` 可能被 DLP 加密，读法结果不稳定）。整段用 base64 传，以 `RELEASED` + `ENTRY_MATCH` 为成功判据。

### 5. 验证

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1/
curl -s http://127.0.0.1/index.html | grep -o "static/js/index-[A-Za-z0-9_-]*\.js" | head -3
docker exec nginx nginx -t
ls -l <nginx-dir>/html | head -20
```

确认 `index.html` 中的 `static/js/index-*.js` 与本地 `dist/index.html` 一致（远端比对即可），并确认 `device.xlsx`、`doc/` 等保留文件还在。

### 6. 回滚

```bash
cd <nginx-dir>
ls -1t html.bak.*.tar.gz | head -3
rm -rf html/assets html/index.html
tar -xzf html.bak.<时间戳>.tar.gz -C ./
docker exec nginx nginx -s reload
```

回滚同样只能在 `html` 内部删改（`html/assets`、`html/index.html`），**不要 `rm -rf html` 再解包**（bind mount inode 原因）。

> 用本机 RunCommand 跑时，单行命令别超过约 130 字符（会被包成 `command.ps1`，触发 `running scripts is disabled`）；多行脚本作为多行字符串传给 `sshx.ps1`。

## 常见问题

| 现象 | 原因 | 处理 |
|---|---|---|
| 发布后白屏 / 仍是旧 JS | `html/assets` 有旧 hash 残留、旧 `index.html.gz` 被 `gzip_static` 优先返回，或 reload 未生效 | 确认覆盖前已 `rm -rf html/assets` + 删根级旧 `.gz`；强刷浏览器；`docker exec nginx nginx -s reload` |
| 部署段跑完没有任何输出、页面没变 | ssh 连接建立但远端命令没执行（多行/含 `;` 直接拼参数） | 改 base64 传，以 `RELEASED` + `ENTRY_MATCH` 判成功，否则重试 |
| `mv html html_new` 后仍是旧页面 | nginx 容器 bind mount 挂的是旧 inode | 不要整目录改名；原地覆盖，或 `docker restart nginx` |
| `device.xlsx` / `doc/` 消失 | `html` 被整目录删除后重建 | 从 `html.bak.<TS>.tar.gz` 取回；发版只 `rm -rf html/assets` + `cp -a` |
| `403` / 首页 404 | `index.html` 缺失或权限不对 | 解包后先判 `[ -f html_new/index.html ]`；`ls -l html` 看权限 |
| 解包报 `not in gzip format` | 上传被截断 | 重跑 `put.ps1` 并比对 md5，`tar -tzf` 先验包 |
| 接口 404/跨域 | 只发了前端，网关或后端未更新 | 走 `backend-full-deploy.md` |
| 前端静态资源请求落到后端 | nginx `location` 配置被覆盖 | `docker exec nginx nginx -T` 核对 server 段 |
| 远端解包后 JS/CSS 乱码、白屏且控制台报语法错误 | 本机用 `tar.exe` 打包，DLP 把部分文件读成 `%TSD-Header` 密文 | 用 `maketar.ps1` 重打，确认 `CIPHER=0` |
| ssh 报 `ssh_exchange_identification: Connection closed by remote host` | 短时间开太多 ssh 被限流 | 停手等 1~2 分钟；确认 22/80 通；恢复后降频重试 |
| 写 stdin 报 `The pipe has been ended.` | 该次 ssh 被服务端提前断开 | 重试；重试前先 `truncate -s <上一个块边界>` 再 `cat >>` |
