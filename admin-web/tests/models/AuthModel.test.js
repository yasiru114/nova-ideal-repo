import { afterEach, describe, expect, it, vi } from 'vitest';

import { ErrorKind } from '../../src/core/http.js';
import { session } from '../../src/core/session.js';
import { ADMIN_ONLY_MESSAGE, AuthModel, passwordProblem } from '../../src/models/AuthModel.js';
import { ADMIN_USER, errorResponse, mockBackend } from '../helpers.js';

const SESSION_KEY = 'novasys.admin.session';

afterEach(() => {
  session.end();
  session.takeNotice();
});

describe('AuthModel.signIn', () => {
  it('stores the session of an administrator in the tab storage', async () => {
    const backend = mockBackend({
      'POST /api/auth/login': { token: 'jwt-admin', tokenType: 'Bearer', expiresInMinutes: 720, user: ADMIN_USER },
    });

    const user = await AuthModel.signIn({ identifier: '  admin@novasys.lk ', password: 'Admin@123' });

    expect(user).toEqual(ADMIN_USER);
    expect(backend.calls[0].body).toEqual({ identifier: 'admin@novasys.lk', password: 'Admin@123' });
    expect(backend.calls[0].headers.Authorization).toBeUndefined();
    expect(session.isSignedIn()).toBe(true);
    expect(AuthModel.currentUser()).toEqual(ADMIN_USER);
    expect(window.sessionStorage.getItem(SESSION_KEY)).toContain('jwt-admin');
    expect(window.localStorage.getItem(SESSION_KEY)).toBeNull();
  });

  it('uses the device storage with "Keep me signed in"', async () => {
    mockBackend({ 'POST /api/auth/login': { token: 'jwt-admin', expiresInMinutes: 720, user: ADMIN_USER } });

    await AuthModel.signIn({ identifier: 'admin@novasys.lk', password: 'Admin@123', remember: true });

    expect(window.localStorage.getItem(SESSION_KEY)).toContain('jwt-admin');
    expect(window.sessionStorage.getItem(SESSION_KEY)).toBeNull();
  });

  it.each(['PARENT', 'DRIVER'])('refuses a %s account and throws its token away', async (role) => {
    mockBackend({
      'POST /api/auth/login': { token: 'jwt-not-admin', expiresInMinutes: 720, user: { ...ADMIN_USER, role } },
    });
    const events = vi.fn();
    const unsubscribe = session.subscribe(events);

    const error = await AuthModel.signIn({ identifier: 'someone@novasys.lk', password: 'Whatever1' }).catch((caught) => caught);

    expect(error.kind).toBe(ErrorKind.FORBIDDEN);
    expect(error.message).toBe(ADMIN_ONLY_MESSAGE);
    expect(error.message).toMatch(/administrators only/);
    expect(session.isSignedIn()).toBe(false);
    expect(events).not.toHaveBeenCalled();
    expect(window.sessionStorage.getItem(SESSION_KEY)).toBeNull();
    expect(window.localStorage.getItem(SESSION_KEY)).toBeNull();
    unsubscribe();
  });

  it('passes on a wrong password without ending any session', async () => {
    mockBackend({ 'POST /api/auth/login': () => errorResponse(401, 'Invalid email or password') });

    const error = await AuthModel.signIn({ identifier: 'admin@novasys.lk', password: 'nope' }).catch((caught) => caught);

    expect(error.kind).toBe(ErrorKind.UNAUTHORIZED);
    expect(error.sessionExpired).toBe(false);
    expect(error.message).toBe('Invalid email or password');
    expect(session.takeNotice()).toBeNull();
  });

  it('passes on the lock after too many attempts', async () => {
    mockBackend({ 'POST /api/auth/login': () => errorResponse(429, 'Too many failed attempts. Try again in 15 minutes.') });
    const error = await AuthModel.signIn({ identifier: 'admin@novasys.lk', password: 'nope' }).catch((caught) => caught);
    expect(error.kind).toBe(ErrorKind.RATE_LIMITED);
    expect(error.message).toMatch(/15 minutes/);
  });
});

