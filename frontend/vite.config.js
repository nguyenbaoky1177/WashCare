import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

// Backend khi chạy `npm run dev`; đổi bằng biến môi trường API_TARGET nếu backend chạy cổng khác.
const api = process.env.API_TARGET ?? 'http://localhost:5080'

export default defineConfig({
  plugins: [react()],
  server: { proxy: { '/api': api, '/uploads': api } },
  build: { outDir: '../backend/wwwroot', emptyOutDir: true },
})
