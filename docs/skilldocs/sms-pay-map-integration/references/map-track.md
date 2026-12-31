# 地图轨迹（百度地图 GL + Gauss 轨迹宽表）

覆盖百度地图浏览器端 AK 申请与动态加载、Gauss 轨迹数据源、WGS84↔BD09 坐标链路、大屏视口聚合、轨迹回放与电子围栏。
`<app>`、`<gateway>`、`<schema>`、`<trajectory_table>` 等为占位符。

## 1. 需要什么

- 百度地图开放平台账号与**浏览器端 AK**（JS API GL / BMapGL），由前端通过 `VITE_BAIDU_MAP_AK` 读取；AK 需配置 Referer 白名单。JS API GL、坐标转换（Convertor）、逆地理编码（Geocoder）均用同一 AK 调用（控制台权限项以百度控制台为准，待确认）。
- 前端域名（开发、staging、生产各自配置），用于 AK 的 Referer 白名单（待确认具体控制台入口）。
- Gauss 数据源：轨迹来自 Gauss 宽表 `<schema>.<trajectory_table>`（坐标为 WGS84，例如 `dwd.dwd_<biz>_iot_prm_trajectory`），Nacos 配置 `spring.datasource.dynamic.datasource.gauss`（驱动 `org.postgresql.Driver`，库名 `<gauss_db>`，端口默认 8000）；Gauss 客户端与数据管线需有数据写入/访问权限。
- Nacos `<app>.telemetry.enabled` 开关（`TelemetryProperties`，默认 true）；`TelemetryQueryService.isTelemetryStoreReady()` 依赖它和 Gauss 数据源可用。
- 登录 token 与权限：大屏接口虽然 `/monitor/**` 在 Nacos whites 中，但 Controller 方法带 `@RequiresPermissions`，仍需登录态与对应权限。
- 历史遗留：检查 `index.html` 是否仍有旧地图 SDK（如高德 AMap/Loca）的硬编码 key 与 `securityJsCode`；若 `src` 无对应引用，则属历史残留（见「问题」）。

## 2. 怎么申请（以控制台为准）

1. 注册百度地图开放平台（企业认证按平台要求，待确认），在控制台创建应用，类型选择「浏览器端」，获取 AK。
2. 为该 AK 配置 Referer 白名单（生产域名、测试域名、本地调试域名分别确认；控制台菜单与规则以百度控制台为准）。
3. 确认该 AK 已具备 JS API GL、地理编码/逆地理编码、坐标转换能力（以控制台权限/配额为准，待确认配额）。
4. 按环境分别申请/配置 AK，通过部署环境的 `.env` 注入 `VITE_BAIDU_MAP_AK`；禁止把真实 AK 写进文档或仓库（若三份 `.env*` 提交了同一个真实 AK，需轮换并按环境拆分）。
5. Gauss：申请 Gauss 库/账号与网络访问白名单，确认轨迹宽表存在且持续写入（数据接入管线待确认）；账号密码通过环境变量注入 Nacos，不写明文。
6. 旧地图 SDK 清理：若确认无任何外部页面依赖，清理 `index.html` 中残留脚本与 `_AMapSecurityConfig`，并轮换已暴露的 key；清理前全局搜索所有入口确认（待确认历史用途）。

## 3. 环境搭建

### 3.1 前端环境变量

`<app>-frontend` 三份 env 都需要配置（占位符）：

```bash
# .env.development / .env.staging / .env.production
VITE_BAIDU_MAP_AK=<your-baidu-browser-ak>
```

- 三份 env 若提交了同一个真实 AK，禁止照抄；生产/测试/开发应使用独立 AK 并限制 Referer，发现泄露立即在百度控制台轮换。
- `.env.development` 另有 `VITE_APP_BASE_API='/api'`、`VITE_GLOBAL_MONITOR_KPI_REFRESH_SEC=30`、`VITE_GLOBAL_MONITOR_CHART_REFRESH_SEC=600`（按项目实际保留）。
- 前端无地图 npm 依赖：组件动态注入 `https://api.map.baidu.com/api?type=webgl&v=1.0&ak=<ak>&callback=...` 加载 BMapGL；缺 AK 时组件抛「未配置百度地图浏览器端 AK」。

