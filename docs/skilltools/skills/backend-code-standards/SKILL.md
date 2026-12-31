---
name: backend-code-standards
description: 约束 Java/Spring Boot 后端的分层、命名、异常、日志、事务、SQL 与测试规范。当用户新增或修改后端接口、Service、Mapper 或要求代码规范审查时使用。不用于纯前端代码与云资源运维。
---

# 后端代码规范（Java · Spring Boot）

## 分层与依赖
- Controller 只做参数校验、鉴权注解、调用 Service、组装返回；不写业务分支与 SQL。
- Service 负责业务与事务边界；跨表/跨服务写操作必须显式 `@Transactional(rollbackFor = Exception.class)`。
- Mapper/Repository 只做数据访问；禁止在循环里逐条查询（N+1），批量用 `IN` 或批量接口。
- DTO / VO / Entity 分离，不直接把 Entity 暴露给接口层。

## 命名与结构
- 类名大驼峰，方法/变量小驼峰，常量全大写下划线；接口路径用 kebab-case 复数名词。
- 方法单一职责，超过 80 行或嵌套超过 3 层必须拆分。
- 配置项放 `application-*.yml` 或配置中心，禁止硬编码地址、密钥、开关。

## 返回与异常
- 统一返回体（如 `ApiResult<T>`），错误使用业务异常 + 错误码，不返回裸 Map 或字符串。
- 全局异常处理器兜底，日志带 traceId；禁止吞异常（空 catch）。
- 对外错误信息不暴露堆栈、SQL、内部 IP。

## 日志与安全
- 日志用占位符 `{}`，禁止字符串拼接；手机号、身份证、token 必须脱敏。
- 用户输入用 Bean Validation 校验；SQL 全部参数化，禁止拼接。
- 鉴权与越权校验在服务端完成，不信任前端传入的角色/租户 ID。

## 数据库与性能
- 表必须有主键，查询走索引；新增查询用 EXPLAIN 确认，禁止大表 `SELECT *`。
- 分页查询必须带排序与上限，避免深分页。
- 数据变更走迁移脚本（可回滚），不在生产手工改表。

## 测试与提交
- 新增或修改 Service 逻辑必须有单元测试；修复缺陷必须补一条能复现问题的用例。
- 提交前执行格式化与静态检查；单次提交只做一件事。
