// Session store: who is signed in, and their token.
//
// The token lives in sessionStorage (gone when the tab closes). Only when the administrator ticks
// "Keep me signed in" is it written to localStorage instead. The token is never logged.

const SESSION_KEY = 'novasys.admin.session';
const RETURN_PATH_KEY = 'novasys.admin.returnTo';

/** Used when the browser storage is unavailable (private mode, Node scripts, unit tests). */
export function createMemoryStorage() {
  const items = new Map();
  return {
    getItem: (key) => (items.has(key) ? items.get(key) : null),
    setItem: (key, value) => items.set(key, String(value)),
    removeItem: (key) => items.delete(key),
  };
}

function browserStorage(name) {
  try {
    const storage = globalThis[name];
    if (storage) {
      storage.getItem(SESSION_KEY);
      return storage;
    }
  } catch {
    // Storage can be blocked by browser settings; the session then lasts until the page reloads.
  }
  return createMemoryStorage();
}

function readJson(storage, key) {
  try {
    return JSON.parse(storage.getItem(key) ?? 'null');
  } catch {
    return null;
  }
}

export function createSession({ tabStorage, deviceStorage, now = () => Date.now() } = {}) {
  const tab = tabStorage ?? browserStorage('sessionStorage');
  const device = deviceStorage ?? browserStorage('localStorage');
  const listeners = new Set();
  let notice = null;
  // True while this page believes an administrator is signed in. It makes sure the end of a
  // session is announced exactly once, however many requests discover it.
  let active = false;

  function emit(type) {
    for (const listener of [...listeners]) {
      listener({ type });
    }
  }

  function clearStored() {
    tab.removeItem(SESSION_KEY);
    device.removeItem(SESSION_KEY);
  }

  function endBecauseExpired() {
    clearStored();
    notice = 'expired';
    if (active) {
      active = false;
      emit('expired');
    }
  }

  function read() {
    const stored = readJson(tab, SESSION_KEY) ?? readJson(device, SESSION_KEY);
    if (!stored || typeof stored.token !== 'string' || !stored.user) {
      return null;
    }
    if (stored.expiresAt && stored.expiresAt <= now()) {
      // The token has passed its lifetime, so the server would refuse it anyway.
      endBecauseExpired();
      return null;
    }
    return stored;
  }

  /**
   * The session the application works with. When the stored session has disappeared although
   * nobody signed out here (the browser's site data was cleared, for example), the session is
   * over: it ends like an expired one, so the administrator is told why the sign-in page is back.
   */
  function current() {
    const stored = read();
    if (!stored && active) {
      endBecauseExpired();
    }
    return stored;
  }

  active = read() !== null;

  return {
    /** Stores a new session after a successful sign-in. */
    start({ token, user, expiresInMinutes, remember = false }) {
      clearStored();
      const expiresAt = expiresInMinutes ? now() + expiresInMinutes * 60_000 : null;
      (remember ? device : tab).setItem(SESSION_KEY, JSON.stringify({ token, user, expiresAt }));
      active = true;
      emit('started');
    },

    /**
     * Replaces the token of the session in progress. The server issues a new token when the
     * password changes and refuses the old one from then on. The session stays in the storage it
     * was started in, so "Keep me signed in" keeps its meaning. Returns false when nobody is
     * signed in.
     */
    renew({ token, user, expiresInMinutes }) {
      const current = read();
      if (!current || typeof token !== 'string' || !token) {
        return false;
      }
      const storage = readJson(tab, SESSION_KEY) ? tab : device;
      const expiresAt = expiresInMinutes ? now() + expiresInMinutes * 60_000 : null;
      storage.setItem(SESSION_KEY, JSON.stringify({ token, user: user ?? current.user, expiresAt }));
      emit('renewed');
      return true;
    },

    /** The administrator chose Sign out. */
    end() {
      clearStored();
      tab.removeItem(RETURN_PATH_KEY);
      active = false;
      emit('signedOut');
    },

    /** The server answered 401: the token is no longer valid. */
    expire() {
      if (active) {
        endBecauseExpired();
      }
    },

    getToken: () => current()?.token ?? null,
    getUser: () => current()?.user ?? null,
    isSignedIn: () => current() !== null,

    /** One-off message for the sign-in page ("Your session has expired"). */
    takeNotice() {
      const value = notice;
      notice = null;
      return value;
    },

    /** Remembers the page the administrator was on, to return there after signing in again. */
    rememberReturnPath(path) {
      if (path && path !== '/login') {
        tab.setItem(RETURN_PATH_KEY, path);
      }
    },

    takeReturnPath() {
      const path = tab.getItem(RETURN_PATH_KEY);
      tab.removeItem(RETURN_PATH_KEY);
      return path;
    },

    /** Calls the listener with { type: 'started' | 'renewed' | 'signedOut' | 'expired' }. Returns an unsubscribe function. */
    subscribe(listener) {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },

    /**
     * With "Keep me signed in" the session is shared between tabs.
     * When another tab signs out, this tab must follow (as a sign-out, not as an expired session).
     */
    followOtherTabs(windowObject) {
      const onStorage = (event) => {
        if (event.key === SESSION_KEY && event.newValue === null && active && !read()) {
          active = false;
          emit('signedOut');
        }
      };
      windowObject.addEventListener('storage', onStorage);
      return () => windowObject.removeEventListener('storage', onStorage);
    },
  };
}

/** The session used by the running application. */
export const session = createSession();
