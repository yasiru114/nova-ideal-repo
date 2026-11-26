// Helpers shared by the tests: a fake backend for fetch, and small DOM conveniences.

import { vi } from 'vitest';

/** The backend is configured to leave empty fields out of its JSON (Jackson non_null), so the fake does the same. */
const withoutNullFields = (key, value) => (value === null ? undefined : value);

/** A fetch Response with a JSON body, written the way the NovaSys backend writes it. */
export function jsonResponse(body, status = 200, headers = {}) {
  return new Response(body === undefined || body === null ? null : JSON.stringify(body, withoutNullFields), {
    status,
    headers: { 'Content-Type': 'application/json', ...headers },
  });
}

/** The error body the NovaSys backend sends. */
export function errorResponse(status, message, fieldErrors) {
  return jsonResponse({ timestamp: '2026-11-25T08:00:00Z', status, error: 'Error', message, path: '/api', fieldErrors }, status);
}

/**
 * Replaces global fetch with a fake backend.
 *
 * routes: { 'GET /api/admin/drivers': body | (request) => body | Response }
 * The key is "METHOD path" without the query string. A handler receives { url, method, query, body, headers }.
 * Unknown requests go to `fallback(request)` when given; otherwise (or when it returns nothing)
 * they answer 404, so a test never talks to a real server. A fallback that throws behaves like
 * a server that cannot be reached.
 * Returns { calls, fetch } where calls is the list of requests made.
 */
export function mockBackend(routes = {}, { fallback = null } = {}) {
  const calls = [];
  const fetch = vi.fn(async (input, init = {}) => {
    const url = new URL(String(input));
    const method = (init.method ?? 'GET').toUpperCase();
    const request = {
      url: String(input),
      method,
      path: url.pathname,
      query: Object.fromEntries(url.searchParams),
      body: init.body ? JSON.parse(init.body) : undefined,
      headers: init.headers ?? {},
    };
    calls.push(request);
    const key = `${method} ${url.pathname}`;
    const known = Object.hasOwn(routes, key);
    const handler = known ? routes[key] : fallback;
    const result = typeof handler === 'function' ? await handler(request) : handler;
    if (!known && (result === null || result === undefined)) {
      return errorResponse(404, `No fake route for ${key}`);
    }
    return result instanceof Response ? result : jsonResponse(result);
  });
  vi.stubGlobal('fetch', fetch);
  return { calls, fetch, routes };
}

/** One number of an encoded polyline: the sign in the lowest bit, then five bits per character. */
function encodeNumber(value) {
  let rest = value < 0 ? ~(value << 1) : value << 1;
  let text = '';
  while (rest >= 0x20) {
    text += String.fromCharCode((0x20 | (rest & 0x1f)) + 63);
    rest >>= 5;
  }
  return text + String.fromCharCode(rest + 63);
}

/**
 * Encodes [[latitude, longitude], ...] the way the backend encodes a road path (encoded
 * polyline, precision 5), so sample data can carry paths that are readable in the test.
 */
export function encodePolyline(points) {
  let previousLatitude = 0;
  let previousLongitude = 0;
  let text = '';
  for (const [latitude, longitude] of points) {
    const wholeLatitude = Math.round(latitude * 1e5);
    const wholeLongitude = Math.round(longitude * 1e5);
    text += encodeNumber(wholeLatitude - previousLatitude) + encodeNumber(wholeLongitude - previousLongitude);
    previousLatitude = wholeLatitude;
    previousLongitude = wholeLongitude;
  }
  return text;
}

/** Lets pending promise callbacks run. */
export async function flush(times = 5) {
  for (let index = 0; index < times; index += 1) {
    await new Promise((resolve) => setTimeout(resolve, 0));
  }
}

/** Finds a button (or link styled as one) by its visible text or aria-label. */
export function buttonByText(container, text) {
  return Array.from(container.querySelectorAll('button, a.btn')).find(
    (element) => element.textContent.trim() === text || element.getAttribute('aria-label') === text,
  );
}

/** Types into an input the way a user does (value plus the input event). */
export function type(input, value) {
  input.value = value;
  input.dispatchEvent(new Event(input.tagName === 'SELECT' ? 'change' : 'input', { bubbles: true }));
}

/** Submits a form element. */
export function submit(form) {
  form.dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }));
}

/** The open dialog on top, or undefined. */
export function topDialog() {
  const dialogs = document.querySelectorAll('[role="dialog"]');
  return dialogs[dialogs.length - 1];
}

export const ADMIN_USER = { id: 1, fullName: 'Nadeesha Admin', email: 'admin@novasys.lk', phone: '0110000000', role: 'ADMIN', status: 'ACTIVE' };
