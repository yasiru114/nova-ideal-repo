import { describe, expect, it, vi } from 'vitest';

import { ApiError, ErrorKind, apiPath, createHttpClient, errorFromResponse, fileNameFromDisposition, toQueryString } from '../../src/core/http.js';
import { errorResponse, jsonResponse } from '../helpers.js';

const BASE = 'http://api.test';

function client(fetchImpl, overrides = {}) {
  const onUnauthorized = vi.fn();
  const http = createHttpClient({ baseUrl: BASE, getToken: () => 'secret-token', onUnauthorized, fetchImpl, ...overrides });
  return { http, onUnauthorized };
}

describe('errorFromResponse', () => {
  it.each([
    [400, ErrorKind.INVALID],
    [401, ErrorKind.UNAUTHORIZED],
    [403, ErrorKind.FORBIDDEN],
    [404, ErrorKind.NOT_FOUND],
    [409, ErrorKind.CONFLICT],
    [413, ErrorKind.TOO_LARGE],
    [429, ErrorKind.RATE_LIMITED],
    [500, ErrorKind.SERVER],
    [503, ErrorKind.SERVER],
    [418, ErrorKind.OTHER],
  ])('maps status %i to kind %s', (status, kind) => {
    const error = errorFromResponse(status, { message: 'Server says no' }, '/api/x');
    expect(error).toBeInstanceOf(ApiError);
    expect(error.kind).toBe(kind);
    expect(error.status).toBe(status);
    expect(error.message).toBe('Server says no');
    expect(error.path).toBe('/api/x');
  });

  it('keeps the field errors of a validation failure', () => {
    const error = errorFromResponse(400, { message: 'Validation failed', fieldErrors: { reason: 'must not be blank' } });
    expect(error.fieldErrors).toEqual({ reason: 'must not be blank' });
  });

  it('uses a readable fallback when the server sends no message', () => {
    expect(errorFromResponse(409, null).message).toMatch(/conflicts with the current state/);
    expect(errorFromResponse(500, undefined).message).toMatch(/server had a problem/i);
    expect(errorFromResponse(403, { message: '   ' }).message).toMatch(/permission/);
  });

  it('marks only network and server failures as worth retrying', () => {
    expect(errorFromResponse(500, null).retryable).toBe(true);
    expect(new ApiError({ kind: ErrorKind.NETWORK }).retryable).toBe(true);
    expect(errorFromResponse(400, null).retryable).toBe(false);
  });
});

describe('request building', () => {
  it('apiPath encodes inserted values', () => {
    expect(apiPath`/api/admin/drivers/${7}/documents/${'a/b c'}`).toBe('/api/admin/drivers/7/documents/a%2Fb%20c');
  });

  it('toQueryString leaves out empty values', () => {
    expect(toQueryString({ status: 'OPEN', kind: null, month: '', from: undefined, value: false })).toBe('?status=OPEN&value=false');
    expect(toQueryString({})).toBe('');
    expect(toQueryString(undefined)).toBe('');
  });

  it('reads file names from Content-Disposition', () => {
    expect(fileNameFromDisposition('attachment; filename="trips-2026-11.csv"')).toBe('trips-2026-11.csv');
    expect(fileNameFromDisposition("attachment; filename*=UTF-8''licence%20front.pdf")).toBe('licence front.pdf');
    expect(fileNameFromDisposition(null)).toBe('download');
    expect(fileNameFromDisposition('inline', 'report.csv')).toBe('report.csv');
  });
});

