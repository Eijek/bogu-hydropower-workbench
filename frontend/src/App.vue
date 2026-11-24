<script setup lang="ts">
import { computed } from 'vue'
import { useRoute } from 'vue-router'
import UiIcon from './components/UiIcon.vue'
import { equipmentName } from './api'

const route = useRoute()
const code = computed(() => String(route.params.code || 'HWM-01'))
const home = computed(() => '/equipment/' + encodeURIComponent(code.value))
const field = computed(() => ['fieldInspection', 'fieldRepair', 'fieldEntry'].includes(String(route.name)))
const back = computed(() => route.name === 'fieldRepair' ? home.value + '/field/inspection' : home.value)
const heading = computed(() => route.name === 'fieldInspection' ? '现场巡检' : '维修与复测')
const navigation = computed(() => [
  {label: '设备总览', icon: 'grid', to: home.value, active: route.name === 'equipment'},
  {label: '巡检上报', icon: 'plus', to: home.value + '/inspections/new', active: route.name === 'inspection'},
  {label: '缺陷与维修', icon: 'tool', to: home.value + '/current-defect', active: route.name === 'defect'},
  {label: '设备履历', icon: 'list', to: home.value + '/history', active: route.name === 'history'},
])
</script>

<template>
  <div class="shell" :class="{'field-shell': field}">
    <header v-if="!field" class="topbar card">
      <RouterLink class="brand" :to="home"><span class="brand-symbol"><UiIcon name="mark" :size="22" /></span>水电站智能维护工作台</RouterLink>
      <span class="demo-label">课题演示</span>
    </header>
    <header v-else class="field-header card">
      <RouterLink class="icon-button" :to="back" aria-label="返回"><UiIcon name="back" /></RouterLink>
      <strong>{{ heading }}</strong>
    </header>
    <aside v-if="!field" class="sidebar card">
      <nav aria-label="主导航">
        <p class="nav-group">设备与作业</p>
        <RouterLink v-for="item in navigation" :key="item.to" :to="item.to" :class="{active: item.active}" :aria-current="item.active ? 'page' : undefined">
          <UiIcon :name="item.icon" />{{ item.label }}
        </RouterLink>
        <p class="nav-group nav-divider">现场作业</p>
        <RouterLink :to="home + '/field/inspection'"><UiIcon name="camera" />现场巡检</RouterLink>
        <RouterLink :to="home + '/field/repair'"><UiIcon name="check" />维修与复测</RouterLink>
      </nav>
      <div class="nav-equipment"><strong>{{ equipmentName(code) }}</strong><small>演示机组</small></div>
    </aside>
    <main class="workspace"><RouterView :key="route.path" /></main>
  </div>
</template>
