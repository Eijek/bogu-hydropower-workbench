<script setup lang="ts">
defineProps<{name: string; size?: number}>()

const paths: Record<string, string> = {
  mark: 'M3 15c3-1 3-6 6-6s3 5 6 5 3-5 6-6M3 19c3-1 3-6 6-6s3 5 6 5 3-5 6-6',
  grid: 'M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z',
  plus: 'M12 5v14M5 12h14',
  tool: 'M13.8 4a5 5 0 0 0-5.2 6.4L4 15l-1 3 3 1 5.8-5.8A5 5 0 0 0 18 7l-2.5 2.5-3-3L15 4Z',
  list: 'M9 6h11M9 12h11M9 18h11M4 6h.1M4 12h.1M4 18h.1',
  camera: 'M3 6h18v14H3zM8 6l1.4-2h5.2L16 6M15 13a3 3 0 1 1-6 0 3 3 0 1 1 6 0Z',
  check: 'm5 12 4 4L19 6',
  drop: 'M12 3c2.6 4 5.5 6.6 5.5 10a5.5 5.5 0 1 1-11 0C6.5 9.6 9.4 7 12 3Z',
  warning: 'M12 3 2.8 19.5h18.4zM12 9v4m0 3v.5',
  file: 'M6 3.5h8l4 4v13H6zM14 3.5v4h4M9 12h6m-6 4h6',
  trend: 'M4 4v16h16M7 15l4-5 4 2 5-6',
  back: 'm14 6-6 6 6 6',
}
</script>

<template>
  <svg :width="size ?? 18" :height="size ?? 18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path :d="paths[name]"></path></svg>
</template>
