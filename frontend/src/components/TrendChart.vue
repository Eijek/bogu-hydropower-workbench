<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { init, use, type EChartsType } from 'echarts/core'
import { LineChart, ScatterChart } from 'echarts/charts'
import { GridComponent, TooltipComponent, AriaComponent } from 'echarts/components'
import { CanvasRenderer } from 'echarts/renderers'

use([LineChart, ScatterChart, GridComponent, TooltipComponent, AriaComponent, CanvasRenderer])
const props = defineProps<{samples: {at: string; value: number; abnormal: boolean; retest?: boolean}[]; unit: string}>()
const target = ref<HTMLElement>()
const ordered = computed(() => [...props.samples].sort((a, b) => a.at.localeCompare(b.at)))
let chart: EChartsType | undefined
let observer: ResizeObserver | undefined

function draw() {
  chart?.setOption({
    aria: {enabled: true},
    animation: false,
    grid: {left: 52, right: 30, top: 30, bottom: 35},
    tooltip: {trigger: 'axis', valueFormatter: (value: unknown) => String(value) + ' ' + props.unit},
    xAxis: {
      type: 'category',
      data: ordered.value.map(row => row.at.slice(5, 16).replace('T', ' ')),
      axisLabel: {color: '#606982', hideOverlap: true},
      axisLine: {lineStyle: {color: '#dce3ee'}},
    },
    yAxis: {
      type: 'value', min: 0,
      axisLabel: {color: '#606982'}, splitLine: {lineStyle: {color: '#edf0f5'}},
    },
    series: [
      {name: '测值', type: 'line', data: ordered.value.map(row => row.value),
        showSymbol: true, symbolSize: 8, areaStyle: {color: '#79cfbd', opacity: 0.2}, lineStyle: {color: '#198b80', width: 3}, itemStyle: {color: '#198b80'}},
      {name: '异常', type: 'scatter', data: ordered.value.map(row => row.abnormal ? row.value : null),
        symbol: 'diamond', symbolSize: 15, itemStyle: {color: '#b27334'},
        label: {show: true, position: 'top', formatter: '异常', color: '#86490e', fontWeight: 600}},
      {name: '复测', type: 'scatter', data: ordered.value.map(row => row.retest ? row.value : null),
        symbol: 'circle', symbolSize: 13, itemStyle: {color: '#14795e'},
        label: {show: true, position: 'top', formatter: '复测', color: '#106147'}},
    ],
  })
}

onMounted(() => {
  if (!target.value) return
  chart = init(target.value)
  draw()
  observer = new ResizeObserver(() => chart?.resize())
  observer.observe(target.value)
})
watch([ordered, () => props.unit], draw)
onBeforeUnmount(() => { observer?.disconnect(); chart?.dispose() })
</script>

<template>
  <div role="img" aria-label="密封漏水量历史趋势"><div ref="target" class="chart"></div></div>
</template>
