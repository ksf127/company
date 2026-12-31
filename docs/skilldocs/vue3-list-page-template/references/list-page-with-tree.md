# 业务列表页（左侧树 / 客户面板 + 右侧表格）

结构性说明对应 SKILL.md 的页面骨架（骨架文件 `assets/list-page-with-tree.vue`）；本文件补充必须遵守的约定与完整 SCSS。

## 1. 必须遵守的约定

- 字体/主色用页面根变量：`--portal-text:#333`、`--portal-text-secondary:#666`、`--portal-text-muted:#a8a8a8`、`--portal-divider:#ebeef5`、`--portal-th-bg:#f5f7fa`、`--el-color-primary:#4a7dff`。
- 筛选文案统一「查询 / 重置 / 展开|收起」，不要用「搜索」。
- 筛选区必须可收起：
  - 默认只展示 3 个常用条件，其余放进 `<template v-if="filterExpanded">`；
  - `.filter-bar:not(.expanded)` 单行、条件项 `flex:1 1 0` 均分；
  - `.filter-bar.expanded` 四列网格；
  - `.filter-actions` 始终在首行右侧（`margin-left:auto`），不单独占一行。
- 表格必须 `border stripe size="small" height="100%"`，外层 `.table-wrap` `flex:1; min-height:0` 撑满剩余高度，分页固定在底部（页面不出现双滚动条）。
- 行内操作统一 `.op-btns` + `ElButton text`，危险操作用 `type="danger"`，操作列 `fixed="right"`；列宽不足时加宽而不是换行。
- 弹窗外观不要写在本页 scoped 样式里（会被 teleport 到 body），统一走全局 `src/assets/styles/index.scss` 的 `.el-dialog`；页面内只写插槽内容样式。
- 页面白底：`.page` 不额外加灰底，灰底由 `AppMain` 提供；需要满高时用 `height:100%`。
- 左侧面板收起：`main-row` 加 `customer-hidden` 后 `grid-template-columns: minmax(0,1fr)`，把手 `left` 回到 0；左侧用 `v-show` 保留状态。

## 2. 页面样式（SCSS，复制到 `<style scoped>`，按需删减）

