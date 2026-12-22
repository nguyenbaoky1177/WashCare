import { defineConfig } from '@playwright/test'

// Chạy trên backend KIỂM THỬ (DB riêng) vì các bài test tạo dữ liệu thật: E2E_BASE=http://localhost:5090.
export default defineConfig({
  testDir: 'e2e',
  timeout: 60_000,
  workers: 1,
  reporter: [['list']],
  use: {
    baseURL: process.env.E2E_BASE ?? 'http://localhost:5090',
    channel: process.env.E2E_CHANNEL ?? 'msedge',
    locale: 'vi-VN',
    screenshot: 'only-on-failure',
  },
})