### 3.2 后端 Nacos（Gauss 与遥测）

```yaml
spring:
  datasource:
    dynamic:
      datasource:
        gauss:
          driver-class-name: org.postgresql.Driver
          url: jdbc:postgresql://${GAUSS_HOST:<gauss-host>}:${GAUSS_PORT:8000}/${GAUSS_DB:<gauss-db>}?<params>
          username: ${GAUSS_USER:<gauss-user>}
          password: ${GAUSS_PASSWORD:<gauss-password>}
<app>:
  telemetry:
    enabled: true
```

- Gauss URL 参数、账号密码以实际环境为准；历史快照若含明文连接信息，禁止照抄/提交。
- `spring.datasource.dynamic` 仅 system/lpb 生效；`pagehelper.helperDialect` 为 `mysql`，给 Gauss 查询加分页/改写 SQL 时要核对方言兼容性。
- `TelemetryQueryService` 不再读 MySQL 历史遥测表（如 `ts_telemetry` / `ts_track_point`），只读 Gauss 轨迹宽表；`isTelemetryStoreReady()` 不满足时轨迹会空白或沿用旧缓存。
- 启动：gateway 8080、system 9201、业务服务 9202；前端 Vite 代理 `/api` 到网关。
- 网关路由：`lpb-monitor` 将 `/monitor/**` 保留前缀转发到业务服务；`/monitor/**` 出现在 Nacos `security.ignore.whites`，但 Controller 仍有权限注解，前端请求必须带登录 token。
- 轨迹数据要求：Gauss 轨迹宽表中坐标为 WGS84；上游写入其他坐标系会导致轨迹整体偏移。

### 3.3 前后端坐标链路

- Gauss WGS84 → 前端必须转 BD09：
  - 逆地理工具（如 `baiduReverseGeocode.ts`）：注释明确「高斯轨迹坐标是 WGS84，先转到百度 BD09，再逆地理得到文字地址」；`Convertor.translate(chunk, COORD_WGS84=1, COORD_BD09=5, cb)`，`CONVERT_BATCH=10` 批量转换；`Geocoder.getLocation` 超时 8s，失败返回 `''`；地址按坐标 5 位小数缓存。
  - 轨迹地图组件（如 `TrackRouteMap.vue`）：`toBd09()` 同样用 Convertor 批量转换 WGS84→BD09；用 `isValidMapLngLat` 过滤非法点。
- 大屏视口：`ScreenDeviceMap.vue` 把视图四角由 BD09 转 WGS84 后调用 `/monitor/screen/map-view`；`MonitorScreenServiceImpl` 接收 WGS84 参数 `west/south/east/north`、`zoom`（默认 5）、`alarmFilter`（`all/alarm/fault`）；全国视口返回省级气泡，放大后按视野过滤，中等缩放按 1°×1° WGS84 网格聚合。
- 后端本地转换：`CoordTransform.java` 提供 `wgs84ToBd09/bd09ToWgs84/wgs84ToGcj02/gcj02ToWgs84`（反向迭代 3 次），正算误差 <1m、反算约 1~2m，不依赖第三方接口。
- 围栏：`OperationFenceServiceImpl` 保存时计算中心并 `setPolygonPointsWgs84(buildWgs84Points(...))`（前端传百度坐标，后端冗余 WGS84 用于告警匹配）；`fenceType` 1/2；Redis 告警序号前缀 `bms:fence:alarm:no:`。`FenceView.vue` 用 BMapGL `LocalSearch` 选点/搜索。

### 3.4 接口与关键逻辑

- 前端 API（如 `src/api/<app>/screenMonitor.js`）：`screenRequest`（silentError）调 `/monitor/screen/customers`、`/devices`、`/map-view`、`/map`、`/battery-location`（带 prefetch 缓存）、`GET /track?deviceId&startTime&endTime`、`POST /track/export`（blob，地址放请求体避开 URL 长度限制）。
- 后端 `MonitorScreenController`（`@RequestMapping("/monitor/screen")`）：
  - `GET /customers`：`@RequiresPermissions("device:list:list")`
  - `GET /devices`、`GET /map`
  - `GET /map-view`：参数 west/south/east/north（WGS84）、zoom（默认 5）、alarmFilter（all/alarm/fault）
  - `GET /battery-location`
  - `GET /track`：deviceId + startTime/endTime（`yyyy-MM-dd HH:mm:ss`）
  - `POST /track/export`：权限 `monitor:screen:list`，文件名 `设备号_yyyyMMdd_yyyyMMdd轨迹列表.xlsx`；位置文字由前端逆地理后放 body `addresses`
