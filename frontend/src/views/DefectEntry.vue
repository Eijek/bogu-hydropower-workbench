<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { api, type Equipment } from '../api'

const props = defineProps<{code: string; fieldMode?: boolean}>()
const router = useRouter()
const message = ref('')
const failed = ref(false)

onMounted(async () => {
  try {
    const equipment = await api<Equipment>('/equipment/' + encodeURIComponent(props.code))
    const outstanding = equipment.history.find(item => item.defect_id && item.status !== 'archived')
    const latest = outstanding ?? equipment.history.find(item => item.defect_id)
    if (latest?.defect_id) await router.replace('/defects/' + latest.defect_id + (props.fieldMode ? '/field' : ''))
    else message.value = '这台机组还没有缺陷记录。'
  } catch (error) {
    failed.value = true
    message.value = (error as Error).message
  }
})
</script>

<template>
  <section class="card content-card">
    <h1>{{ fieldMode ? '维修与复测' : '缺陷与维修' }}</h1>
    <p :role="failed ? 'alert' : 'status'">{{ message || '正在读取缺陷…' }}</p>
    <RouterLink v-if="message && !failed" :to="'/equipment/' + code + (fieldMode ? '/field/inspection' : '/inspections/new')">新建巡检</RouterLink>
  </section>
</template>
