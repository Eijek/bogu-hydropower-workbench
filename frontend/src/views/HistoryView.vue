<script setup lang="ts">
import { computed, onMounted, ref, watch } from 'vue'
import { useRoute } from 'vue-router'
import { api, equipmentName, timestamp, type Equipment } from '../api'
import HistoryTable from '../components/HistoryTable.vue'

const props = defineProps<{code: string}>()
const route = useRoute()
const data = ref<Equipment>()
const error = ref('')
const component = ref(typeof route.query.component === 'string' ? route.query.component : '')
const status = ref(typeof route.query.status === 'string' ? route.query.status : '')
const from = ref('')
const until = ref('')
const components = computed(() => [...new Map((data.value?.points || []).map(point => [point.component_id, point.component])).entries()])
const invalidDates = computed(() => Boolean(from.value && until.value && from.value > until.value))
const rows = computed(() => {
  if (invalidDates.value) return []
  return (data.value?.history || []).filter(row => {
    const date = row.measured_at.slice(0, 10)
    const point = data.value?.points.find(item => item.id === row.point_id)
    return (!component.value || String(point?.component_id) === component.value)
      && (!status.value || (row.status ?? 'normal') === status.value)
      && (!from.value || date >= from.value) && (!until.value || date <= until.value)
  })
})
const archived = computed(() => rows.value.filter(row => row.status === 'archived' && row.repair))
const home = '/equipment/' + encodeURIComponent(props.code)

watch(() => route.query, query => {
  component.value = typeof query.component === 'string' ? query.component : ''
  status.value = typeof query.status === 'string' ? query.status : ''
})

function reset() { component.value = ''; status.value = ''; from.value = ''; until.value = '' }

onMounted(async () => {
  try { data.value = await api<Equipment>('/equipment/' + encodeURIComponent(props.code)) }
  catch (problem) { error.value = (problem as Error).message }
})
</script>

<template>
  <header class="page-head"><div><h1>设备履历</h1><p>{{ equipmentName(code) }} / 巡检、维修与复盘</p></div><RouterLink class="secondary-button" :to="home">返回设备总览</RouterLink></header>
  <ElAlert v-if="error" :title="error" type="error" :closable="false" />
  <p v-else-if="!data" role="status">正在读取履历…</p>
  <template v-else>
    <section class="card content-card">
      <div class="section-head"><h2>履历查询</h2><span class="status-pill" data-status="demo" aria-live="polite">{{ rows.length }} 条记录</span></div>
      <div class="fields history-filters">
        <label>开始日期<input v-model="from" type="date"></label>
        <label>结束日期<input v-model="until" type="date"></label>
        <label>部件<select v-model="component"><option value="">全部部件</option><option v-for="[id, name] in components" :key="id" :value="String(id)">{{ name }}</option></select></label>
        <label>记录状态<select v-model="status"><option value="">全部状态</option><option value="normal">正常</option><option value="pending">待处理</option><option value="in_progress">处理中</option><option value="archived">已归档</option></select></label>
        <button type="button" class="secondary-button" @click="reset">重置筛选</button>
      </div>
      <p v-if="invalidDates" role="alert" class="inline-error">结束日期不能早于开始日期。</p>
      <HistoryTable v-else :rows="rows" :points="data.points" />
    </section>
    <div class="overview-layout">
      <section class="card content-card">
        <h2>维修复盘</h2>
        <p v-if="!archived.length" class="empty-state">当前筛选范围内暂无已归档案例。</p>
        <article v-for="row in archived" :key="row.id" class="inset recap">
          <div><h3>{{ row.description || '维修案例' }}</h3>
            <p>{{ row.repair?.result }} · 复测 {{ row.repair?.retest_value }}</p>
            <small>归档 {{ timestamp(row.repair?.archived_at) }}</small></div>
          <RouterLink class="secondary-button" :to="'/defects/' + row.defect_id">打开归档详情</RouterLink>
        </article>
      </section>
      <section class="card content-card">
        <h2>换件记录</h2>
        <p v-if="!archived.some(row => row.repair?.spare_code)" class="empty-state">当前筛选范围内暂无换件记录。</p>
        <ul class="parts-list">
          <li v-for="row in archived.filter(item => item.repair?.spare_code)" :key="row.id">
            <RouterLink :to="'/defects/' + row.defect_id">{{ row.repair?.spare_code }}</RouterLink>
            <span>{{ row.repair?.quantity }} 件</span>
          </li>
        </ul>
      </section>
    </div>
  </template>
</template>
