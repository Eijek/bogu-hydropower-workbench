<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { api, equipmentName, priorityLabel, severityLabel, statusLabel, timestamp, type Defect, type DefectPlan, type Repair } from '../api'
import { useReporting } from '../reporting'

const props = defineProps<{id: string; fieldMode?: boolean}>()
const detail = ref<Defect>()
const error = ref('')
const notice = ref(useReporting().takeNotice())
const busy = ref(false)
const draft = reactive({
  result: '', retest_at: '', retest_value: '' as number | '', conclusion: '',
  spare_code: '', quantity: '' as number | '', archive_note: '',
})
const plan = reactive({
  severity: '' as '' | keyof typeof severityLabel,
  priority: '' as '' | keyof typeof priorityLabel,
  planned_start: '', planned_end: '', shutdown: false, shutdown_scope: '', shutdown_start: '', shutdown_end: '',
})
const archived = computed(() => detail.value?.status === 'archived')
const eventLabel: Record<Defect['events'][number]['action'], string> = {
  reported: '异常上报', plan_saved: '保存研判与检修计划', repair_saved: '保存维修记录', archived: '确认归档',
}
const defectPath = '/defects/' + encodeURIComponent(props.id)
const home = computed(() => '/equipment/' + encodeURIComponent(detail.value?.equipment_code || 'HWM-01'))
let savedPlan = ''

function casePlan(): DefectPlan {
  return {
    severity: plan.severity || null, priority: plan.priority || null,
    planned_start: plan.planned_start || null, planned_end: plan.planned_end || null,
    shutdown: plan.shutdown, shutdown_scope: plan.shutdown ? plan.shutdown_scope : '',
    shutdown_start: plan.shutdown ? plan.shutdown_start || null : null,
    shutdown_end: plan.shutdown ? plan.shutdown_end || null : null,
  }
}

function hydrateDraft(repair: Repair | null) {
  if (!repair) return
  Object.assign(draft, {
    result: repair.result, conclusion: repair.conclusion,
    retest_at: repair.retest_at?.slice(0, 16) ?? '', retest_value: repair.retest_value ?? '',
    spare_code: repair.spare_code ?? '', quantity: repair.quantity ?? '', archive_note: repair.archive_note ?? '',
  })
}

function hydratePlan(data: Defect) {
  const window = data.plan
  const shutdown = window ?? data.repair
  Object.assign(plan, {
    severity: window?.severity ?? '', priority: window?.priority ?? '',
    planned_start: window?.planned_start?.slice(0, 16) ?? '', planned_end: window?.planned_end?.slice(0, 16) ?? '',
    shutdown: shutdown?.shutdown ?? false, shutdown_scope: shutdown?.shutdown_scope ?? '',
    shutdown_start: shutdown?.shutdown_start?.slice(0, 16) ?? '', shutdown_end: shutdown?.shutdown_end?.slice(0, 16) ?? '',
  })
  savedPlan = JSON.stringify(casePlan())
}

async function load() {
  const latest = await api<Defect>(defectPath)
  detail.value = latest
  return latest
}

onMounted(async () => {
  try {
    const latest = await load()
    hydrateDraft(latest.repair)
    hydratePlan(latest)
  } catch (problem) { error.value = (problem as Error).message }
})

async function persistPlan() {
  await api<DefectPlan>(defectPath + '/plan', 'PUT', casePlan())
  hydratePlan(await load())
}

async function savePlan() {
  if (busy.value || archived.value || props.fieldMode) return
  error.value = ''; notice.value = ''; busy.value = true
  try {
    await persistPlan()
    notice.value = '研判与检修计划已保存。'
  } catch (problem) {
    error.value = (problem as Error).message
  } finally { busy.value = false }
}

