<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { useRouter } from 'vue-router'
import { api, localTime, type Equipment, type Inspection } from '../api'
import { useReporting } from '../reporting'

const props = defineProps<{code: string}>()
const router = useRouter()
const reporting = useReporting()
const equipment = ref<Equipment>()
const error = ref('')
const loading = ref(false)
const photoLoading = ref(false)
const photo = ref<string | null>(null)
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
    await router.push(record.defect_id ? '/defects/' + record.defect_id : '/equipment/' + props.code)
  } catch (problem) {
    error.value = (problem as Error).message
  } finally {
    loading.value = false
  }
}
</script>

<template>
  <div class="crumb"><RouterLink :to="'/equipment/' + code">{{ code }}</RouterLink><span>/</span> 巡检上报</div>
  <header class="page-head"><div><h1>巡检上报</h1><p>保存测值与现场现象，异常时生成关联缺陷。</p></div></header>
  <ElAlert v-if="error" :title="error" type="error" :closable="false" />
  <p v-if="!equipment && !error" role="status">正在读取测点…</p>
  <form v-if="equipment" class="card content-card form-card" @submit.prevent="submit">
    <div class="section-head"><div><h2>测量记录</h2><p>时间使用北京时间。</p></div></div>
    <div class="fields">
      <label>机组<input :value="equipment.code + ' ' + equipment.name" readonly></label>
      <label>测点<select v-model.number="form.point_id" required><option v-for="point in equipment.points" :key="point.id" :value="point.id">{{ point.component }} · {{ point.name }}</option></select></label>
      <label>测量时间<input v-model="form.measured_at" type="datetime-local" required></label>
      <label>漏水量 (L/min)<input v-model.number="form.value" type="number" min="0" step="any" inputmode="decimal" required placeholder="例如 3.4"></label>
      <label>检查结果<select v-model="form.abnormal"><option :value="true">异常</option><option :value="false">正常</option></select></label>
      <label>现场图片（可选）<input type="file" accept="image/png,image/jpeg,image/webp" :disabled="photoLoading || loading" @change="selectPhoto"></label>
      <label class="wide">{{ form.abnormal ? '异常描述' : '检查备注' }}<textarea v-model="form.description" :required="form.abnormal" maxlength="2000" rows="4" placeholder="描述发现的现象与位置"></textarea></label>
      <img v-if="photo" class="inspection-photo wide" :src="photo" alt="所选巡检图片">
    </div>
    <div class="form-actions"><RouterLink :to="'/equipment/' + code">取消</RouterLink><ElButton type="primary" native-type="submit" :loading="loading" :disabled="photoLoading || !form.point_id">提交巡检</ElButton></div>
  </form>
</template>
