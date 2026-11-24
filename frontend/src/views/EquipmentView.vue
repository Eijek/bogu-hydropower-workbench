<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { api, equipmentName, timestamp, type Equipment } from '../api'
import { useReporting } from '../reporting'
import TrendChart from '../components/TrendChart.vue'
import UiIcon from '../components/UiIcon.vue'
import HistoryTable from '../components/HistoryTable.vue'
import SealDiagram from '../components/SealDiagram.vue'

const props = defineProps<{code: string}>()
const equipment = ref<Equipment>()
const error = ref('')
const selected = ref<number>()
const result = useReporting().takeNotice()
const home = computed(() => '/equipment/' + encodeURIComponent(props.code))
const point = computed(() => equipment.value?.points.find(item => item.id === selected.value))
const rows = computed(() => equipment.value?.history.filter(row => row.point_id === selected.value) ?? [])
const outstanding = computed(() => equipment.value?.history.filter(row => row.status === 'pending' || row.status === 'in_progress') ?? [])
const awaiting = computed(() => outstanding.value[0])
const last = computed(() => rows.value[0])
const sameDay = computed(() => rows.value.filter(row => row.measured_at.slice(0, 10) === last.value?.measured_at.slice(0, 10)))
const abnormalCount = computed(() => sameDay.value.filter(row => row.abnormal).length)
const archivedRows = computed(() => rows.value.filter(row => row.status === 'archived' && row.repair))
const lastRetest = computed(() => [...archivedRows.value].sort((a,b) => (b.repair?.retest_at || '').localeCompare(a.repair?.retest_at || ''))[0]?.repair)
const latestPart = computed(() => equipment.value?.history.find(row => row.status === 'archived'
  && row.repair?.spare_code && equipment.value?.points.find(item => item.id === row.point_id)?.component_id === point.value?.component_id))
const trendMode = ref<'all' | 'inspection' | 'retest'>('all')
const trendModes = [{id: 'all', label: '全部'}, {id: 'inspection', label: '巡检'}, {id: 'retest', label: '复测'}] as const
const samples = computed(() => rows.value.flatMap(row => {
  const reading = {at: row.measured_at, value: row.value, abnormal: row.abnormal, retest: false}
  const repair = row.repair
  if (row.status !== 'archived' || !repair?.retest_at || repair.retest_value === null) return [reading]
  return [reading, {at: repair.retest_at, value: repair.retest_value, abnormal: false, retest: true}]
}).filter(row => trendMode.value === 'all' || row.retest === (trendMode.value === 'retest')))
const stats = computed(() => [
  {title:'最近巡检测值', value:last.value?.value ?? '—', unit:point.value?.unit, note:timestamp(last.value?.measured_at), icon:'drop', tone:'teal'},
  {title:'未归档缺陷', value:outstanding.value.length, unit:'条', note:awaiting.value?.description || '当前无待处理记录', icon:'warning', tone:'amber'},
  {title:'最近巡检日', value:sameDay.value.length, unit:'条', note:'正常 ' + (sameDay.value.length - abnormalCount.value) + ' · 异常 ' + abnormalCount.value, icon:'file', tone:'blue'},
  {title:'最近复测', value:lastRetest.value?.retest_value ?? '—', unit:lastRetest.value ? point.value?.unit : '', note:timestamp(lastRetest.value?.retest_at), icon:'trend', tone:'green'},
])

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
  <header class="page-head">
    <div><h1>设备总览</h1><p>{{ equipmentName(code) }} · {{ equipment?.name || '设备' }}<template v-if="point"> / {{ point.component }}</template></p></div>
    <div class="page-actions">
      <RouterLink class="secondary-button" :to="home + '/history'">查看完整履历</RouterLink>
      <RouterLink class="primary-button" :to="home + '/inspections/new'"><UiIcon name="plus" />新建巡检</RouterLink>
    </div>
  </header>
  <ElAlert v-if="error" :title="error" type="error" :closable="false" />
  <p v-else-if="!equipment" role="status">正在读取机组…</p>
  <template v-else>
    <ElAlert v-if="result" :title="result" type="success" :closable="false" />
    <section class="stats-grid" aria-label="设备摘要">
      <article v-for="stat in stats" :key="stat.title" class="card stat" :class="'stat-' + stat.tone">
        <div class="stat-heading"><span class="tinted-icon" :data-tone="stat.tone"><UiIcon :name="stat.icon" /></span>{{ stat.title }}</div>
        <strong>{{ stat.value }} <small>{{ stat.unit }}</small></strong><small>{{ stat.note }}</small>
      </article>
    </section>
    <div class="overview-layout">
      <section id="measurement-trend" class="card content-card">
        <div class="section-head"><div><h2>{{ point?.name ?? '测点' }}趋势</h2><p>同一测点 · {{ point?.unit ?? '—' }}</p></div>
          <label v-if="equipment.points.length > 1">测点 <select v-model.number="selected"><option v-for="item in equipment.points" :key="item.id" :value="item.id">{{ item.name }}</option></select></label>
          <div class="segmented" role="group" aria-label="趋势记录类型">
            <button v-for="mode in trendModes" :key="mode.id" type="button" :aria-pressed="trendMode === mode.id" @click="trendMode = mode.id">{{ mode.label }}</button>
          </div>
        </div>
        <TrendChart v-if="samples.length" :samples="samples" :unit="point?.unit ?? ''" />
        <p v-else class="empty-state">暂无此类型的测量值。</p>
      </section>
      <section class="card content-card">
        <div class="section-head"><h2>当前待办</h2><span v-if="awaiting" class="status-pill" :data-status="awaiting.status">{{ awaiting.status === 'pending' ? '待处理' : '处理中' }}</span></div>
        <div v-if="awaiting" class="inset">
          <h3>{{ awaiting.description || '异常巡检' }}</h3><p class="muted">{{ timestamp(awaiting.measured_at) }} · {{ awaiting.value }} {{ equipment.points.find(item => item.id === awaiting.point_id)?.unit }}</p>
          <p class="muted">来源：定期巡检</p>
        </div>
        <p v-else class="empty-state">当前无待处理记录。</p>
        <div v-if="awaiting?.defect_id" class="panel-actions"><RouterLink class="secondary-button" :to="'/defects/' + awaiting.defect_id">进入缺陷详情</RouterLink></div>
      </section>
      <section class="card content-card">
        <div class="section-head"><h2>最近记录</h2><RouterLink class="secondary-button" :to="home + '/history'">查看履历</RouterLink></div>
        <HistoryTable :rows="equipment.history.slice(0, 3)" :points="equipment.points" compact />
      </section>
      <section v-if="point?.demo_wear_mm != null" class="card content-card">
        <div class="section-head"><h2>{{ point.component }}检查卡</h2><span class="status-pill" data-status="demo">示意数据</span></div>
        <div class="part-grid">
          <SealDiagram />
          <dl class="part-details"><div><dt>模拟磨损量</dt><dd>{{ point.demo_wear_mm }} mm</dd></div>
            <div><dt>最近换件</dt><dd v-if="latestPart?.repair">{{ latestPart.repair.spare_code }} · {{ latestPart.repair.quantity }} 件</dd><dd v-else>待登记</dd></div></dl>
        </div>
        <div class="panel-actions"><RouterLink class="secondary-button" :to="{path: home + '/history', query: {status: 'archived', component: String(point.component_id)}}">查看换件履历</RouterLink></div>
      </section>
    </div>
  </template>
</template>
