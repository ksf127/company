# 系统设置列表页统一规范（views/system/*）

系统设置所有页面共用同一套结构，**查询区布局与表格样式只允许由全局 `src/assets/styles/index.scss` 定义**，页面内不再重复写布局样式。
适用于 RuoYi-Vue3 的 `views/system/*`（用户、角色、菜单、部门、岗位、字典、参数、通知公告等）及其同级列表页。

## 1. 页面骨架

```html
<template>
  <div class="app-container list-page">
    <!-- 筛选区：el-form 的 class 必须是 filter-bar，按钮项 class 必须是 filter-actions -->
    <el-form :model="queryParams" ref="queryRef" :inline="true" v-show="showSearch" label-width="80px" class="filter-bar">
      <el-form-item label="菜单名称" prop="menuName">
        <el-input v-model="queryParams.menuName" placeholder="请输入菜单名称" clearable @keyup.enter="handleQuery" />
      </el-form-item>
      <!-- 其余条件，条件项上不要再写 style="width: xxx" -->
      <el-form-item class="filter-actions">
        <el-button type="primary" icon="Search" @click="handleQuery">查询</el-button>
        <el-button icon="Refresh" @click="resetQuery">重置</el-button>
      </el-form-item>
    </el-form>

    <el-row :gutter="10" class="mb8">…新增/导出 + right-toolbar…</el-row>

    <div class="table-wrap">
      <el-table border stripe size="small" height="100%">…</el-table>
    </div>

    <pagination … class="pagination-container" />
  </div>
</template>
```

## 2. 查询区（全局 `form.filter-bar` 已实现，严禁页面覆盖）

- 布局：`display:grid; grid-template-columns: repeat(4, minmax(0,1fr)) auto`，即**每行最多 4 个条件 + 1 列按钮**，所有页面控件宽度完全一致。
- 标签：固定 80px、右对齐、不换行；控件 `width:100%`，占满所在网格列。
- 条件项：全局已加 `width:auto !important`，页面里原写的 `style="width: 200px"`、日期范围 `308px` 全部失效，**新页面不要再写死宽度**。
- 操作按钮 `.filter-actions`：固定第一行最右侧（`grid-column:5; grid-row:1; justify-self:end`），文字不换行。
- 响应式：≤1200px 变 2 列、按钮列第 3 列；≤900px 变 1 列、按钮跟随最后一行。
- 条件少于 4 个时保留空列（不要为了铺满把输入框拉长）；条件多于 4 个时自动换到下一行，按钮仍在首行右侧。
- **禁止**在页面 `<style scoped>` 里再写 `.filter-bar{display:flex…}`、`.filter-actions{margin-left:auto}`：scoped 选择器特异度更高，会覆盖全局网格（曾导致菜单、字典数据、用户组、通知公告四个页面输入框长度不一致）。

## 3. 表格列宽与单元格规范

- 文本列：用 `min-width` 且**至少两列弹性**，让剩余宽度由多列分摊；只有一列 `min-width` 会让它独占全部剩余空间（菜单名称列曾因此异常变宽）。
  - 示例：菜单名称 `min-width="220"`、权限标识 `min-width="180"`、组件路径 `min-width="220"`。
- 窄枚举列（排序/状态/创建时间）：`width` 定宽（80/90/160），排序、状态可加 `align="center"`。
- 操作列：`width` 定宽 + `fixed="right"`，按钮用行内 `<el-button link>` 或 `.op-btns`（`display:flex; gap:8px; white-space:nowrap`），宽度以不换行为准。
- 单元格内图标 + 文字：必须同一行。全局已提供 `.el-table .cell .svg-icon { display:inline-block; vertical-align:middle }`（svg 默认被渲染为 block，会把文字挤到第二行、行高从 36px 变成 ~59px）；页面只需：

  ```html
  <svg-icon :icon-class="row.icon" style="margin-right:6px" /><span>文字</span>
  ```

  不要再包 flex 或换行标签。
- 表头/单元格：`height:36px`、`padding:0`、`.cell{padding:0 10px; line-height:23px}`、表格 `font-size:12px`；写在页面 scoped 的 `.app-container :deep(.el-table …)` 中。

## 4. 页面内允许保留 / 必须删除

- 允许：
  - `.app-container` 白底满高；
  - `.mb8`；
  - `.app-container :deep(.el-table …)` 表格细节；
  - 弹窗插槽内容样式。
- 必须删除：
  - 页面内重复的 `.filter-bar` / `.filter-actions` 布局块；
  - 条件项上写死的宽高。

## 5. 常见回归问题（修复时对照）

| 现象 | 根因 | 修复 |
|---|---|---|
| 每个系统设置页输入框长度不一致 | 页面 scoped 写了 `.filter-bar{display:flex}` 覆盖全局网格 | 删掉页面内重复布局样式 |
| 菜单名称列异常变宽 | 只有一列 `min-width`，独占剩余宽度 | 至少两列文本列写 `min-width` |
| 表格行高从 36px 变成 ~59px | svg 图标默认 block，文字被挤到第二行 | 依赖全局 `.svg-icon` inline-block，按规范写法输出图标 + 文字 |
| 查询按钮单独占一行 | 条件项写死宽度或布局被覆盖 | 去掉写死宽度，让全局 4 列网格生效 |
