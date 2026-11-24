import { defineStore } from 'pinia'

export const useReporting = defineStore('reporting', {
  state: () => ({ notice: '' }),
  actions: {
    takeNotice() {
      const notice = this.notice
      this.notice = ''
      return notice
    },
  },
})
