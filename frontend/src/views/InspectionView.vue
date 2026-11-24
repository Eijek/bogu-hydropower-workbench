<script setup lang="ts">
import { computed, onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { api, equipmentName, localTime, type Equipment, type Inspection } from '../api'
import { useReporting } from '../reporting'

const props = defineProps<{code: string; fieldMode?: boolean}>()
const router = useRouter()
const reporting = useReporting()
const equipment = ref<Equipment>()
const error = ref('')
const loading = ref(false)
const photoLoading = ref(false)
const photo = ref<string | null>(null)
const selected = computed(() => equipment.value?.points.find(point => point.id === form.point_id))
const form = reactive({point_id: 0, measured_at: localTime(), value: '' as number | '', abnormal: true, description: ''})
let requestKey = crypto.randomUUID()
let lastSubmitted = ''

onMounted(async () => {
  try {
    equipment.value = await api<Equipment>('/equipment/' + encodeURIComponent(props.code))
    form.point_id = equipment.value.points[0]?.id || 0
  } catch (problem) {
    error.value = (problem as Error).message
  }
})

function selectPhoto(event: Event) {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  photo.value = null
  error.value = ''
  if (!file) return
  if (file.size > 2 * 1024 * 1024 || !['image/png', 'image/jpeg', 'image/webp'].includes(file.type)) {
    error.value = '请选择不超过 2 MiB 的 PNG、JPEG 或 WebP 图片。'
    input.value = ''
    return
  }
  const reader = new FileReader()
  photoLoading.value = true
  reader.onload = () => { photo.value = String(reader.result) }
  reader.onerror = () => { error.value = '图片读取失败，请重新选择。'; input.value = '' }
  reader.onloadend = () => { photoLoading.value = false }
  reader.readAsDataURL(file)
}

async function submit() {
  if (loading.value || photoLoading.value) return
  if (!form.point_id || form.value === '' || !form.measured_at || (form.abnormal && !form.description.trim())) {
    error.value = '请填写测点、时间、漏水量和异常描述。'
    return
  }
  loading.value = true
  error.value = ''
  const payload = {...form, photo: photo.value}
  const fingerprint = JSON.stringify(payload)
  if (lastSubmitted && lastSubmitted !== fingerprint) requestKey = crypto.randomUUID()
  lastSubmitted = fingerprint
  try {
    const record = await api<Inspection>('/inspections', 'POST', {...payload, request_key: requestKey})
    reporting.notice = '巡检已提交。'
    await router.push(record.defect_id ? '/defects/' + record.defect_id + (props.fieldMode ? '/field' : '') : '/equipment/' + props.code)
  } catch (problem) {
    error.value = (problem as Error).message
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <header v-if="!fieldMode" class="page-head"><div><h1>巡检上报</h1><p>设备总览 / {{ equipmentName(code) }} / 新巡检记录</p></div><RouterLink class="secondary-button" :to="'/equipment/' + code">返回设备总览</RouterLink></header>
  <section v-else-if="equipment" class="card content-card field-plan">
    <h1>{{ equipmentName(code) }} · {{ selected?.component || '巡检' }}</h1>
    <p class="muted">{{ selected?.name }} · {{ selected?.unit }}</p>
  </section>
  <ElAlert v-if="error" :title="error" type="error" :closable="false" />
  <p v-if="!equipment && !error" role="status">正在读取测点…</p>
  <div v-if="equipment" class="details-grid">
    <form class="card content-card" @submit.prevent="submit">
      <div class="section-head"><div><h2>测量记录</h2><p>时间使用北京时间。</p></div></div>
      <div class="fields">
        <label>机组<input :value="equipmentName(equipment.code) + ' · ' + equipment.name" readonly></label>
        <label>测点<select v-model.number="form.point_id" required><option v-for="point in equipment.points" :key="point.id" :value="point.id">{{ point.component }} · {{ point.name }}</option></select></label>
        <label>测量时间<input v-model="form.measured_at" type="datetime-local" required></label>
        <label>漏水量 (L/min)<input v-model.number="form.value" type="number" min="0" step="any" inputmode="decimal" required placeholder="例如 3.4"></label>
        <label>检查结果<select v-model="form.abnormal"><option :value="true">异常</option><option :value="false">正常</option></select></label>
        <label class="wide">{{ form.abnormal ? '异常描述' : '检查备注' }}<textarea v-model="form.description" :required="form.abnormal" maxlength="2000" rows="4" placeholder="描述发现的现象与位置"></textarea></label>
        <label class="wide upload-area">现场图片（可选）<input type="file" accept="image/png,image/jpeg,image/webp" :disabled="photoLoading || loading" @change="selectPhoto"></label>
        <img v-if="photo" class="inspection-photo wide" :src="photo" alt="所选巡检图片">
      </div>
      <div class="form-actions" :class="{'field-actions': fieldMode}"><RouterLink class="secondary-button" :to="'/equipment/' + code">取消</RouterLink><ElButton type="primary" native-type="submit" :loading="loading" :disabled="photoLoading || !form.point_id">提交巡检</ElButton></div>
    </form>
    <aside v-if="!fieldMode" class="panel-stack">
      <section class="card content-card">
        <h2>巡检对象</h2><div class="inset"><strong>{{ equipmentName(code) }}</strong><p class="muted">{{ selected?.component }} · {{ selected?.name }}</p></div>
        <h3 class="subhead">巡检前核对</h3>
        <ul class="check-list"><li>核对机组与测点</li><li>按 L/min 录入测值</li><li>记录异常现象，必要时补充照片</li></ul>
      </section>
      <section class="card content-card">
        <h2>最近测值</h2>
        <ul v-if="equipment.history.some(row => row.point_id === form.point_id)" class="parts-list">
          <li v-for="row in equipment.history.filter(row => row.point_id === form.point_id).slice(0, 2)" :key="row.id"><span>{{ row.measured_at.slice(11, 16) }}</span><strong>{{ row.value }} {{ selected?.unit }}</strong></li>
        </ul>
        <p v-else class="empty-state">当前测点暂无巡检记录。</p>
      </section>
    </aside>
  </div>
</template>
