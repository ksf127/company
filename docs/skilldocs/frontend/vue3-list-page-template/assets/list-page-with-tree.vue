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
          <div class="filter-bar" :class="{ expanded: filterExpanded }">
            <div class="filter-item">
              <span class="f-label">名称</span>
              <ElInput v-model="query.name" placeholder="请输入" clearable />
            </div>
            <template v-if="filterExpanded">
              <div class="filter-item">
                <span class="f-label">状态</span>
                <ElSelect v-model="query.status" placeholder="请选择" clearable>
                  <ElOption label="全部" value="" />
                </ElSelect>
              </div>
              <div class="filter-item">
                <span class="f-label">时间</span>
                <ElDatePicker v-model="query.dateRange" type="daterange" value-format="YYYY-MM-DD" />
              </div>
            </template>
            <div class="filter-actions">
              <ElButton type="primary" @click="handleQuery">查询</ElButton>
              <ElButton @click="handleReset">重置</ElButton>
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
              <ElTableColumn prop="name" label="名称" min-width="200" show-overflow-tooltip />
              <ElTableColumn prop="statusText" label="状态" width="90" align="center" />
              <ElTableColumn prop="createTime" label="创建时间" width="160" />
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

<script setup>
// 仅示意骨架：替换为真实接口与字段
import { reactive, ref } from 'vue'

const leftVisible = ref(true)
const filterExpanded = ref(false)
const search = ref('')
const includeChild = ref(false)
const activeName = ref('')
const list = ref([{ name: '示例客户', count: 0 }])

const query = reactive({ name: '', status: '', dateRange: [] })
const page = reactive({ current: 1, size: 20, total: 0 })
const tableData = ref([])

function handleQuery() {
  page.current = 1
  // TODO: 调用列表接口
}

function handleReset() {
  query.name = ''
  query.status = ''
  query.dateRange = []
  handleQuery()
}
</script>

<style scoped lang="scss">
/* 完整样式（.page / .main-row / .aside-toggle / .left-panel / .panel / .filter-bar /
   .op-btns / .table-footer / 媒体查询）见 references/list-page-with-tree.md，整段复制到此处 */
</style>
