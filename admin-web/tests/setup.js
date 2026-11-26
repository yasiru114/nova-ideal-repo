// Runs before every test file. Fills the few browser features jsdom does not implement and
// leaves a clean page behind each test.

import { afterEach, beforeEach, vi } from 'vitest';

import { closeAllOverlays } from '../src/views/components/modal.js';

// Unit tests must never talk to a real server (the demo backend is shared). A test that needs
// the network replaces this with mockBackend() from helpers.js.
beforeEach(() => {
  vi.stubGlobal('fetch', vi.fn(async (input) => {
    throw new Error(`A unit test tried to reach ${String(input)} without a fake backend.`);
  }));
});

// jsdom has no layout engine, so scrolling is a no-op.
window.scrollTo = () => {};
Element.prototype.scrollIntoView = () => {};

// jsdom does not create object URLs for blobs.
let objectUrlCounter = 0;
URL.createObjectURL = vi.fn(() => {
  objectUrlCounter += 1;
  return `blob:test/${objectUrlCounter}`;
});
URL.revokeObjectURL = vi.fn();

afterEach(() => {
  closeAllOverlays();
  document.body.replaceChildren();
  window.sessionStorage.clear();
  window.localStorage.clear();
  vi.useRealTimers();
  vi.unstubAllGlobals();
  URL.createObjectURL.mockClear();
  URL.revokeObjectURL.mockClear();
});
