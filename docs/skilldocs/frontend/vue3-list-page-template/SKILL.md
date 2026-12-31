---
name: vue3-list-page-template
description: Vue3 + Element Plus 管理端业务列表页样式与结构模板：左侧分类树/客户面板 + 筛选区 + 操作栏 + 紧凑表格 + 固定分页，以及系统设置列表页（el-form.filter-bar）、弹窗（el-dialog）与隐藏路由独立页规范。当需要新增或改造业务列表页、统一页面视觉、按既有列表页基准样式实现时使用。不用于纯表单页、详情页或监控大屏。
---

# Vue3 列表页模板（Element Plus 管理端）

把基准列表页（如 `src/views/device/DeviceListView.vue`）的视觉与交互约定复制到新的业务列表页。只复用结构与样式，业务字段按实际需求替换。
基础规则：主色 `#4a7dff`、圆角 4px、表格 12px / 行高 36px、按钮高 32px。

## 适用与不适用

- 适用：带左侧分类树/客户列表 + 右侧数据表格的业务列表页（设备、电池、故障、订单、告警记录等），以及系统设置各列表页。
- 不适用：纯表单页、详情页、监控大屏。
- 两种筛选区结构，按模块选用，**不要混用**：
  - 业务模块（设备/故障等）：`div.filter-bar`（`references/list-page-with-tree.md` 的模板结构）。
  - 系统设置模块（如 `views/system/*`）：`el-form class="filter-bar"`，布局由全局 `src/assets/styles/index.scss` 的 `form.filter-bar` 四列网格统一提供（见 `references/system-list-page.md`）。

## 页面骨架（业务列表页：左侧树 + 右侧表格）

```html
<template>
  <div class="page">
    <div class="main-row" :class="{ 'customer-hidden': !leftVisible }">
      <!-- 贴边收起/展开把手 -->
      <button type="button" class="aside-toggle" @click="leftVisible = !leftVisible">
        <ElIcon :size="14">
          <DArrowLeft v-if="leftVisible" />
          <DArrowRight v-else />
        </ElIcon>
      </button>

      <!-- 左侧树 / 客户列表 -->
      <div v-show="leftVisible" class="left-panel">
        <div class="left-header"><span class="left-title">客户列表</span></div>
        <ElInput v-model="search" placeholder="请输入名称" class="customer-search" clearable>
          <template #prefix><ElIcon><Search /></ElIcon></template>
        </ElInput>
        <ElCheckbox v-model="includeChild" class="child-check">包含下级</ElCheckbox>
        <div class="customer-list">
          <div
            v-for="c in list"
            :key="c.name"
            :class="['customer-item', { active: activeName === c.name }]"
            @click="activeName = c.name"
          >（{{ c.count }}）{{ c.name }}</div>
        </div>
      </div>

      <!-- 右侧内容 -->
      <div class="right-panel">
        <div class="panel">
          <div class="filter-bar">
            <!-- 默认展示 3 个常用条件；其余放进 v-if="filterExpanded" -->
            <div class="filter-item">
              <span class="f-label">名称</span>
              <ElInput v-model="query.name" placeholder="请输入" clearable />
            </div>
            <div class="filter-actions">
              <ElButton type="primary">查询</ElButton>
              <ElButton>重置</ElButton>
              <ElButton text type="primary" @click="filterExpanded = !filterExpanded">
                {{ filterExpanded ? '收起' : '展开' }}
                <ElIcon><ArrowUp v-if="filterExpanded" /><ArrowDown v-else /></ElIcon>
              </ElButton>
            </div>
          </div>

          <div class="action-bar">
            <ElButton type="primary">新增</ElButton>
            <ElButton>导出</ElButton>
          </div>

          <div class="table-wrap">
            <ElTable :data="tableData" border stripe size="small" height="100%">
              <!-- 列：固定宽度，操作列 fixed="right" -->
              <ElTableColumn label="操作" width="170" fixed="right">
                <template #default="{ row }">
                  <div class="op-btns">
                    <ElButton text type="primary">详情</ElButton>
                    <ElButton text type="primary">编辑</ElButton>
                    <ElButton text type="danger">删除</ElButton>
                  </div>
                </template>
              </ElTableColumn>
            </ElTable>
          </div>

          <div class="table-footer">
            <span class="table-total">共 {{ page.total }} 条</span>
            <ElPagination
              v-model:current-page="page.current"
              v-model:page-size="page.size"
              :total="page.total"
              :page-sizes="[10, 20, 50, 100]"
              layout="sizes, prev, pager, next, jumper"
              background
            />
          </div>
        </div>
      </div>
    </div>
  </div>
</template>
```

完整样式（SCSS，复制到 `<style scoped>` 按需删减）见 `references/list-page-with-tree.md`；骨架文件见 `assets/list-page-with-tree.vue`。

## 必须遵守的约定

