// Application configuration. The only setting is the address of the NovaSys backend.

const DEFAULT_API_BASE_URL = 'http://localhost:8085';

function readConfiguredBaseUrl() {
  // Vite replaces import.meta.env when it serves or builds the app.
  // Plain Node (npm run check:api) has no such object, so fall back to the process environment.
  const viteEnv = import.meta.env;
  if (viteEnv) {
    return viteEnv.VITE_API_BASE_URL;
  }
  return globalThis.process?.env?.VITE_API_BASE_URL;
}

export function normaliseBaseUrl(value) {
  const text = String(value ?? '').trim();
  return (text || DEFAULT_API_BASE_URL).replace(/\/+$/, '');
}

/** http://host:8085 -> ws://host:8085/ws (and https -> wss). */
export function toWebSocketUrl(baseUrl) {
  return `${baseUrl.replace(/^http/i, 'ws')}/ws`;
}

export const API_BASE_URL = normaliseBaseUrl(readConfiguredBaseUrl());
export const WEBSOCKET_URL = toWebSocketUrl(API_BASE_URL);

/** Business time zone of the service. Every date on screen is shown in this zone. */
export const TIME_ZONE = 'Asia/Colombo';
