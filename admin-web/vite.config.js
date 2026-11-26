// Vite serves and builds the console; Vitest runs the unit tests with the same configuration.

import { defineConfig } from 'vitest/config';

export default defineConfig({
  server: {
    // The backend allows cross-origin requests from http://localhost:<any port>, so no proxy is needed.
    host: 'localhost',
    port: 5173,
  },
  preview: {
    host: 'localhost',
    port: 4173,
  },
  build: {
    target: 'es2022',
    // Leaflet is the largest dependency and is needed on several pages, so one bundle is fine.
    chunkSizeWarningLimit: 700,
  },
  test: {
    environment: 'jsdom',
    include: ['tests/**/*.test.js'],
    setupFiles: ['tests/setup.js'],
    restoreMocks: true,
    css: false,
  },
});