- `MonitorScreenServiceImpl`：全国视口返回省级气泡，放大后按视野过滤，中等缩放按 1°×1° WGS84 网格聚合；`selectTrack` 从 Gauss 查询。
- `MonitorScreenGaussMapper`：查询轨迹宽表，按时间均匀抽样并保留起点终点。
- `TelemetryQueryService`：遥测走 Gauss 轨迹宽表，不再读 MySQL 历史遥测表；deviceId ↔ telemetryId 解析也在此。
- 前端组件：
  - `ScreenDeviceMap.vue`：`ensureMap()` 读 `VITE_BAIDU_MAP_AK`，空则抛「未配置百度地图浏览器端 AK」；`new bmap.Map(host)`；默认中心 `{lng:105,lat:36,zoom:5}`（模块级 `rememberedCamera` 记忆视野）；支持 tilt/rotate、滚轮缩放；`tilesloaded` 时隐藏百度水印；`moveend/zoomend` 280ms 防抖后 `reload()`；设备点颜色：报废黑、故障/未闭环故障红 `#c00000`、离线灰 `#8c8c8c`、在线绿 `#00e600`。
  - `TrackRouteMap.vue`：props `stops/playing/speed/activeIndex`；缺 AK 抛错；默认中心 `<defaultCenter>`（示例 `{lng:114.415,lat:23.112,zoom:12}`）；`setDisplayOptions({building:false})` 防止 3D 楼块遮挡轨迹；回放速度 1x≈90s、10x≈9s（`resolvePlaybackRate`）；支持悬浮/固定 tooltip、距离累计、骑手标记旋转。
  - 引用关系：大屏页（如 `views/monitoring/MonitorScreen.vue`）引入 `ScreenDeviceMap`、`ScreenTrackPlayback`（`mapProvider` 默认 `'baidu'`，视图 `map|detail|track`）；`ScreenTrackPlayback.vue` 使用 `TrackRouteMap`；工况回放页（如 `views/fault/WorkingConditionReplayView.vue` → `ConditionTrackPlayback.vue`）使用 `TrackRouteMap`；设备列表定位按钮用 `prefetchScreenBatteryLocation(deviceId)`。

## 4. 已知问题

- **实际使用百度地图 GL，不是高德**：若 `src` 全局搜索 `AMap|高德|amap` 无结果，但 `index.html` 仍硬编码加载 `webapi.amap.com/maps?...&key=...`、AMap UI、Loca 且设置 `_AMapSecurityConfig.securityJsCode`，属于历史遗留 + 明文密钥泄露风险；确认无外部入口依赖后清理并轮换凭据（待确认历史用途）。
- **百度 AK 泄露风险**：若 `.env.development/.env.staging/.env.production` 提交了同一个真实 `VITE_BAIDU_MAP_AK`，需在百度控制台轮换并配置 Referer 白名单；文档中不得写入真实值。
- 缺 AK 报错：`ScreenDeviceMap.vue` / `TrackRouteMap.vue` 的 `ensureMap` 直接抛「未配置百度地图浏览器端 AK」；`FenceView.vue` 的 `loadBMapGL` 也读同一变量，需确保构建环境注入。
- **坐标必须转换**：Gauss 存 WGS84，BMapGL 用 BD09；直接传 WGS84 会造成偏移。批量转换每批 10（Convertor 限制），大数据量需分批异步；逆地理 `Geocoder` 超时 8s，失败回空字符串并按 5 位小数缓存；导出时位置文字由前端回传 body（`POST /track/export` 的 `addresses`），不是后端地理编码。
- **Gauss 是唯一轨迹数据源**：`TelemetryQueryService` 不再读 MySQL 历史遥测表；Gauss 不可用、`<app>.telemetry.enabled=false` 或宽表无数据时，轨迹为大屏空白/保留旧缓存，先查 `isTelemetryStoreReady()`、Gauss 数据源与轨迹宽表是否有数据。
- `pagehelper.helperDialect: mysql` 与 Gauss PostgreSQL 方言不一致：对 Gauss 查询使用分页/PageHelper 插件可能不兼容（待确认/避免）；改 `MonitorScreenGaussMapper` 时保持手写抽样与起点终点保留逻辑。
- 大屏接口权限：`/monitor/**` 在 whites 中匿名放行，但 `/monitor/screen/customers` 需要 `device:list:list`、`POST /track/export` 需要 `monitor:screen:list`；未登录/无权限仍会 401/403，`screenRequest` 必须带 token。
- `ScreenDeviceMap` 在 `tilesloaded` 时隐藏百度水印，存在合规与 SDK 升级失效风险；上线前评估移除（待确认）。
- `TrackRouteMap` 必须保留 `setDisplayOptions({building:false})`，否则 3D 楼块会盖住轨迹线；默认中心换业务区域注意调整。
- 大屏默认中心 `{lng:105,lat:36,zoom:5}`、视野由模块级 `rememberedCamera` 记忆，组件重载后会保留上次视野，排查「打不开默认位置」时注意。
- 围栏保存时前端传百度坐标、后端转存 WGS84 冗余，修改围栏/告警匹配时两端坐标口径要一致；勿只改一边。
- 定位按钮使用 `prefetchScreenBatteryLocation` 预取缓存，可能返回缓存旧位置。
- 大量轨迹点下逆地理会受百度配额/超时影响，导出地址可能为空；先检查控制台配额与前端批量转换/缓存行为。
- 历史快照可能含 Gauss 明文密码，禁止复制。

