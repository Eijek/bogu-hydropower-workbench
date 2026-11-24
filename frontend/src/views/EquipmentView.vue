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
const awaiting = computed(() => equipment.value?.history.find(row => row.status === 'pending' || row.status === 'in_progress'))
const abnormalCount = computed(() => rows.value.filter(row => row.abnormal).length)
const retest = computed(() => rows.value.find(row => row.status === 'archived' && row.repair?.retest_value != null)?.repair)
const trendMode = ref<'all' | 'inspection' | 'retest'>('all')
const trendModes = [{ id: 'all', label: '全部' }, { id: 'inspection', label: '巡检' }, { id: 'retest', label: '复测' }] as const
const defectShare = computed(() => {
  const total = equipment.value?.history.filter(row => row.defect_id !== null).length ?? 0
  return total ? (pending.value / total) * 100 : 0
})
const samples = computed(() => rows.value.flatMap(row => {
  const base = {at: row.measured_at, value: row.value, abnormal: row.abnormal, retest: false}
  const repair = row.repair
  if (row.status !== 'archived' || !repair?.retest_at || repair.retest_value === null) return [base]
  return [base, {at: repair.retest_at, value: repair.retest_value, abnormal: false, retest: true}]
}))

const filteredSamples = computed(() => samples.value.filter(row => (
  trendMode.value === 'all' || row.retest === (trendMode.value === 'retest')
)))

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
    <ElAlert v-if="result" :title="result" type="success" :closable="false" />
    <div class="dashboard-hero">
      <div class="hero-intro">
        <header class="hero-heading">
          <h1>{{ equipment.code }} <span>{{ equipment.name }}</span></h1>
        </header>
        <section class="queue-card" aria-label="当前任务">
          <div>
            <h2>未归档缺陷</h2>
            <strong class="queue-count">{{ pending }} <small>条</small></strong>
          </div>
          <RouterLink v-if="awaiting?.defect_id" :to="'/defects/' + awaiting.defect_id" class="queue-action" aria-label="打开待处理缺陷">↗</RouterLink>
          <span v-else class="queue-action queue-clear" aria-label="无待处理缺陷">✓</span>
          <div class="queue-progress">
            <div class="queue-meter" aria-hidden="true"><span :style="{ width: defectShare + '%' }"></span></div>
            <small class="queue-note">{{ pending ? '有异常记录待处理' : '当前无待处理记录' }}</small>
          </div>
        </section>
        <nav class="quick-actions" aria-label="快捷入口">
          <RouterLink :to="'/equipment/' + code + '/inspections/new'"><span aria-hidden="true">＋</span>巡检上报</RouterLink>
          <a href="#measurement-trend"><span aria-hidden="true">≋</span>测点趋势</a>
          <a href="#equipment-history"><span aria-hidden="true">▤</span>设备履历</a>
        </nav>
      </div>
      <section class="reading-glass" aria-label="最近巡检">
        <RouterLink class="primary-button" :to="'/equipment/' + code + '/inspections/new'">＋ 新建巡检</RouterLink>
        <div class="reading-heading">
          <h2>最近巡检测值</h2>
          <strong>{{ last?.value ?? '—' }} <small>{{ point?.unit }}</small></strong>
          <div class="reading-meta"><small>{{ timestamp(last?.measured_at) }}</small><span v-if="last?.abnormal" class="reading-flag">异常</span></div>
        </div>
        <p v-if="last?.description" class="reading-note">{{ last.description }}</p>
        <dl class="reading-details">
          <div><dt>检查部件</dt><dd>{{ point?.component || '—' }}</dd></div>
          <div><dt>测点</dt><dd>{{ point?.name || '—' }}</dd></div>
        </dl>
        <RouterLink v-if="last?.defect_id" :to="'/defects/' + last.defect_id" class="reading-link">查看巡检记录</RouterLink>
        <a v-else href="#equipment-history" class="reading-link">查看设备履历</a>
      </section>
    </div>
    <section id="measurement-trend" class="dashboard-summary" aria-labelledby="summary-title">
      <div class="section-head summary-head">
        <h2 id="summary-title">测点概览</h2>
        <div class="segmented" role="group" aria-label="趋势记录类型">
          <button v-for="mode in trendModes" :key="mode.id" type="button" :aria-pressed="trendMode === mode.id" @click="trendMode = mode.id">{{ mode.label }}</button>
        </div>
      </div>
      <div class="summary-cards">
        <article class="overview-tile counts-tile">
          <h3>巡检记录</h3>
          <div class="counts-body">
            <span class="counts-ring" aria-hidden="true" :style="{ '--abnormal-share': (rows.length ? abnormalCount / rows.length * 100 : 0) + '%' }"></span>
            <dl><div><dt>异常</dt><dd>{{ abnormalCount }} 条</dd></div><div><dt>正常</dt><dd>{{ rows.length - abnormalCount }} 条</dd></div></dl>
          </div>
        </article>
        <div class="overview-tile trend-panel">
        <div class="section-head"><div><h3>{{ point?.name ?? '测点' }}趋势</h3><p>单位 {{ point?.unit || '—' }}</p></div>
          <label v-if="equipment.points.length > 1">测点 <select v-model.number="selected"><option v-for="item in equipment.points" :key="item.id" :value="item.id">{{ item.name }}</option></select></label>
        </div>
        <TrendChart v-if="filteredSamples.length" :samples="filteredSamples" :unit="point?.unit ?? ''" />
        <p v-else class="muted">暂无此类型的测量值。</p>
        </div>
        <article class="overview-tile retest-tile">
          <h3>最近复测</h3>
          <strong>{{ retest?.retest_value ?? '—' }} <small v-if="retest">{{ point?.unit }}</small></strong>
          <small>{{ retest ? timestamp(retest.retest_at) : '暂无复测记录' }}</small>
        </article>
      </div>
    </section>
    <section id="equipment-history" class="card content-card">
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
