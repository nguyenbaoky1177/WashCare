import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

export default defineConfig({
  plugins: [react()],
  server: { proxy: { '/api': 'http://localhost:5080', '/uploads': 'http://localhost:5080' } },
  build: { outDir: '../backend/wwwroot', emptyOutDir: true },
})
