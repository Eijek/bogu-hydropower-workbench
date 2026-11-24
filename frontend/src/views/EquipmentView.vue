<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { api, statusLabel, timestamp, type Equipment } from '../api'
import { useReporting } from '../reporting'
import TrendChart from '../components/TrendChart.vue'

const props = defineProps<{code: string}>()
const equipment = ref<Equipment>()
const error = ref('')
const selected = ref<number>()
const result = useReporting().takeNotice()

const point = computed(() => equipment.value?.points.find(item => item.id === selected.value))
const rows = computed(() => equipment.value?.history.filter(row => row.point_id === selected.value) ?? [])
const pending = computed(() => equipment.value?.history.filter(row => row.status === 'pending' || row.status === 'in_progress').length ?? 0)
const last = computed(() => rows.value[0])
const samples = computed(() => rows.value.flatMap(row => {
  const base = {at: row.measured_at, value: row.value, abnormal: row.abnormal, retest: false}
  const repair = row.repair
  if (row.status !== 'archived' || !repair?.retest_at || repair.retest_value === null) return [base]
  return [base, {at: repair.retest_at, value: repair.retest_value, abnormal: false, retest: true}]
}))

onMounted(async () => {
  try {
    equipment.value = await api<Equipment>('/equipment/' + encodeURIComponent(props.code))
    selected.value = equipment.value.points[0]?.id
  } catch (problem) {
    error.value = (problem as Error).message
  }
})
</script>

<template>
  <div class="crumb">设备台账 <span>/</span> {{ code }}</div>
  <ElAlert v-if="error" :title="error" type="error" :closable="false" />
  <p v-else-if="!equipment" role="status">正在读取机组…</p>
  <template v-else>
    <header class="page-head">
      <div><h1>{{ equipment.code }} {{ equipment.name }}</h1><p>巡检趋势、异常记录与维修履历</p></div>
      <RouterLink class="primary-button" :to="'/equipment/' + code + '/inspections/new'">＋ 新建巡检</RouterLink>
    </header>
    <ElAlert v-if="result" :title="result" type="success" :closable="false" />
    <div class="overview-grid">
      <section class="card content-card trend-panel">
        <div class="section-head"><div><h2>{{ point?.name ?? '测点' }}趋势</h2><p>单位 {{ point?.unit || '—' }}</p></div>
          <label v-if="equipment.points.length > 1">测点 <select v-model.number="selected"><option v-for="item in equipment.points" :key="item.id" :value="item.id">{{ item.name }}</option></select></label>
        </div>
        <TrendChart v-if="samples.length" :samples="samples" :unit="point?.unit ?? ''" />
        <p v-else class="muted">暂无测量值。</p>
      </section>
      <section class="summary-grid" aria-label="设备摘要">
        <article class="card metric metric-primary">
          <span>最近巡检测值</span>
          <strong>{{ last?.value ?? '—' }} <small>{{ point?.unit }}</small></strong>
          <div class="metric-footer">
            <small>{{ timestamp(last?.measured_at) }}</small>
            <span v-if="last?.abnormal" class="reading-flag">异常</span>
          </div>
        </article>
        <article class="card metric"><span>未归档缺陷</span><strong>{{ pending }} <small>条</small></strong></article>
        <article class="card metric"><span>检查部件</span><strong>{{ point?.component || '—' }}</strong></article>
      </section>
    </div>
    <section class="card content-card">
      <div class="section-head"><div><h2>设备履历</h2><p>按巡检时间从近到远排列</p></div></div>
      <div v-if="rows.length" class="table-scroll">
        <table>
          <thead><tr><th>巡检时间</th><th>记录</th><th>测值</th><th>状态</th><th>详情</th></tr></thead>
          <tbody>
            <tr v-for="row in rows" :key="row.id">
              <td>{{ timestamp(row.measured_at) }}</td>
              <td>{{ row.description || '巡检记录' }}<small v-if="row.status === 'archived' && row.repair" class="block muted">复测 {{ row.repair.retest_value }} {{ point?.unit }} · {{ row.repair.conclusion }}</small></td>
              <td>{{ row.value }} {{ point?.unit }}</td>
              <td><span class="status-pill" :data-status="row.status || 'normal'">{{ row.status ? statusLabel[row.status] : '正常' }}</span></td>
              <td><RouterLink v-if="row.defect_id" :to="'/defects/' + row.defect_id">查看记录</RouterLink><span v-else>—</span></td>
            </tr>
          </tbody>
        </table>
      </div>
      <p v-else class="muted">暂无巡检记录。</p>
    </section>
  </template>
</template>
