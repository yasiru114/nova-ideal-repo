// HTTP client. Every model talks to the backend through this module and nothing else does.
//
// It adds the bearer token, turns every failure into one ApiError shape, and reports a 401
// (outside sign-in) to the session so the application can return to the sign-in page.

import { API_BASE_URL } from '../config.js';
import { session } from './session.js';

export const ErrorKind = Object.freeze({
  NETWORK: 'network', // no answer at all: server down, offline, timeout
  UNAUTHORIZED: 'unauthorized', // 401
  FORBIDDEN: 'forbidden', // 403
  NOT_FOUND: 'notFound', // 404
  INVALID: 'invalid', // 400, may carry fieldErrors
  CONFLICT: 'conflict', // 409
  TOO_LARGE: 'tooLarge', // 413
  RATE_LIMITED: 'rateLimited', // 429
  SERVER: 'server', // 5xx or an answer that could not be read
  OTHER: 'other',
});

const KIND_BY_STATUS = {
  400: ErrorKind.INVALID,
  401: ErrorKind.UNAUTHORIZED,
  403: ErrorKind.FORBIDDEN,
  404: ErrorKind.NOT_FOUND,
  409: ErrorKind.CONFLICT,
  413: ErrorKind.TOO_LARGE,
  429: ErrorKind.RATE_LIMITED,
};

const FALLBACK_MESSAGE = {
  [ErrorKind.INVALID]: 'The request was not accepted. Check the values and try again.',
  [ErrorKind.UNAUTHORIZED]: 'Your session has expired. Please sign in again.',
  [ErrorKind.FORBIDDEN]: 'You do not have permission to do this.',
  [ErrorKind.NOT_FOUND]: 'This record could not be found. It may have been removed.',
  [ErrorKind.CONFLICT]: 'This conflicts with the current state of the record. Refresh and try again.',
  [ErrorKind.TOO_LARGE]: 'The file is too large.',
  [ErrorKind.RATE_LIMITED]: 'Too many attempts. Please wait a few minutes and try again.',
  [ErrorKind.SERVER]: 'The server had a problem. Please try again.',
  [ErrorKind.OTHER]: 'The request failed. Please try again.',
};

/** The one error type thrown by the HTTP client and therefore by every model. */
export class ApiError extends Error {
  constructor({ kind, status = 0, message, fieldErrors = null, path = '', sessionExpired = false }) {
    super(message || FALLBACK_MESSAGE[kind] || FALLBACK_MESSAGE[ErrorKind.OTHER]);
    this.name = 'ApiError';
    this.kind = kind;
    this.status = status;
    this.fieldErrors = fieldErrors;
    this.path = path;
    // True when the token was refused. The application is already returning to sign-in,
    // so pages should not show their own error for it.
    this.sessionExpired = sessionExpired;
  }

  /** True when retrying later could succeed (server down, offline, 5xx). */
  get retryable() {
    return this.kind === ErrorKind.NETWORK || this.kind === ErrorKind.SERVER;
  }
}

/** Builds an ApiError from a failed response and its (already parsed) JSON body. */
export function errorFromResponse(status, body, path = '') {
  const kind = KIND_BY_STATUS[status] ?? (status >= 500 ? ErrorKind.SERVER : ErrorKind.OTHER);
  const message = body && typeof body.message === 'string' && body.message.trim() ? body.message : null;
  const fieldErrors = body && body.fieldErrors && typeof body.fieldErrors === 'object' ? body.fieldErrors : null;
  return new ApiError({ kind, status, message, fieldErrors, path });
}

/** /api/admin/drivers/${id} with every inserted value URL-encoded. */
export function apiPath(strings, ...values) {
  return strings.reduce(
    (result, text, index) => result + text + (index < values.length ? encodeURIComponent(String(values[index])) : ''),
    '',
  );
}

