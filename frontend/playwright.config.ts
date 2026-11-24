import { defineConfig } from '@playwright/test'

export default defineConfig({
  testDir: './tests',
  use: {baseURL: process.env.HWM_TEST_URL || 'http://127.0.0.1:5174'},
  workers: 1,
  reporter: 'list',
})
