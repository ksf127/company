# 回归测试模板

固定流程 + 固定产物 + 固定报告结构，保证每次回归可复现、可核对、可交付。

## 1. 固定 7 步流程

| 步骤 | 内容 | 产出 |
|---|---|---|
| 1. 环境准备 | 起中间件与后端服务、小程序/前端编译、确认 profile 与 namespace | 可访问的 gateway 与页面 |
| 2. 账号与造数 | 准备各端测试账号；按需构造业务数据（设备、工单、订单等） | 账号清单 |
| 3. 接口断言 | 按模块调真实接口，记录请求、响应与关键字段 | `check` 节点 |
| 4. 落库核验 | 直连数据库查表核对状态、关联表、时间字段 | `check` / `query` 节点 |
| 5. 验证 SQL | 按模块列出可复核的只读 SQL 与本次结果 | `query` 节点 |
| 6. UI 回归 | 逐页走查/自动化，截图 + 页面数据断言（路由一致、数据长度阈值） | `case` 节点 |
| 7. 报告产出 | 汇总生成 `regwork/regress_result.json` + HTML 报告 | 报告文件 |

要求：
- 步骤 3~6 的每个失败项都必须进入 `失败根因` 节点（现象 → 根因 → 修复位置 → 复测结果），不允许只写「已修复」。
- 未覆盖的项写进清单/待办，不要口头带过。

## 2. 节点固定结构

| 节点 | 关键字段 | 说明 |
|---|---|---|
| `flowStep` | `no`、`title`、`scope`、`action`、`expect`、`checkRefs`、`caseRefs` | 业务流程步骤，串联 check 与 case |
| `check` | `id`、`module`、`title`、`expect`、`actual`、`result`、`remark` | 接口/落库断言；`actual` 贴真实响应或落库值摘要 |
| `query` | `id`、`module`、`table`、`purpose`、`sql`、`rows`、`rowCount` | 验证 SQL 与结果行 |
| `case` | `id`、`project`、`module`、`title`、`route`、`result`、`dataLen`、`screen`、`steps`、`expect`、`actual` | UI 逐页用例 |
| `失败根因` | `checkId` / `caseId`、`symptom`、`rootCause`、`fix`、`retest` | 失败项追溯记录 |

编号规则：`check` 用 `模块前缀-序号`（如 `C-01`、`M-01`、`B-01`），`case` 用 `项目前缀-序号`（如 `A-00a`），跨产物保持唯一。

## 3. 产物约定

| 产物 | 路径 | 说明 |
|---|---|---|
| 回归结果 JSON | `regwork/regress_result.json` | flowStep / check / query / case / 失败根因 汇总 |
| 数据核验 JSON | `regwork/data_check.json` | 落库核验结果（表、字段、期望值、实际值） |
| HTML 报告 | 按 `assets/report-template.md` 第 10 节结构 | 由 JSON 渲染生成 |

- 产物与台账同源更新：改了断言先改 JSON，再重生成报告。
- 报告中的 `changes` 字段必须**原样枚举 DDL 注释里的枚举值**（例如 `full_lifecycle_status = 0x04 已售出`），同一字段不要混写十进制与十六进制。

## 4. 交付前自检清单

- [ ] 每个 `flowStep` 都有 `checkRefs` 或 `caseRefs`，没有悬空编号
- [ ] 所有 `check` / `case` 的 `result` 只有 PASS / FAIL，FAIL 项均有失败根因节点
- [ ] 枚举值按 DDL 注释原样书写，未混写进制
- [ ] 每条验证 SQL 可独立执行，`rowCount` 与结果行数一致
- [ ] UI 每页有截图且文件非空；路由与预期一致；`dataLen` 达到阈值（如 ≥10）
- [ ] 报告数字（通过数 / 总数）与 JSON 统计一致
- [ ] 报告头写明环境、账号、时间、约束声明（未发版/未部署等）

## 5. 常见坑

| 坑 | 处理 |
|---|---|
| 枚举值对不上 | 以数据库 DDL 注释为准，回填 `changes` 字段时原样拷贝，不自行翻译 |
| 双数据源下事务失效 | 不要在 `@Transactional` 里切库；把查询移出事务或拆方法 |
| 接口返回成功但落库没变 | 查是否走了异步/定时任务；等任务执行后再核库，或检查 MQ 消费 |
| 自动化页面数据读不到 | 先 `reLaunch` 再轮询 `getCurrentPages()`，数据读完再断言 |
| 自动化会话假死 | 重置会话（重新 `auto`）后只重试失败页 |
| 报告与台账不一致 | 以 JSON 为唯一数据源，重新生成报告，不手改 HTML |
