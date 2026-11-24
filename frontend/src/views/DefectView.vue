<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { api, statusLabel, timestamp, type Defect, type Repair } from '../api'
import { useReporting } from '../reporting'

const props = defineProps<{id: string}>()
const detail = ref<Defect>()
const error = ref('')
const notice = ref(useReporting().takeNotice())
const busy = ref(false)
const draft = reactive({
  result: '', retest_at: '', retest_value: '' as number | '', conclusion: '',
  spare_code: '', quantity: '' as number | '', shutdown: false,
  shutdown_scope: '', shutdown_start: '', shutdown_end: '',
})
const archived = computed(() => detail.value?.status === 'archived')
const eventLabel = {reported: '异常上报', repair_saved: '保存维修记录', archived: '确认归档'}

function hydrate(repair: Repair | null) {
  if (!repair) return
  Object.assign(draft, {
    ...repair,
    retest_at: repair.retest_at?.slice(0, 16) ?? '', retest_value: repair.retest_value ?? '',
    spare_code: repair.spare_code ?? '', quantity: repair.quantity ?? '',
    shutdown_start: repair.shutdown_start?.slice(0, 16) ?? '', shutdown_end: repair.shutdown_end?.slice(0, 16) ?? '',
  })
}

async function load() {
  detail.value = await api<Defect>('/defects/' + encodeURIComponent(props.id))
  hydrate(detail.value.repair)
}

onMounted(async () => {
  try { await load() }
  catch (problem) { error.value = (problem as Error).message }
})

async function save(archive: boolean) {
  if (busy.value || archived.value) return
  error.value = ''
  notice.value = ''
  if (archive && (!draft.result.trim() || !draft.retest_at || draft.retest_value === '' || !draft.conclusion.trim())) {
    error.value = '归档前须填写处理结果、复测时间、复测值及结论。'
    return
  }
  if (archive && draft.shutdown && (!draft.shutdown_scope.trim() || !draft.shutdown_start || !draft.shutdown_end)) {
    error.value = '计划停机须填写范围、开始及结束时间。'
    return
  }
  busy.value = true
  const payload: Repair = {
    result: draft.result, retest_at: draft.retest_at || null, retest_value: draft.retest_value === '' ? null : draft.retest_value,
    conclusion: draft.conclusion, spare_code: draft.spare_code || null,
    quantity: draft.spare_code && draft.quantity !== '' ? draft.quantity : null,
    shutdown: draft.shutdown, shutdown_scope: draft.shutdown_scope,
    shutdown_start: draft.shutdown_start || null, shutdown_end: draft.shutdown_end || null,
  }
  try {
    await api('/defects/' + props.id + '/repair', 'PUT', payload)
    if (archive) await api('/defects/' + props.id + '/archive', 'POST')
    await load()
    notice.value = archive ? '已归档，可在设备履历回看。' : '维修记录已保存。'
  } catch (problem) {
    error.value = (problem as Error).message
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <div class="crumb"><RouterLink :to="'/equipment/' + (detail?.equipment_code || 'HWM-01')">设备履历</RouterLink><span>/</span> 缺陷与维修</div>
  <ElAlert v-if="error && !detail" :title="error" type="error" :closable="false" />
  <p v-else-if="!detail" role="status">正在读取缺陷…</p>
  <template v-else>
    <header class="page-head">
      <div><h1>{{ detail.component }}异常</h1><p>{{ detail.equipment_code }} · 缺陷 #{{ detail.id }}</p></div>
      <span class="status-pill" :data-status="detail.status">{{ statusLabel[detail.status] }}</span>
    </header>
    <section class="card content-card">
      <div class="section-head"><div><h2>原始巡检</h2><p>{{ timestamp(detail.inspection.measured_at) }} · {{ detail.point }}</p></div><span class="measure">{{ detail.inspection.value }} <small>{{ detail.unit }}</small></span></div>
      <p class="description">{{ detail.inspection.description }}</p>
      <img v-if="detail.inspection.photo" :src="detail.inspection.photo" alt="现场巡检图片" class="inspection-photo">
    </section>
    <div class="details-grid">
      <section class="card content-card">
        <h2>维修记录</h2>
        <ElAlert v-if="error" :title="error" type="error" :closable="false" />
        <ElAlert v-else-if="notice" :title="notice" type="success" :closable="false" />
        <form @submit.prevent="save(false)">
          <fieldset :disabled="archived || busy">
            <div class="fields">
              <label class="wide">处理结果<textarea v-model="draft.result" rows="3" maxlength="2000" placeholder="记录处理过程与结果"></textarea></label>
              <label>复测时间<input v-model="draft.retest_at" type="datetime-local"></label>
              <label>复测漏水量 (L/min)<input v-model.number="draft.retest_value" type="number" min="0" step="any" inputmode="decimal"></label>
              <label>使用备件<select v-model="draft.spare_code"><option value="">无</option><option v-for="spare in detail.spares" :key="spare.code" :value="spare.code">{{ spare.name }} · {{ spare.code }}</option></select></label>
              <label>用量<input v-model.number="draft.quantity" :disabled="!draft.spare_code" type="number" min="1" max="10000" step="1"></label>
              <label class="wide">复测结论<textarea v-model="draft.conclusion" rows="2" maxlength="2000"></textarea></label>
              <label class="inline-check wide"><input v-model="draft.shutdown" type="checkbox">涉及计划停机</label>
              <template v-if="draft.shutdown">
                <label class="wide">停机范围<input v-model="draft.shutdown_scope" maxlength="2000"></label>
                <label>开始时间<input v-model="draft.shutdown_start" type="datetime-local"></label>
                <label>结束时间<input v-model="draft.shutdown_end" type="datetime-local"></label>
              </template>
            </div>
          </fieldset>
          <div v-if="!archived" class="form-actions">
            <ElButton native-type="submit" :disabled="busy">保存维修记录</ElButton>
            <ElButton type="primary" :loading="busy" @click="save(true)">确认归档</ElButton>
          </div>
          <p v-else class="muted">归档时间 {{ timestamp(detail.repair?.archived_at) }}</p>
        </form>
      </section>
      <aside class="details-side">
        <section class="card content-card">
          <h2>前后测值</h2>
          <dl class="comparison">
            <div><dt>巡检</dt><dd>{{ detail.inspection.value }} {{ detail.unit }}</dd></div>
            <div><dt>复测</dt><dd>{{ detail.repair?.retest_value == null ? '—' : detail.repair.retest_value + ' ' + detail.unit }}</dd></div>
          </dl>
        </section>
        <section class="card content-card">
          <h2>维修时间线</h2>
          <ol class="timeline"><li v-for="(event, i) in detail.events" :key="i"><strong>{{ eventLabel[event.action] }}</strong><small>{{ timestamp(event.at) }}</small></li></ol>
        </section>
        <section class="card content-card">
          <h2>备件与 SOP</h2>
          <template v-for="spare in detail.spares" :key="spare.code">
            <p class="description"><strong>{{ spare.name }}</strong> <small>{{ spare.code }}</small><br>{{ spare.specification }}<br>样例库存 {{ spare.stock }} 件 · 交期 {{ spare.lead_days }} 天</p>
          </template>
          <details v-if="detail.checklist"><summary>{{ detail.checklist.title }}</summary><ul><li v-for="step in detail.checklist.steps" :key="step">{{ step }}</li></ul></details>
        </section>
      </aside>
    </div>
  </template>
</template>
