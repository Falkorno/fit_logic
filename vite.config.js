import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

export default defineConfig({
  plugins: [react()],
  server: { host: '127.0.0.1', port: 43817, strictPort: true, allowedHosts: ['fitlogic.jamestd.co.uk', 'desktop-tlqdo0m.tail3f359d.ts.net'] },
  preview: { host: '127.0.0.1', port: 43817, strictPort: true, allowedHosts: ['fitlogic.jamestd.co.uk', 'desktop-tlqdo0m.tail3f359d.ts.net'] },
})
