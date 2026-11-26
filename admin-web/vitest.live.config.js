// Configuration of `npm run check:pages`: the application in jsdom against the RUNNING backend.
// Kept apart from the unit tests (vite.config.js), which never touch the network.

import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    environment: 'jsdom',
    include: ['tests/live/**/*.live.js'],
    css: false,
    // One line per page, so the output shows what was opened.
    reporters: ['verbose'],
    testTimeout: 30_000,
    hookTimeout: 30_000,
    // The steps share one signed-in session, so they run in the order they are written.
    sequence: { concurrent: false },
    fileParallelism: false,
  },
});