describe('AuthModel with a session', () => {
  it('sends the bearer token and ends the session when the server refuses it', async () => {
    session.start({ token: 'jwt-old', user: ADMIN_USER });
    const backend = mockBackend({ 'GET /api/auth/me': () => errorResponse(401, 'Unauthorized') });
    const events = [];
    const unsubscribe = session.subscribe((event) => events.push(event.type));

    const error = await AuthModel.me().catch((caught) => caught);

    expect(backend.calls[0].headers.Authorization).toBe('Bearer jwt-old');
    expect(error.sessionExpired).toBe(true);
    expect(events).toEqual(['expired']);
    expect(session.isSignedIn()).toBe(false);
    expect(session.takeNotice()).toBe('expired');
    unsubscribe();
  });

  it('changes the password and replaces the token with the one the server issues', async () => {
    session.start({ token: 'jwt-admin', user: ADMIN_USER });
    const backend = mockBackend({
      'PUT /api/auth/password': { token: 'jwt-after-change', tokenType: 'Bearer', expiresInMinutes: 720, user: ADMIN_USER },
      'GET /api/auth/me': ADMIN_USER,
    });
    const events = [];
    const unsubscribe = session.subscribe((event) => events.push(event.type));

    await AuthModel.changePassword({ currentPassword: 'Admin@123', newPassword: 'Better@456' });

    expect(backend.calls[0].body).toEqual({ currentPassword: 'Admin@123', newPassword: 'Better@456' });
    expect(backend.calls[0].headers.Authorization).toBe('Bearer jwt-admin');
    // Still signed in, in the same storage, and the next request carries the new token.
    expect(events).toEqual(['renewed']);
    expect(session.isSignedIn()).toBe(true);
    expect(window.sessionStorage.getItem(SESSION_KEY)).toContain('jwt-after-change');
    expect(window.sessionStorage.getItem(SESSION_KEY)).not.toContain('jwt-admin"');
    expect(window.localStorage.getItem(SESSION_KEY)).toBeNull();
    await AuthModel.me();
    expect(backend.calls[1].headers.Authorization).toBe('Bearer jwt-after-change');
    unsubscribe();
  });

  it('keeps a "Keep me signed in" session in the device storage after a password change', async () => {
    session.start({ token: 'jwt-admin', user: ADMIN_USER, remember: true });
    mockBackend({ 'PUT /api/auth/password': { token: 'jwt-after-change', expiresInMinutes: 720, user: ADMIN_USER } });

    await AuthModel.changePassword({ currentPassword: 'Admin@123', newPassword: 'Better@456' });

    expect(window.localStorage.getItem(SESSION_KEY)).toContain('jwt-after-change');
    expect(window.sessionStorage.getItem(SESSION_KEY)).toBeNull();
  });

  it('leaves the session alone when the server refuses the current password', async () => {
    session.start({ token: 'jwt-admin', user: ADMIN_USER });
    mockBackend({ 'PUT /api/auth/password': () => errorResponse(400, 'Your current password is incorrect') });
    const events = vi.fn();
    const unsubscribe = session.subscribe(events);

    const error = await AuthModel.changePassword({ currentPassword: 'wrong', newPassword: 'Better@456' }).catch((caught) => caught);

    expect(error.kind).toBe(ErrorKind.INVALID);
    expect(error.message).toBe('Your current password is incorrect');
    expect(session.getToken()).toBe('jwt-admin');
    expect(events).not.toHaveBeenCalled();
    unsubscribe();
  });

  it('signOut clears the stored token', () => {
    session.start({ token: 'jwt-admin', user: ADMIN_USER, remember: true });
    AuthModel.signOut();
    expect(window.localStorage.getItem(SESSION_KEY)).toBeNull();
    expect(session.isSignedIn()).toBe(false);
  });

  it('serverIsUp reads the health endpoint without a token', async () => {
    session.start({ token: 'jwt-admin', user: ADMIN_USER });
    const backend = mockBackend({ 'GET /api/health': { status: 'UP' } });
    await expect(AuthModel.serverIsUp()).resolves.toBe(true);
    expect(backend.calls[0].headers.Authorization).toBeUndefined();
  });
});

describe('passwordProblem', () => {
  it('applies the server rule: 8 to 72 characters, a letter and a number', () => {
    expect(passwordProblem('short1')).toMatch(/8 to 72/);
    expect(passwordProblem('a'.repeat(72) + '1')).toMatch(/8 to 72/);
    expect(passwordProblem('onlyletters')).toMatch(/letter and one number/);
    expect(passwordProblem('1234567890')).toMatch(/letter and one number/);
    expect(passwordProblem('Better@456')).toBeNull();
  });
});
