import { defineConfig } from "vite";
import vue from "@vitejs/plugin-vue";
import tailwindcss from "@tailwindcss/vite";

// hx21-panel, router'da /panel/ altında statik servis edilir.
export default defineConfig({
  base: "/panel/",
  plugins: [vue(), tailwindcss()],
  build: {
    outDir: "dist",
    emptyOutDir: true,
    // Düşük kaynaklı router için küçük, tek-parça çıktı tercih edilir.
    chunkSizeWarningLimit: 900,
  },
  server: { port: 5178 },
});