## 5. 代码索引

### 5.1 前端（`<app>-frontend`）

| 内容 | 位置 |
|---|---|
| 旧地图 SDK 残留脚本（待清理） | `index.html`（如 AMap v1.4.15、AMap UI、Loca 1.3.2、`_AMapSecurityConfig`） |
| 地图环境变量 | `.env.development`、`.env.staging`、`.env.production`（`VITE_BAIDU_MAP_AK`） |
| 地图加载/坐标转换/逆地理 | `src/utils/<app>/baiduReverseGeocode.ts`（动态加载 BMapGL、`Convertor.translate` 每批 10、`Geocoder` 8s 超时、5 位小数缓存） |
| 大屏设备地图 | `src/components/<app>/monitoring/ScreenDeviceMap.vue` |
| 轨迹回放地图 | `src/components/<app>/monitoring/TrackRouteMap.vue` |
| 大屏轨迹播放 | `src/components/<app>/monitoring/ScreenTrackPlayback.vue` |
| 大屏页面 | `src/views/monitoring/MonitorScreen.vue` |
| 工况回放 | `src/views/fault/WorkingConditionReplayView.vue`、`src/views/fault/ConditionTrackPlayback.vue` |
| 电子围栏 | `src/views/operation/FenceView.vue` |
| 定位入口 | `src/views/device/DeviceListView.vue`（`prefetchScreenBatteryLocation`） |
| 大屏/轨迹 API | `src/api/<app>/screenMonitor.js` |

### 5.2 后端（`<app>-backend`）

| 内容 | 位置 |
|---|---|
| 大屏接口 | `.../modules-<biz>/src/main/java/com/<org>/<biz>/monitor/controller/MonitorScreenController.java`（`/monitor/screen/*`） |
| 大屏服务 | `.../<biz>/monitor/service/impl/MonitorScreenServiceImpl.java`（`map-view` 聚合、`selectTrack`） |
| Gauss 轨迹查询 | `.../<biz>/monitor/mapper/MonitorScreenGaussMapper.java`（查 `<schema>.<trajectory_table>`） |
| 遥测开关/查询 | `.../<biz>/monitor/service/impl/TelemetryQueryService.java`（`isTelemetryStoreReady()`、deviceId↔telemetryId） |
| 本地坐标转换 | `.../<biz>/util/geo/CoordTransform.java` |
| 围栏服务 | `.../<biz>/operation/service/impl/OperationFenceServiceImpl.java`（中心计算、WGS84 冗余、Redis 告警序号） |
| 网关路由/白名单 | Nacos 路由 `lpb-monitor`（`/monitor/**`）；`security.ignore.whites`（`/monitor/**`）；`AuthFilter` |