async function save(archive: boolean) {
  if (busy.value || archived.value || (archive && props.fieldMode)) return
  error.value = ''; notice.value = ''
  if (archive && (!draft.result.trim() || !draft.retest_at || draft.retest_value === '' || !draft.conclusion.trim())) {
    error.value = '归档前须填写处理结果、复测时间、复测值及结论。'
    return
  }
  busy.value = true
  const payload: Omit<Repair, 'shutdown' | 'shutdown_scope' | 'shutdown_start' | 'shutdown_end'> = {
    result: draft.result, retest_at: draft.retest_at || null, retest_value: draft.retest_value === '' ? null : draft.retest_value,
    conclusion: draft.conclusion, spare_code: draft.spare_code || null,
    quantity: draft.spare_code && draft.quantity !== '' ? draft.quantity : null,
    ...(props.fieldMode ? {} : {archive_note: draft.archive_note}),
  }
  try {
    if (archive && JSON.stringify(casePlan()) !== savedPlan) await persistPlan()
    await api(defectPath + '/repair', 'PUT', payload)
    if (archive) await api(defectPath + '/archive', 'POST')
    hydrateDraft((await load()).repair)
    notice.value = archive ? '已归档，可在设备履历回看。' : '维修记录已保存。'
  } catch (problem) {
    error.value = (problem as Error).message
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <ElAlert v-if="error && !detail" :title="error" type="error" :closable="false" />
  <p v-else-if="!detail" role="status">正在读取缺陷…</p>
  <template v-else>
    <header v-if="!fieldMode" class="page-head">
      <div><h1>缺陷与维修详情</h1><p>{{ equipmentName(detail.equipment_code) }} / 缺陷 #{{ detail.id }}</p></div>
      <div class="page-actions">
        <RouterLink class="secondary-button" :to="home + '/history'">设备履历</RouterLink>
        <button v-if="!archived" class="primary-button" :disabled="busy" @click="save(true)">确认归档</button>
      </div>
    </header>
    <section class="card content-card defect-source">
      <div class="section-head">
        <div><h2>{{ detail.inspection.description || detail.component + '异常' }}</h2><p>原始巡检 · {{ timestamp(detail.inspection.measured_at) }} · {{ detail.point }}</p></div>
        <span class="status-pill" :data-status="detail.status">{{ statusLabel[detail.status] }}</span>
      </div>
      <p class="source-reading">原始漏水量 <strong>{{ detail.inspection.value }} {{ detail.unit }}</strong></p>
      <img v-if="detail.inspection.photo" :src="detail.inspection.photo" alt="现场巡检图片" class="inspection-photo">
    </section>
    <ElAlert v-if="error" :title="error" type="error" :closable="false" />
    <ElAlert v-else-if="notice" :title="notice" type="success" :closable="false" />
    <div class="details-grid">
      <div class="panel-stack">
        <section v-if="!fieldMode" class="card content-card">
          <div class="section-head"><h2>缺陷研判与检修计划</h2><span v-if="plan.priority" class="status-pill" data-status="demo">{{ plan.priority }} · {{ priorityLabel[plan.priority] }}</span></div>
          <form @submit.prevent="savePlan">
            <fieldset :disabled="archived || busy">
              <div class="fields plan-fields">
                <label>缺陷等级<select v-model="plan.severity"><option value="">待研判</option><option v-for="(label, key) in severityLabel" :key="key" :value="key">{{ label }}</option></select></label>
                <label>处理优先级<select v-model="plan.priority"><option value="">未设置</option><option v-for="(label, key) in priorityLabel" :key="key" :value="key">{{ key }} · {{ label }}</option></select></label>
                <label>计划开始时间<input v-model="plan.planned_start" type="datetime-local"></label>
                <label>计划结束时间<input v-model="plan.planned_end" type="datetime-local"></label>
                <label class="inline-check wide"><input v-model="plan.shutdown" type="checkbox">涉及计划停机</label>
                <template v-if="plan.shutdown">
                  <label class="wide">停机范围<input v-model="plan.shutdown_scope" maxlength="2000"></label>
                  <label>停机开始时间<input v-model="plan.shutdown_start" type="datetime-local"></label>
                  <label>停机结束时间<input v-model="plan.shutdown_end" type="datetime-local"></label>
                </template>
              </div>
            </fieldset>
            <div v-if="!archived" class="form-actions"><ElButton native-type="submit" :disabled="busy">保存研判与计划</ElButton></div>
          </form>
        </section>
        <section v-else class="card content-card field-plan">
          <h2>检修计划</h2>
          <p v-if="detail.plan?.planned_start">{{ timestamp(detail.plan.planned_start) }} 至 {{ timestamp(detail.plan.planned_end) }}</p>
          <p v-else class="muted">尚未设置检修时间。</p>
          <small v-if="plan.shutdown">停机范围：{{ plan.shutdown_scope || '待填写' }}</small>
        </section>
        <section class="card content-card">
          <h2>{{ archived ? '归档结果与复盘' : '现场作业与复测' }}</h2>
          <form @submit.prevent="save(false)">
            <fieldset :disabled="archived || busy">
              <div class="fields">
                <label class="wide">处理结果<textarea v-model="draft.result" rows="3" maxlength="2000" placeholder="记录处理过程与结果"></textarea></label>
                <label>复测时间<input v-model="draft.retest_at" type="datetime-local"></label>
                <label>复测漏水量 (L/min)<input v-model.number="draft.retest_value" type="number" min="0" step="any" inputmode="decimal"></label>
                <label>使用备件<select v-model="draft.spare_code"><option value="">无</option><option v-for="spare in detail.spares" :key="spare.code" :value="spare.code">{{ spare.name }} · {{ spare.code }}</option></select></label>
                <label>用量<input v-model.number="draft.quantity" :disabled="!draft.spare_code" type="number" min="1" max="10000" step="1"></label>
                <label class="wide">复测结论<textarea v-model="draft.conclusion" rows="2" maxlength="2000"></textarea></label>
                <label v-if="!fieldMode" class="wide">归档备注（选填）<textarea v-model="draft.archive_note" rows="2" maxlength="2000"></textarea></label>
              </div>
            </fieldset>
            <div v-if="!archived" class="form-actions" :class="{'field-actions': fieldMode}">
              <RouterLink v-if="fieldMode" class="secondary-button" :to="defectPath">查看完整详情</RouterLink>
              <ElButton native-type="submit" :type="fieldMode ? 'primary' : 'default'" :loading="busy">{{ fieldMode ? '保存复测记录' : '保存维修记录' }}</ElButton>
            </div>
            <p v-else class="muted archive-time">归档时间 {{ timestamp(detail.repair?.archived_at) }}</p>
          </form>
        </section>
      </div>
      <aside v-if="!fieldMode" class="panel-stack">
        <section class="card content-card comparison-card">
          <h2>前后测值</h2>
          <dl class="comparison">
            <div><dt>巡检</dt><dd>{{ detail.inspection.value }} {{ detail.unit }}</dd></div>
            <div><dt>复测</dt><dd>{{ detail.repair?.retest_value == null ? '—' : detail.repair.retest_value + ' ' + detail.unit }}</dd></div>
          </dl>
        </section>
        <section class="card content-card">
          <h2>故障处置时间线</h2>
          <ol class="timeline"><li v-for="(event, i) in detail.events" :key="i"><strong>{{ eventLabel[event.action] }}</strong><small>{{ timestamp(event.at) }}</small></li></ol>
        </section>
        <section class="card content-card">
          <h2>备件与 SOP</h2>
          <p v-for="spare in detail.spares" :key="spare.code" class="description"><strong>{{ spare.name }}</strong> <small>{{ spare.code }}</small><br>{{ spare.specification }}<br>样例库存 {{ spare.stock }} 件 · 交期 {{ spare.lead_days }} 天</p>
          <details v-if="detail.checklist"><summary>{{ detail.checklist.title }}</summary><ul><li v-for="step in detail.checklist.steps" :key="step">{{ step }}</li></ul></details>
        </section>
      </aside>
    </div>
  </template>
</template>
