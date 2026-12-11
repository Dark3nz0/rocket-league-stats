import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// The app calls the REST API directly (ADR 0004). In development /api is proxied to the backend.
export default defineConfig({
  plugins: [react()],
  server: {
    port: 5173,
    // DEV_TOKEN (optional, development only) lets the proxy add a read-only token so you do not paste it in the page each time.
    proxy: { "/api": { target: process.env.API_URL ?? "http://localhost:8080", headers: process.env.DEV_TOKEN ? { Authorization: `Bearer ${process.env.DEV_TOKEN}` } : undefined } },
  },
});
