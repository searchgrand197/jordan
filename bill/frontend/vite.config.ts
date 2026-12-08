import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import path from "path";

export default defineConfig({
  // Production lives at https://sejal.intvice.com/bill/
  base: process.env.VITE_BASE || "/bill/",
  plugins: [react()],
  resolve: {
    alias: { "@": path.resolve(__dirname, "./src") },
  },
  server: {
    port: 1008,
    host: true,
    proxy: {
      "/bill/api": {
        target: "http://localhost:8000",
        changeOrigin: true,
        rewrite: (p) => p.replace(/^\/bill/, ""),
      },
      "/api": { target: "http://localhost:8000", changeOrigin: true },
      "/media": { target: "http://localhost:8000", changeOrigin: true },
      "/whatsapp": { target: "http://localhost:8000", changeOrigin: true },
    },
  },
});
