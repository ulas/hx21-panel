import { defineConfig } from 'vite';
import vue from '@vitejs/plugin-vue';

// Router'da /www/hx21/ altına kurulur → http://<router>/hx21/
export default defineConfig({
  base: '/hx21/',
  plugins: [vue()],
  build: {
    outDir: '../root/www/hx21',
    emptyOutDir: true,
    target: 'es2019',
    cssCodeSplit: true,
    reportCompressedSize: true,
    rollupOptions: {
      output: {
        // Sayfalar ayrı parçalara bölünür (GL/oui'deki sayfa başına paket fikri),
        // ama dosya adları hash'li → tarayıcı önbelleği çalışır, eval() yok.
        manualChunks: { vendor: ['vue', 'vue-router'] },
      },
    },
  },
  server: { port: 5178, proxy: { '/ubus': 'http://127.0.0.1:8080' } },
});