/** { status: 'OPEN', kind: null } -> "?status=OPEN". Empty values are left out. */
export function toQueryString(query) {
  const params = new URLSearchParams();
  for (const [key, value] of Object.entries(query ?? {})) {
    if (value !== null && value !== undefined && value !== '') {
      params.append(key, String(value));
    }
  }
  const text = params.toString();
  return text ? `?${text}` : '';
}

/** Reads the file name from a Content-Disposition header. */
export function fileNameFromDisposition(header, fallback = 'download') {
  if (!header) {
    return fallback;
  }
  const encoded = /filename\*\s*=\s*UTF-8''([^;]+)/i.exec(header);
  if (encoded) {
    try {
      return decodeURIComponent(encoded[1].trim());
    } catch {
      // Fall through to the plain form.
    }
  }
  const plain = /filename\s*=\s*"?([^";]+)"?/i.exec(header);
  return plain && !plain[1].startsWith('=?') ? plain[1].trim() : fallback;
}

async function readJsonBody(response) {
  try {
    const text = await response.text();
    return text ? JSON.parse(text) : null;
  } catch {
    return undefined;
  }
}

export function createHttpClient({ baseUrl, getToken, onUnauthorized, fetchImpl, timeoutMs = 20_000 }) {
  async function send(method, path, options = {}) {
    const { query, body, auth = true, expect = 'json', repeated = false } = options;
    const headers = { Accept: expect === 'json' ? 'application/json' : '*/*' };
    if (body !== undefined) {
      headers['Content-Type'] = 'application/json';
    }
    const token = auth ? getToken() : null;
    if (token) {
      headers.Authorization = `Bearer ${token}`;
    }

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    let response;
    try {
      const doFetch = fetchImpl ?? globalThis.fetch;
      response = await doFetch(`${baseUrl}${path}${toQueryString(query)}`, {
        method,
        headers,
        body: body === undefined ? undefined : JSON.stringify(body),
        signal: controller.signal,
      });
    } catch {
      const message = controller.signal.aborted
        ? `The NovaSys server at ${baseUrl} took too long to answer.`
        : `Cannot reach the NovaSys server at ${baseUrl}.`;
      throw new ApiError({ kind: ErrorKind.NETWORK, message, path });
    } finally {
      clearTimeout(timer);
    }

    if (!response.ok) {
      if (response.status === 401 && auth) {
        // A password change replaces the token. A request that left with the old one is repeated
        // once with the new one: its 401 says nothing about the session.
        const newerToken = getToken();
        if (!repeated && newerToken && newerToken !== token) {
          return send(method, path, { ...options, repeated: true });
        }
        // Any other 401 outside sign-in means the token was refused: the session is over.
        onUnauthorized?.();
        throw new ApiError({ kind: ErrorKind.UNAUTHORIZED, status: 401, path, sessionExpired: true });
      }
      throw errorFromResponse(response.status, await readJsonBody(response), path);
    }

    if (expect === 'blob') {
      return {
        blob: await response.blob(),
        contentType: (response.headers.get('Content-Type') ?? '').split(';')[0].trim().toLowerCase(),
        fileName: fileNameFromDisposition(response.headers.get('Content-Disposition')),
      };
    }
    const data = await readJsonBody(response);
    if (data === undefined) {
      throw new ApiError({ kind: ErrorKind.SERVER, status: response.status, message: 'The server sent an answer that could not be read.', path });
    }
    return data;
  }

  return {
    baseUrl,
    get: (path, options) => send('GET', path, options),
    post: (path, body, options) => send('POST', path, { ...options, body: body ?? undefined }),
    put: (path, body, options) => send('PUT', path, { ...options, body: body ?? undefined }),
    /** Downloads a protected file. Returns { blob, contentType, fileName }. */
    getBlob: (path, options) => send('GET', path, { ...options, expect: 'blob' }),
  };
}

/** The client used by the models of the running application. */
export const http = createHttpClient({
  baseUrl: API_BASE_URL,
  getToken: () => session.getToken(),
  onUnauthorized: () => session.expire(),
});
