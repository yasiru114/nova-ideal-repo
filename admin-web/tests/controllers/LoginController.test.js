import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { LoginController } from '../../src/controllers/LoginController.js';
import { session } from '../../src/core/session.js';
import { createToaster } from '../../src/views/components/toast.js';
import { ADMIN_USER, buttonByText, errorResponse, flush, mockBackend, submit, type } from '../helpers.js';

const LOGIN_OK = { token: 'jwt-admin', tokenType: 'Bearer', expiresInMinutes: 720, user: ADMIN_USER };

describe('LoginController', () => {
  let outlet;
  let router;
  let controller;

  function start() {
    controller = new LoginController({ router, outlet, toast: createToaster(), realtime: {}, params: {}, query: {} });
    controller.start();
    return controller;
  }

  function fillAndSubmit(email, password, { remember = false } = {}) {
    type(outlet.querySelector('input[name="identifier"]'), email);
    type(outlet.querySelector('input[name="password"]'), password);
    if (remember) {
      outlet.querySelector('input[name="remember"]').click();
    }
    submit(outlet.querySelector('form'));
  }

  beforeEach(() => {
    outlet = document.createElement('div');
    document.body.appendChild(outlet);
    router = { navigate: vi.fn() };
  });

  afterEach(() => {
    controller?.dispose();
    session.end();
    session.takeNotice();
  });

  it('shows a labelled email and password form and starts in the email field', async () => {
    mockBackend({ 'GET /api/health': { status: 'UP' } });
    start();
    await flush();

    const email = outlet.querySelector('input[name="identifier"]');
    const password = outlet.querySelector('input[name="password"]');
    expect(outlet.querySelector(`label[for="${email.id}"]`).textContent).toContain('Email address');
    expect(outlet.querySelector(`label[for="${password.id}"]`).textContent).toContain('Password');
    expect(password.type).toBe('password');
    expect(document.activeElement).toBe(email);
    expect(outlet.textContent).not.toContain('Cannot reach the server');
  });

  it('checks the fields before anything is sent', async () => {
    const backend = mockBackend({ 'GET /api/health': { status: 'UP' } });
    start();
    await flush();

    submit(outlet.querySelector('form'));
    expect(outlet.textContent).toContain('Enter your email address');
    expect(outlet.textContent).toContain('Enter your password');

    fillAndSubmit('not-an-email', 'Admin@123');
    expect(outlet.textContent).toContain('Enter a valid email address');
    expect(backend.calls.filter((call) => call.method === 'POST')).toHaveLength(0);
  });

  it('signs an administrator in and opens the overview', async () => {
    const backend = mockBackend({ 'GET /api/health': { status: 'UP' }, 'POST /api/auth/login': LOGIN_OK });
    start();
    await flush();

    fillAndSubmit('admin@novasys.lk', 'Admin@123');
    expect(buttonByText(outlet, 'Sign in').disabled).toBe(true);
    await flush();

    expect(backend.calls.at(-1).body).toEqual({ identifier: 'admin@novasys.lk', password: 'Admin@123' });
    expect(session.isSignedIn()).toBe(true);
    expect(window.sessionStorage.getItem('novasys.admin.session')).toContain('jwt-admin');
    expect(window.localStorage.getItem('novasys.admin.session')).toBeNull();
    expect(router.navigate).toHaveBeenCalledWith('/overview', { replace: true });
  });

  it('keeps the session on this computer only when asked to', async () => {
    mockBackend({ 'GET /api/health': { status: 'UP' }, 'POST /api/auth/login': LOGIN_OK });
    start();
    await flush();

    fillAndSubmit('admin@novasys.lk', 'Admin@123', { remember: true });
    await flush();

    expect(window.localStorage.getItem('novasys.admin.session')).toContain('jwt-admin');
    expect(window.sessionStorage.getItem('novasys.admin.session')).toBeNull();
  });

  it('returns to the page the administrator was on when the session expired', async () => {
    session.start({ token: 'jwt-old', user: ADMIN_USER });
    session.rememberReturnPath('/payments?tab=settlements');
    session.expire();
    mockBackend({ 'GET /api/health': { status: 'UP' }, 'POST /api/auth/login': LOGIN_OK });
    start();
    await flush();

    expect(outlet.textContent).toContain('Your session has expired');

    fillAndSubmit('admin@novasys.lk', 'Admin@123');
    await flush();
    expect(router.navigate).toHaveBeenCalledWith('/payments?tab=settlements', { replace: true });
  });

  it.each(['PARENT', 'DRIVER'])('turns a %s away and discards the token', async (role) => {
    mockBackend({ 'GET /api/health': { status: 'UP' }, 'POST /api/auth/login': { ...LOGIN_OK, token: 'jwt-other', user: { ...ADMIN_USER, role } } });
    start();
    await flush();

    fillAndSubmit('someone@novasys.lk', 'Whatever1');
    await flush();

    expect(outlet.querySelector('.form__error').textContent).toContain('This console is for NovaSys administrators only');
    expect(session.isSignedIn()).toBe(false);
    expect(window.sessionStorage.getItem('novasys.admin.session')).toBeNull();
    expect(window.localStorage.getItem('novasys.admin.session')).toBeNull();
    expect(router.navigate).not.toHaveBeenCalled();
    expect(outlet.querySelector('input[name="password"]').value).toBe('');
  });

  it('shows the server message for a wrong password and clears the password', async () => {
    mockBackend({ 'GET /api/health': { status: 'UP' }, 'POST /api/auth/login': () => errorResponse(401, 'Invalid email or password') });
    start();
    await flush();

    fillAndSubmit('admin@novasys.lk', 'wrong-password1');
    await flush();

    expect(outlet.querySelector('.form__error').textContent).toBe('Invalid email or password');
    expect(outlet.querySelector('input[name="password"]').value).toBe('');
    expect(outlet.textContent).not.toContain('Your session has expired');
    expect(buttonByText(outlet, 'Sign in').disabled).toBe(false);
  });

  it('shows the lock message after too many attempts', async () => {
    mockBackend({ 'GET /api/health': { status: 'UP' }, 'POST /api/auth/login': () => errorResponse(429, 'Too many failed attempts. Try again in 15 minutes.') });
    start();
    await flush();
    fillAndSubmit('admin@novasys.lk', 'wrong-password1');
    await flush();
    expect(outlet.querySelector('.form__error').textContent).toBe('Too many failed attempts. Try again in 15 minutes.');
  });

  it('says when the backend cannot be reached, shows its address, and retries', async () => {
    let up = false;
    const fetch = vi.fn(async () => {
      if (!up) {
        throw new TypeError('Failed to fetch');
      }
      return new Response(JSON.stringify({ status: 'UP' }), { status: 200 });
    });
    vi.stubGlobal('fetch', fetch);
    start();
    await flush();

    expect(outlet.textContent).toContain('Cannot reach the server');
    expect(outlet.querySelector('code').textContent).toBe('http://localhost:8085');

    up = true;
    buttonByText(outlet, 'Retry').click();
    await flush();
    expect(outlet.textContent).not.toContain('Cannot reach the server');
    expect(fetch).toHaveBeenCalledTimes(2);
  });

  it('keeps the typed password when the server disappears during sign-in', async () => {
    const fetch = vi.fn(async (url) => {
      if (String(url).endsWith('/api/health')) {
        return new Response(JSON.stringify({ status: 'UP' }), { status: 200 });
      }
      throw new TypeError('Failed to fetch');
    });
    vi.stubGlobal('fetch', fetch);
    start();
    await flush();

    fillAndSubmit('admin@novasys.lk', 'Admin@123');
    await flush();

    expect(outlet.textContent).toContain('Cannot reach the server');
    expect(outlet.querySelector('input[name="password"]').value).toBe('Admin@123');
  });

  it('shows an offline strip driven by the browser events and stops listening when left', async () => {
    const backend = mockBackend({ 'GET /api/health': { status: 'UP' } });
    start();
    await flush();
    const strip = outlet.querySelector('.offline-banner');
    expect(strip.hidden).toBe(true);

    window.dispatchEvent(new Event('offline'));
    expect(strip.hidden).toBe(false);
    expect(strip.textContent).toContain('You are offline');

    window.dispatchEvent(new Event('online'));
    await flush();
    expect(strip.hidden).toBe(true);
    expect(backend.calls).toHaveLength(2);

    controller.dispose();
    window.dispatchEvent(new Event('offline'));
    expect(strip.hidden).toBe(true);
  });
});