```scss
.page {
  --portal-text: #333333;
  --portal-text-secondary: #666666;
  --portal-text-muted: #a8a8a8;
  --portal-border: #dcdfe6;
  --portal-divider: #ebeef5;
  --portal-th-bg: #f5f7fa;
  --portal-th-text: #666666;
  --portal-table-border: #e4e7ed;
  --portal-table-hover: #fafafa;
  --el-color-primary: #4a7dff;
  --el-color-primary-light-3: #80a4ff;
  --el-color-primary-light-5: #a5beff;
  --el-color-primary-light-7: #c9d8ff;
  --el-color-primary-light-8: #dbe5ff;
  --el-color-primary-light-9: #edf2ff;
  display: flex;
  flex-direction: column;
  gap: 12px;
  height: 100%;
  font-size: 14px;
  color: var(--portal-text);
}

.main-row {
  position: relative;
  flex: 1;
  min-height: 0;
  display: grid;
  grid-template-columns: 240px 1fr;
  gap: 12px;
  align-items: stretch;
}

.main-row.customer-hidden {
  grid-template-columns: minmax(0, 1fr);
  gap: 0;
}

.aside-toggle {
  position: absolute;
  z-index: 8;
  top: 50%;
  left: 240px;
  transform: translateY(-50%);
  width: 18px;
  height: 52px;
  padding: 0;
  display: flex;
  align-items: center;
  justify-content: center;
  border: 1px solid #e8e8e8;
  border-radius: 0 10px 10px 0;
  background: #fff;
  color: #8c8c8c;
  box-shadow: 2px 0 8px rgba(0, 0, 0, 0.08);
  cursor: pointer;
}

.aside-toggle:hover {
  color: #1677ff;
  border-color: #91caff;
}

.main-row.customer-hidden .aside-toggle {
  left: 0;
}

.left-panel {
  background: #fff;
  border-radius: 4px;
  padding: 12px;
  display: flex;
  flex-direction: column;
  min-height: 0;
}

.left-header {
  display: flex;
  align-items: center;
  height: 32px;
  margin-bottom: 4px;
}

.left-title {
  font-size: 14px;
  font-weight: 600;
}

.customer-search {
  margin-bottom: 8px;
}

.child-check {
  margin-bottom: 4px;
}

.customer-list {
  flex: 1;
  min-height: 0;
  overflow-y: auto;
}

.customer-item {
  display: flex;
  align-items: center;
  height: 40px;
  padding: 0 10px;
  border-radius: 4px;
  cursor: pointer;
}

.customer-item:hover {
  background: #f5f7fa;
}

.customer-item.active {
  background: #edf2ff;
  color: var(--el-color-primary);
  font-weight: 500;
}

.right-panel {
  display: flex;
  flex-direction: column;
  gap: 12px;
  min-width: 0;
  min-height: 0;
}

.panel {
  background: #fff;
  border-radius: 4px;
  padding: 12px 16px;
  flex: 1;
  min-height: 0;
  display: flex;
  flex-direction: column;
  overflow: hidden;
}

.panel :deep(.el-input__wrapper),
.panel :deep(.el-select__wrapper),
.left-panel :deep(.el-input__wrapper) {
  border-radius: 4px;
}

.panel :deep(.el-button) {
  height: 32px;
  padding: 0 15px;
  border-radius: 4px;
  font-size: 14px;
}

.panel :deep(.el-button.is-text) {
  padding: 0 4px;
}

.filter-bar {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 12px 20px;
  padding-bottom: 4px;
  border-bottom: 1px solid var(--portal-divider);
  flex: 0 0 auto;
}

.filter-bar:not(.expanded) {
  flex-wrap: nowrap;
}

.filter-bar:not(.expanded) .filter-item {
  flex: 1 1 0;
  min-width: 0;
}

.filter-bar:not(.expanded) .filter-item :deep(.el-select),
.filter-bar:not(.expanded) .filter-item :deep(.el-input) {
  width: 100%;
  min-width: 140px;
}

.filter-bar:not(.expanded) .filter-actions {
  flex: 0 0 auto;
}

.filter-bar.expanded {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  align-items: center;
}

.filter-bar.expanded .filter-item {
  min-width: 0;
}

.filter-bar.expanded .f-label {
  flex: 0 0 84px;
  width: 84px;
  text-align: right;
}

.filter-bar.expanded .filter-item :deep(.el-select),
.filter-bar.expanded .filter-item :deep(.el-input),
.filter-bar.expanded .filter-item :deep(.el-date-editor) {
  width: 100%;
  min-width: 0;
}

.filter-bar.expanded .filter-actions {
  grid-column: auto / -1;
  justify-self: end;
  margin-left: 0;
}

.filter-item {
  display: flex;
  align-items: center;
}

.f-label {
  font-size: 14px;
  color: var(--portal-text-secondary);
  white-space: nowrap;
}

.f-label::after {
  content: '：';
}

.w140 { width: 200px; }
.w110 { width: 160px; }
.date { width: 250px; }

.filter-actions {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-left: auto;
}

.action-bar {
  display: flex;
  gap: 8px;
  margin: 4px 0 6px;
}

.table-wrap {
  flex: 1;
  min-height: 0;
}

.panel :deep(.el-table) {
  font-size: 12px;
  color: #333333;
  --el-table-border-color: var(--portal-table-border);
  --el-table-header-bg-color: var(--portal-th-bg);
  --el-table-row-hover-bg-color: var(--portal-table-hover);
}

.panel :deep(.el-table th.el-table__cell) {
  height: 36px !important;
  padding: 0;
  background: var(--portal-th-bg) !important;
  color: var(--portal-th-text);
  font-size: 12px;
  font-weight: 700;
}

.panel :deep(.el-table td.el-table__cell) {
  height: 36px !important;
  padding: 0;
  color: #333333;
}

.panel :deep(.el-table .cell) {
  padding: 0 10px;
  line-height: 23px;
}

.panel :deep(.el-table--striped .el-table__body tr.el-table__row--striped td.el-table__cell) {
  background: var(--portal-table-hover);
}

.op-btns {
  display: flex;
  align-items: center;
  gap: 8px;
  white-space: nowrap;
}

.op-btns :deep(.el-button) {
  height: auto;
  padding: 0;
  margin-left: 0;
  font-size: 14px;
}

.table-footer {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding-top: 12px;
  flex: 0 0 auto;
}

.table-total {
  font-size: 13px;
  color: var(--portal-text-secondary);
}

@media (max-width: 1200px) {
  .filter-bar:not(.expanded) { flex-wrap: wrap; }
  .filter-bar:not(.expanded) .filter-item { flex: 0 0 auto; }
  .filter-bar:not(.expanded) .filter-item :deep(.el-select),
  .filter-bar:not(.expanded) .filter-item :deep(.el-input) { width: 200px; min-width: 0; }
  .filter-bar.expanded { grid-template-columns: repeat(2, minmax(0, 1fr)); }
}

@media (max-width: 900px) {
  .filter-bar.expanded { grid-template-columns: minmax(0, 1fr); }
}
```
