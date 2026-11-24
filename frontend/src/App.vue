<script setup lang="ts">
import { computed } from 'vue'
import { useRoute } from 'vue-router'

const route = useRoute()
const home = computed(() => '/equipment/' + (route.params.code || 'HWM-01'))
</script>

<template>
  <div class="shell">
    <aside class="sidebar">
      <RouterLink class="brand" :to="home"><span class="brand-symbol" aria-hidden="true">≈</span><span>HWM<small>水轮机维修台</small></span></RouterLink>
      <nav aria-label="主导航">
        <RouterLink :to="home" :class="{active: route.name === 'equipment'}"><span aria-hidden="true">◫</span>设备与履历</RouterLink>
        <RouterLink :to="home + '/inspections/new'" :class="{active: route.name === 'inspection'}"><span aria-hidden="true">⊕</span>巡检上报</RouterLink>
      </nav>
      <span class="sidebar-note"><span aria-hidden="true">●</span> 课题演示数据</span>
    </aside>
    <main class="workspace">
      <RouterView :key="route.path" />
    </main>
  </div>
</template>