- 字体/主色用页面根变量：`--portal-text:#333`、`--portal-text-secondary:#666`、`--portal-text-muted:#a8a8a8`、`--portal-divider:#ebeef5`、`--portal-th-bg:#f5f7fa`、`--el-color-primary:#4a7dff`。
- 筛选文案统一「查询 / 重置 / 展开|收起」，不要用「搜索」。
- 筛选区必须可收起：只保留 3 个常用条件，其余放进 `<template v-if="filterExpanded">`；`.filter-actions` 始终在首行右侧（`margin-left:auto`）。
- 表格必须 `border stripe size="small" height="100%"`，外层 `.table-wrap` 撑满剩余高度，分页固定在底部（页面不出现双滚动条）。
- 行内操作统一 `.op-btns` + `ElButton text`，危险操作用 `type="danger"`，操作列 `fixed="right"`；列宽不足时加宽而不是换行。
- 弹窗外观不要写在本页 scoped 样式里（会被 teleport 到 body），统一走全局 `index.scss` 的 `.el-dialog`；页面内只写插槽内容样式。
- 页面白底：`.page` 不额外加灰底，灰底由 `AppMain` 提供；需要满高时用 `height:100%`。

> RuoYi-Vue3 脚手架可直接使用 `pagination`、`right-toolbar`、`proxy.$tab` 等内置能力；其他 Vue3 + Element Plus 项目用等价组件/API 替换即可，视觉规范不变。

## 系统设置列表页规范（views/system/*）

- 页面根 `div.app-container.list-page`；筛选区 `el-form.filter-bar`，按钮项 `class="filter-actions"`。
- 查询区布局只由全局 `form.filter-bar` 定义（4 列条件 + 1 列按钮，≤1200px 2 列，≤900px 1 列），**页面 scoped 里禁止再写 `.filter-bar` / `.filter-actions` 布局**，条件项也不要写死宽度。
- 文本列用 `min-width` 且至少两列弹性；窄枚举列定宽（80/90/160）；操作列定宽 + `fixed="right"`。
- 单元格内图标 + 文字必须同一行（全局已把 `.svg-icon` 设为 inline-block）；表头/单元格 36px、12px 字号。
- 细节见 `references/system-list-page.md`，骨架见 `assets/system-list-page.vue`。

## 弹窗（el-dialog）规范

- 定位、居中、最大高度、圆角阴影、分隔线、底栏右对齐全部在全局 `index.scss` 定义；页面**不要写** `top`、`margin-top`、自定义阴影圆角。
- 宽度：简单表单（4~6 字段）`width="500px"`；带表格/选择列表 `width="800px"`；窄屏由 `class="app-dialog"` 兜底。
- 弹窗内表单 `label-width="auto"`（不写死小宽度），标签单行、控件左边缘对齐。
- 弹窗内表格同样 `border stripe size="small"`；弹窗内分页用静态定位（全局已处理）。
- 细节见 `references/dialog-spec.md`。

## 操作列跳转的独立页面（隐藏路由）

- 「分配角色 / 分配用户」这类跳转是隐藏路由独立页面，不是弹窗；页面根 `app-container list-page`，与系统设置列表页同一套视觉。
- 只读回显区仍用 `filter-bar`（控件 disabled）；主表格只放「已分配」数据；分配动作放右上角按钮 + 弹窗（弹窗内全量候选勾选，按 `flag` 预勾选）。
- 底部按钮用 `.form-actions` 真正水平居中；返回/关闭用关闭当前页签（`proxy.$tab.closeOpenPage(...)`），不要 `router.back()`。
- 细节见 `references/hidden-route-page.md`。

## 落地检查清单

- [ ] 左侧面板可用贴边把手收起，收起后右侧自适应占满。
- [ ] 筛选区默认一行、按钮在右侧；展开后四列对齐，按钮不单独占一行。
- [ ] 表格无横向溢出，操作列 `fixed="right"` 且不换行。
- [ ] 分页固定在面板底部，页面本身不出现滚动条。
- [ ] 主色为 `#4a7dff`，圆角 4px，表格 12px / 行高 36px。
- [ ] 弹窗样式不写 scoped 根节点样式。
- [ ] 弹窗打开后水平垂直居中（上下左右留白均等），内容超高时只在弹窗内部滚动，标题与底部按钮不被遮挡。
- [ ] 弹窗内表单 `label-width="auto"`，所有标签单行显示、控件左边缘对齐。
- [ ] 操作列跳转的独立页面为 `app-container list-page` + 表格 + 分页，底部按钮水平居中、点击返回关闭当前页签。
- [ ] 系统设置页查询区为 `el-form.filter-bar`，页面内无 `.filter-bar` 布局样式、条件项无写死宽度；同视口下各页输入框长度一致。
- [ ] 系统设置页表头/单元格 36px，图标与文字一行，行内操作按钮不换行。

## 参考文件

- `references/list-page-with-tree.md`：业务列表页（左侧树 + 表格）骨架说明、必须遵守的约定、完整 SCSS。
- `references/system-list-page.md`：系统设置列表页统一规范（全局网格、列宽、单元格、允许保留 / 必须删除的样式）。
- `references/dialog-spec.md`：弹窗定位、宽度、表单标签、弹窗内表格规范。
- `references/hidden-route-page.md`：隐藏路由独立页面（分配角色/分配用户）结构与约定。
- `assets/list-page-with-tree.vue`：业务列表页（左侧树 + 表格）骨架文件。
- `assets/system-list-page.vue`：系统设置列表页骨架文件。
