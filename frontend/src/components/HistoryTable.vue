<script setup lang="ts">
import { statusLabel, timestamp, type Equipment } from '../api'

defineProps<{rows: Equipment['history']; points: Equipment['points']; compact?: boolean}>()
</script>

<template>
  <div v-if="rows.length" class="table-scroll">
    <table :aria-label="compact ? '最近记录' : '维修履历'">
      <thead><tr><th>巡检时间</th><th>测点 / 记录</th><th>原始值</th><th v-if="!compact">复测值</th><th>状态</th><th>操作</th></tr></thead>
      <tbody>
        <tr v-for="row in rows" :key="row.id">
          <td>{{ timestamp(row.measured_at) }}</td>
          <td>
            {{ row.description || points.find(p => p.id === row.point_id)?.name || '巡检记录' }}
            <small v-if="row.status === 'archived' && row.repair" class="block muted">复测 {{ row.repair.retest_value }} {{ points.find(p => p.id === row.point_id)?.unit }} · {{ row.repair.conclusion }}</small>
          </td>
          <td>{{ row.value }} {{ points.find(p => p.id === row.point_id)?.unit }}</td>
          <td v-if="!compact">{{ row.repair?.retest_value ?? '—' }}</td>
          <td><span class="status-pill" :data-status="row.status || 'normal'">{{ row.status ? statusLabel[row.status] : '正常' }}</span></td>
          <td><RouterLink v-if="row.defect_id" :to="'/defects/' + row.defect_id">{{ row.status === 'archived' ? '查看归档' : '查看记录' }}</RouterLink><span v-else>—</span></td>
        </tr>
      </tbody>
    </table>
  </div>
  <p v-else class="empty-state">暂无符合条件的记录。</p>
</template>
