import { beforeEach, describe, expect, it, vi } from 'vitest';

import { createMemoryStorage, createSession } from '../../src/core/session.js';
import { ADMIN_USER } from '../helpers.js';

const SESSION_KEY = 'novasys.admin.session';

describe('session store', () => {
  let tabStorage;
  let deviceStorage;
  let clock;
  let session;
  let events;

  function open() {
    const created = createSession({ tabStorage, deviceStorage, now: () => clock });
    created.subscribe((event) => events.push(event.type));
    return created;
  }

  beforeEach(() => {
    tabStorage = createMemoryStorage();
    deviceStorage = createMemoryStorage();
    clock = 1_000_000;
    events = [];
    session = open();
  });

  it('starts signed out', () => {
    expect(session.isSignedIn()).toBe(false);
    expect(session.getToken()).toBeNull();
    expect(session.getUser()).toBeNull();
  });

  it('keeps the token in the tab storage by default', () => {
    session.start({ token: 'jwt-1', user: ADMIN_USER, expiresInMinutes: 60 });

    expect(tabStorage.getItem(SESSION_KEY)).toContain('jwt-1');
    expect(deviceStorage.getItem(SESSION_KEY)).toBeNull();
    expect(session.isSignedIn()).toBe(true);
    expect(session.getToken()).toBe('jwt-1');
    expect(session.getUser()).toEqual(ADMIN_USER);
    expect(events).toEqual(['started']);
  });

  it('uses the device storage only with "Keep me signed in"', () => {
    session.start({ token: 'jwt-2', user: ADMIN_USER, expiresInMinutes: 60, remember: true });

    expect(deviceStorage.getItem(SESSION_KEY)).toContain('jwt-2');
    expect(tabStorage.getItem(SESSION_KEY)).toBeNull();
    // A new page (another tab, or after closing the browser) finds the session again.
    expect(open().getToken()).toBe('jwt-2');
  });

  it('replaces the token in the tab storage when the session was started there', () => {
    session.start({ token: 'jwt-old', user: ADMIN_USER, expiresInMinutes: 60 });

    expect(session.renew({ token: 'jwt-new', user: { ...ADMIN_USER, fullName: 'Nadeesha A.' }, expiresInMinutes: 720 })).toBe(true);

    expect(session.getToken()).toBe('jwt-new');
    expect(session.getUser().fullName).toBe('Nadeesha A.');
    expect(tabStorage.getItem(SESSION_KEY)).toContain('jwt-new');
    expect(tabStorage.getItem(SESSION_KEY)).not.toContain('jwt-old');
    expect(deviceStorage.getItem(SESSION_KEY)).toBeNull();
    expect(events).toEqual(['started', 'renewed']);
    // The new token brings its own lifetime.
    clock += 61 * 60_000;
    expect(session.isSignedIn()).toBe(true);
  });

  it('replaces the token in the device storage when "Keep me signed in" was chosen', () => {
    session.start({ token: 'jwt-old', user: ADMIN_USER, expiresInMinutes: 60, remember: true });

    session.renew({ token: 'jwt-new', expiresInMinutes: 60 });

    expect(deviceStorage.getItem(SESSION_KEY)).toContain('jwt-new');
    expect(deviceStorage.getItem(SESSION_KEY)).not.toContain('jwt-old');
    expect(tabStorage.getItem(SESSION_KEY)).toBeNull();
    // Without a user in the answer the stored one is kept; another tab reads the new token.
    expect(session.getUser()).toEqual(ADMIN_USER);
    expect(open().getToken()).toBe('jwt-new');
  });

  it('does not renew a session that has ended, and never stores an empty token', () => {
    expect(session.renew({ token: 'jwt-new' })).toBe(false);
    expect(session.isSignedIn()).toBe(false);

    session.start({ token: 'jwt-old', user: ADMIN_USER });
    expect(session.renew({ token: undefined })).toBe(false);
    expect(session.getToken()).toBe('jwt-old');
    expect(events).toEqual(['started']);
  });

  it('removes the token from both storages on sign-out', () => {
    session.start({ token: 'jwt-3', user: ADMIN_USER, remember: true });
    session.rememberReturnPath('/payments');
    session.end();

    expect(deviceStorage.getItem(SESSION_KEY)).toBeNull();
    expect(tabStorage.getItem(SESSION_KEY)).toBeNull();
    expect(session.isSignedIn()).toBe(false);
    expect(session.takeReturnPath()).toBeNull();
    expect(session.takeNotice()).toBeNull();
    expect(events).toEqual(['started', 'signedOut']);
  });

  it('announces an expired session exactly once and leaves a notice for the sign-in page', () => {
    session.start({ token: 'jwt-4', user: ADMIN_USER });

    // Several requests can discover the 401 at the same moment.
    session.expire();
    session.expire();
    session.expire();

    expect(events).toEqual(['started', 'expired']);
    expect(session.isSignedIn()).toBe(false);
    expect(tabStorage.getItem(SESSION_KEY)).toBeNull();
    expect(session.takeNotice()).toBe('expired');
    expect(session.takeNotice()).toBeNull();
  });

  it('ignores expire() when nobody is signed in', () => {
    session.expire();
    expect(events).toEqual([]);
    expect(session.takeNotice()).toBeNull();
  });

  it('ends the session by itself when the token has passed its lifetime', () => {
    session.start({ token: 'jwt-5', user: ADMIN_USER, expiresInMinutes: 30 });
    clock += 29 * 60_000;
    expect(session.isSignedIn()).toBe(true);

    clock += 2 * 60_000;
    expect(session.getToken()).toBeNull();
    expect(events).toEqual(['started', 'expired']);
    expect(tabStorage.getItem(SESSION_KEY)).toBeNull();
    expect(session.takeNotice()).toBe('expired');
  });

  it('ends like an expired session when the stored token disappears without a sign-out', () => {
    session.start({ token: 'jwt-8', user: ADMIN_USER });
    // The browser's site data was cleared while the console was open.
    tabStorage.removeItem(SESSION_KEY);

    expect(session.isSignedIn()).toBe(false);
    expect(session.getToken()).toBeNull();
    expect(session.getUser()).toBeNull();

    // Announced once, with the notice the sign-in page shows.
    expect(events).toEqual(['started', 'expired']);
    expect(session.takeNotice()).toBe('expired');
    // A later 401 of a request that was already on its way changes nothing.
    session.expire();
    expect(events).toEqual(['started', 'expired']);
  });

  it('treats a stored session that was damaged in the same way', () => {
    session.start({ token: 'jwt-9', user: ADMIN_USER, remember: true });
    deviceStorage.setItem(SESSION_KEY, '{not json');

    expect(session.getToken()).toBeNull();
    expect(events).toEqual(['started', 'expired']);
    expect(deviceStorage.getItem(SESSION_KEY)).toBeNull();
  });

  it('ignores stored data that is not a session', () => {
    tabStorage.setItem(SESSION_KEY, '{not json');
    expect(open().isSignedIn()).toBe(false);
    tabStorage.setItem(SESSION_KEY, JSON.stringify({ token: 42 }));
    expect(open().isSignedIn()).toBe(false);
  });

  it('remembers the page to return to, once, and never the sign-in page', () => {
    session.rememberReturnPath('/login');
    expect(session.takeReturnPath()).toBeNull();

    session.rememberReturnPath('/drivers/3?tab=reviews');
    expect(session.takeReturnPath()).toBe('/drivers/3?tab=reviews');
    expect(session.takeReturnPath()).toBeNull();
  });

  it('stops calling a listener that unsubscribed', () => {
    const listener = vi.fn();
    const unsubscribe = session.subscribe(listener);
    unsubscribe();
    session.start({ token: 'jwt-6', user: ADMIN_USER });
    expect(listener).not.toHaveBeenCalled();
  });

  it('follows a sign-out made in another tab', () => {
    session.start({ token: 'jwt-7', user: ADMIN_USER, remember: true });
    const listeners = [];
    const fakeWindow = { addEventListener: (type, listener) => listeners.push(listener), removeEventListener: vi.fn() };
    const stop = session.followOtherTabs(fakeWindow);

    // Something unrelated changed in storage: nothing happens.
    listeners[0]({ key: 'other', newValue: null });
    expect(events).toEqual(['started']);

    // The other tab removed the shared session.
    deviceStorage.removeItem(SESSION_KEY);
    listeners[0]({ key: SESSION_KEY, newValue: null });
    listeners[0]({ key: SESSION_KEY, newValue: null });
    // It is a sign-out, not an expired session: no "Your session has expired" notice.
    expect(events).toEqual(['started', 'signedOut']);
    expect(session.isSignedIn()).toBe(false);
    expect(events).toEqual(['started', 'signedOut']);
    expect(session.takeNotice()).toBeNull();

    stop();
    expect(fakeWindow.removeEventListener).toHaveBeenCalledWith('storage', listeners[0]);
  });
});