describe('createHttpClient', () => {
  it('sends the bearer token, JSON body and query string', async () => {
    const fetchImpl = vi.fn(async () => jsonResponse({ ok: true }));
    const { http } = client(fetchImpl);

    const result = await http.post('/api/admin/drivers/3/suspend', { reason: 'Late' }, { query: { notify: true } });

    expect(result).toEqual({ ok: true });
    const [url, init] = fetchImpl.mock.calls[0];
    expect(url).toBe('http://api.test/api/admin/drivers/3/suspend?notify=true');
    expect(init.method).toBe('POST');
    expect(init.headers.Authorization).toBe('Bearer secret-token');
    expect(init.headers['Content-Type']).toBe('application/json');
    expect(JSON.parse(init.body)).toEqual({ reason: 'Late' });
  });

  it('sends no body and no content type for a request without one', async () => {
    const fetchImpl = vi.fn(async () => jsonResponse({}));
    const { http } = client(fetchImpl);
    await http.post('/api/admin/drivers/3/approve');
    const [, init] = fetchImpl.mock.calls[0];
    expect(init.body).toBeUndefined();
    expect(init.headers['Content-Type']).toBeUndefined();
  });

  it('sends no token when the request is marked auth: false (sign-in)', async () => {
    const fetchImpl = vi.fn(async () => jsonResponse({}));
    const { http } = client(fetchImpl);
    await http.post('/api/auth/login', { identifier: 'a', password: 'b' }, { auth: false });
    expect(fetchImpl.mock.calls[0][1].headers.Authorization).toBeUndefined();
  });

  it('returns null for an empty answer', async () => {
    const { http } = client(vi.fn(async () => new Response(null, { status: 204 })));
    await expect(http.put('/api/notifications/1/read')).resolves.toBeNull();
  });

  it('treats a 401 as the end of the session', async () => {
    const { http, onUnauthorized } = client(vi.fn(async () => errorResponse(401, 'Unauthorized')));

    const error = await http.get('/api/admin/dashboard').catch((caught) => caught);

    expect(onUnauthorized).toHaveBeenCalledTimes(1);
    expect(error).toBeInstanceOf(ApiError);
    expect(error.kind).toBe(ErrorKind.UNAUTHORIZED);
    expect(error.sessionExpired).toBe(true);
    expect(error.message).toMatch(/session has expired/i);
  });

  it('repeats a request once when the token was replaced while it was on its way', async () => {
    let token = 'token-before-password-change';
    const fetchImpl = vi.fn(async (url, init) => {
      if (init.headers.Authorization === 'Bearer token-before-password-change') {
        // The password change finished in the meantime and stored a new token.
        token = 'token-after-password-change';
        return errorResponse(401, 'Unauthorized');
      }
      return jsonResponse({ drivers: 5 });
    });
    const { http, onUnauthorized } = client(fetchImpl, { getToken: () => token });

    await expect(http.get('/api/admin/dashboard', { query: { month: '2026-11' } })).resolves.toEqual({ drivers: 5 });

    expect(fetchImpl).toHaveBeenCalledTimes(2);
    expect(fetchImpl.mock.calls[1][0]).toBe('http://api.test/api/admin/dashboard?month=2026-11');
    expect(fetchImpl.mock.calls[1][1].headers.Authorization).toBe('Bearer token-after-password-change');
    expect(onUnauthorized).not.toHaveBeenCalled();
  });

  it('ends the session when the replaced token is refused as well', async () => {
    let token = 'token-1';
    const fetchImpl = vi.fn(async () => {
      token = `${token}+`;
      return errorResponse(401, 'Unauthorized');
    });
    const { http, onUnauthorized } = client(fetchImpl, { getToken: () => token });

    const error = await http.get('/api/admin/dashboard').catch((caught) => caught);

    expect(fetchImpl).toHaveBeenCalledTimes(2);
    expect(onUnauthorized).toHaveBeenCalledTimes(1);
    expect(error.sessionExpired).toBe(true);
  });

  it('does not end the session for a 401 on sign-in: that is a wrong password', async () => {
    const { http, onUnauthorized } = client(vi.fn(async () => errorResponse(401, 'Invalid email or password')));

    const error = await http.post('/api/auth/login', { identifier: 'a', password: 'b' }, { auth: false }).catch((caught) => caught);

    expect(onUnauthorized).not.toHaveBeenCalled();
    expect(error.kind).toBe(ErrorKind.UNAUTHORIZED);
    expect(error.sessionExpired).toBe(false);
    expect(error.message).toBe('Invalid email or password');
  });

  it('passes on the server message and field errors of a 400', async () => {
    const { http } = client(vi.fn(async () => errorResponse(400, 'Validation failed', { reason: 'must not be blank' })));
    const error = await http.post('/api/x', {}).catch((caught) => caught);
    expect(error.kind).toBe(ErrorKind.INVALID);
    expect(error.message).toBe('Validation failed');
    expect(error.fieldErrors).toEqual({ reason: 'must not be blank' });
  });

  it('reports a server that cannot be reached, naming its address', async () => {
    const { http, onUnauthorized } = client(vi.fn(async () => {
      throw new TypeError('Failed to fetch');
    }));
    const error = await http.get('/api/health').catch((caught) => caught);
    expect(error.kind).toBe(ErrorKind.NETWORK);
    expect(error.message).toBe('Cannot reach the NovaSys server at http://api.test.');
    expect(error.retryable).toBe(true);
    expect(onUnauthorized).not.toHaveBeenCalled();
  });

  it('gives up on a server that does not answer in time', async () => {
    const fetchImpl = vi.fn((url, init) => new Promise((resolve, reject) => {
      init.signal.addEventListener('abort', () => reject(new DOMException('Aborted', 'AbortError')));
    }));
    const { http } = client(fetchImpl, { timeoutMs: 10 });
    const error = await http.get('/api/slow').catch((caught) => caught);
    expect(error.kind).toBe(ErrorKind.NETWORK);
    expect(error.message).toMatch(/took too long/);
  });

  it('reports an answer that is not JSON as a server problem', async () => {
    const { http } = client(vi.fn(async () => new Response('<html>proxy error</html>', { status: 200 })));
    const error = await http.get('/api/x').catch((caught) => caught);
    expect(error.kind).toBe(ErrorKind.SERVER);
    expect(error.message).toMatch(/could not be read/);
  });

  it('still maps the status when an error body is not JSON', async () => {
    const { http } = client(vi.fn(async () => new Response('Bad Gateway', { status: 502 })));
    const error = await http.get('/api/x').catch((caught) => caught);
    expect(error.kind).toBe(ErrorKind.SERVER);
    expect(error.status).toBe(502);
  });

  it('downloads a protected file as a blob with its type and name', async () => {
    const fetchImpl = vi.fn(async () => new Response('a,b\n1,2\n', {
      status: 200,
      headers: { 'Content-Type': 'text/csv; charset=UTF-8', 'Content-Disposition': 'attachment; filename="trips.csv"' },
    }));
    const { http } = client(fetchImpl);

    const file = await http.getBlob('/api/admin/reports/TRIPS/export', { query: { from: '2026-11-01' } });

    expect(fetchImpl.mock.calls[0][1].headers.Authorization).toBe('Bearer secret-token');
    expect(file.contentType).toBe('text/csv');
    expect(file.fileName).toBe('trips.csv');
    expect(await file.blob.text()).toBe('a,b\n1,2\n');
  });
});
