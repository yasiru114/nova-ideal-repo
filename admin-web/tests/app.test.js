// The whole application in jsdom with a fake backend: sign-in, the shell, unknown addresses,
// an expired session, sign-out and unexpected errors.
// The STOMP client is replaced so that no WebSocket is ever opened to a real server.

import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { startApp } from '../src/app.js';
import { ApiError, ErrorKind } from '../src/core/http.js';
import { session } from '../src/core/session.js';
import { matchRoute, routeHref } from '../src/core/router.js';
import { guardRoute, navigation, notFoundRoute, notificationLink, routes } from '../src/routes.js';
import { ADMIN_USER, buttonByText, errorResponse, flush, mockBackend, submit, topDialog, type } from './helpers.js';

const stomp = vi.hoisted(() => ({ clients: [] }));

vi.mock('@stomp/stompjs', () => ({
  Client: class FakeStompClient {
    constructor(config) {
      this.config = config;
      this.connected = false;
      this.activate = vi.fn();
      this.deactivate = vi.fn();
      this.subscribe = vi.fn(() => ({ unsubscribe: vi.fn() }));
      stomp.clients.push(this);
    }
  },
}));

const SESSION_KEY = 'novasys.admin.session';
const LOGIN_OK = { token: 'jwt-admin', tokenType: 'Bearer', expiresInMinutes: 720, user: ADMIN_USER };

const DASHBOARD = {
  parents: 4,
  students: 6,
  drivers: 5,
  driversApproved: 3,
  suspendedDrivers: 0,
  vehicles: 5,
  activeAssignments: 6,
  tripsToday: 4,
  tripsInProgress: 0,
  tripsCompletedToday: 0,
  studentsOnBoard: 0,
  absentToday: 0,
  collectedThisMonth: 39600,
  outstanding: 7920,
  overdueInvoices: 1,
  activeSos: 0,
  pendingVerifications: 2,
  openTickets: 0,
  tripsLast7Days: [{ date: '2026-11-24', completed: 3, total: 4 }],
  attention: [{ kind: 'VERIFICATION', title: '2 drivers are waiting for verification', detail: 'Review their documents', link: 'verification' }],
};

function fakeBackend(overrides = {}) {
  return mockBackend({
    'GET /api/health': { status: 'UP' },
    'POST /api/auth/login': LOGIN_OK,
    'GET /api/auth/me': ADMIN_USER,
    'GET /api/admin/dashboard': DASHBOARD,
    'GET /api/admin/drivers': [],
    'GET /api/notifications/unread-count': { count: 2 },
    'GET /api/admin/activity': [],
    ...overrides,
  });
}

describe('the application', () => {
  let root;
  let app;

  async function open(hash) {
    window.location.hash = hash;
    await flush();
    app = startApp({ root });
    await flush();
  }

  function signInAsAdmin() {
    session.start({ token: 'jwt-admin', user: ADMIN_USER, expiresInMinutes: 720 });
  }

  async function fillSignIn(email = 'admin@novasys.lk', password = 'Admin@123') {
    type(root.querySelector('input[name="identifier"]'), email);
    type(root.querySelector('input[name="password"]'), password);
    submit(root.querySelector('form'));
    await flush();
  }

  const sidebar = () => root.querySelector('nav[aria-label="Main"]');
  const heading = () => root.querySelector('h1')?.textContent;

  beforeEach(() => {
    stomp.clients.length = 0;
    root = document.createElement('div');
    root.id = 'app';
    document.body.appendChild(root);
  });

  afterEach(async () => {
    app?.stop();
    app = null;
    session.end();
    session.takeNotice();
    window.location.hash = '';
    await flush();
  });

  it('sends a visitor to sign-in and, after signing in, back to the page that was asked for', async () => {
    const backend = fakeBackend();
    await open('#/activity');

    expect(window.location.hash).toBe('#/login');
    expect(heading()).toBe('Sign in to the admin console');
    expect(sidebar()).toBeNull();
    expect(stomp.clients).toHaveLength(0);
    expect(backend.calls.every((call) => call.path === '/api/health')).toBe(true);

    await fillSignIn();

    expect(window.location.hash).toBe('#/activity');
    expect(sidebar()).not.toBeNull();
    expect(heading()).toBe('Activity log');
    expect(document.title).toBe('Activity log - NovaSys Admin');
    expect(sidebar().querySelector('[aria-current="page"]').textContent).toContain('Activity log');
    expect(window.sessionStorage.getItem(SESSION_KEY)).toContain('jwt-admin');
    // The live connection starts at sign-in, with the token in the CONNECT headers only.
    expect(stomp.clients).toHaveLength(1);
    expect(stomp.clients[0].activate).toHaveBeenCalledTimes(1);
    expect(stomp.clients[0].config.brokerURL).toBe('ws://localhost:8085/ws');
    expect(stomp.clients[0].config.brokerURL).not.toContain('jwt-admin');
  });

  it('opens the overview for a signed-in administrator, with badges and the unread count', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('');

    expect(window.location.hash).toBe('#/overview');
    expect(heading()).toContain('Nadeesha');
    expect(root.querySelector('.topbar__title').textContent).toBe('Overview');

    const verification = Array.from(sidebar().querySelectorAll('a')).find((link) => link.getAttribute('href') === '#/verification');
    expect(verification.querySelector('.nav__badge').hidden).toBe(false);
    expect(verification.querySelector('.nav__badge').textContent).toBe('2 drivers waiting for verification');
    const live = Array.from(sidebar().querySelectorAll('a')).find((link) => link.getAttribute('href') === '#/live');
    expect(live.querySelector('.nav__badge').hidden).toBe(true);

    expect(root.querySelector('.bell').getAttribute('aria-label')).toBe('Notifications, 2 unread');
    expect(root.querySelector('.connection').textContent).toBe('Live updates: Connecting…');
    expect(root.querySelector('.account__button').textContent).toContain('Nadeesha Admin');
  });

  it('lists every page of the brief in the sidebar, in order', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('#/overview');

    expect(Array.from(sidebar().querySelectorAll('a')).map((link) => link.textContent.replace(/\d.*$/, '').trim())).toEqual([
      'Overview',
      'Live trips',
      'Students',
      'Parents',
      'Drivers and vehicles',
      'Verification',
      'Routes and schools',
      'Assignments',
      'Payments',
      'Support desk',
      'Reports',
      'Send notification',
      'Activity log',
    ]);
    for (const item of navigation.flatMap((section) => section.items)) {
      expect(routes.some((route) => route.path === item.path && route.page === item.page)).toBe(true);
    }
  });

  it('shows the 404 page for an unknown address, inside the shell when signed in', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('#/no/such/page?x=<b>1</b>');

    expect(heading()).toBe('Page not found');
    expect(root.textContent).toContain('Error 404');
    // The address is shown as text, exactly as the browser reports it (it encodes < and >).
    expect(root.querySelector('.full-state__address').textContent).toBe('/no/such/page?x=%3Cb%3E1%3C/b%3E');
    expect(root.querySelector('.full-state b')).toBeNull();
    expect(sidebar()).not.toBeNull();
    expect(root.querySelector('.full-state a').getAttribute('href')).toBe('#/overview');
    expect(document.title).toBe('Page not found - NovaSys Admin');
  });

  it('shows the 404 page to a visitor too, with a way to sign in', async () => {
    fakeBackend();
    await open('#/no/such/page');

    expect(heading()).toBe('Page not found');
    expect(sidebar()).toBeNull();
    expect(root.querySelector('.full-state a').getAttribute('href')).toBe('#/login');
  });

  it('has an access-denied page', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('#/access-denied');
    expect(heading()).toBe('Access denied');
    expect(root.textContent).toContain('Error 403');
  });

  it('returns to sign-in with a notice when the server answers 401, then back to the same page', async () => {
    signInAsAdmin();
    let tokenAccepted = false;
    const backend = fakeBackend({
      'GET /api/admin/activity': () => (tokenAccepted ? [] : errorResponse(401, 'Unauthorized')),
    });
    await open('#/activity');

    expect(window.location.hash).toBe('#/login');
    expect(root.textContent).toContain('Your session has expired');
    expect(sidebar()).toBeNull();
    expect(window.sessionStorage.getItem(SESSION_KEY)).toBeNull();
    expect(session.isSignedIn()).toBe(false);
    expect(stomp.clients[0].deactivate).toHaveBeenCalledTimes(1);
    // No error toast or dialog is left over from the page that was open.
    expect(document.querySelector('[role="dialog"]')).toBeNull();
    expect(document.querySelector('.toast')).toBeNull();

    tokenAccepted = true;
    await fillSignIn();

    expect(window.location.hash).toBe('#/activity');
    expect(heading()).toBe('Activity log');
    expect(backend.calls.filter((call) => call.path === '/api/auth/login')).toHaveLength(1);
  });

  it('returns to sign-in with the same notice when the stored token is gone and another page is opened', async () => {
    signInAsAdmin();
    const backend = fakeBackend();
    await open('#/overview');
    // A dialog and a toast are open when it happens.
    root.querySelector('.account__button').click();
    buttonByText(root, 'Change password').click();
    expect(topDialog()).not.toBeNull();

    // The browser's site data is cleared; then a link in the sidebar is followed. No request is needed to notice.
    window.sessionStorage.removeItem(SESSION_KEY);
    const requestsBefore = backend.calls.length;
    window.location.hash = '#/activity';
    await flush();

    expect(window.location.hash).toBe('#/login');
    expect(heading()).toBe('Sign in to the admin console');
    expect(root.textContent).toContain('Your session has expired');
    expect(sidebar()).toBeNull();
    expect(document.querySelector('[role="dialog"]')).toBeNull();
    expect(document.querySelector('.toast')).toBeNull();
    expect(stomp.clients[0].deactivate).toHaveBeenCalledTimes(1);
    expect(backend.calls.slice(requestsBefore).every((call) => call.path === '/api/health')).toBe(true);

    // Signing in again opens the page that was asked for.
    await fillSignIn();
    expect(window.location.hash).toBe('#/activity');
    expect(heading()).toBe('Activity log');
  });

  it('signs out: clears the token, closes the live connection and says so', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('#/overview');

    root.querySelector('.account__button').click();
    buttonByText(root, 'Sign out').click();
    await flush();

    expect(window.location.hash).toBe('#/login');
    expect(heading()).toBe('Sign in to the admin console');
    expect(window.sessionStorage.getItem(SESSION_KEY)).toBeNull();
    expect(window.localStorage.getItem(SESSION_KEY)).toBeNull();
    expect(stomp.clients[0].deactivate).toHaveBeenCalledTimes(1);
    expect(document.querySelector('.toasts').textContent).toContain('You have signed out.');
    expect(root.textContent).not.toContain('Your session has expired');
  });

  describe('changing the password', () => {
    async function submitPasswordDialog(currentPassword, newPassword) {
      root.querySelector('.account__button').click();
      buttonByText(root, 'Change password').click();
      const dialog = topDialog();
      type(dialog.querySelector('input[name="currentPassword"]'), currentPassword);
      type(dialog.querySelector('input[name="newPassword"]'), newPassword);
      type(dialog.querySelector('input[name="confirmPassword"]'), newPassword);
      submit(dialog.querySelector('form'));
      await flush();
      return dialog;
    }

    it('keeps the administrator signed in with the new token and reopens the live connection with it', async () => {
      signInAsAdmin();
      const backend = fakeBackend({ 'PUT /api/auth/password': { ...LOGIN_OK, token: 'jwt-after-change' } });
      await open('#/overview');
      const [firstConnection] = stomp.clients;
      firstConnection.connected = true;
      firstConnection.config.onConnect();
      expect(root.querySelector('.connection').textContent).toBe('Live updates: Live');

      await submitPasswordDialog('Admin@123', 'Better@456');

      // Still on the page, signed in, with the new token in the same storage.
      expect(document.querySelector('[role="dialog"]')).toBeNull();
      expect(window.location.hash).toBe('#/overview');
      expect(sidebar()).not.toBeNull();
      expect(window.sessionStorage.getItem(SESSION_KEY)).toContain('jwt-after-change');
      expect(window.localStorage.getItem(SESSION_KEY)).toBeNull();
      expect(document.querySelector('.toasts').textContent).toContain('Your password has been changed');
      expect(root.textContent).not.toContain('Your session has expired');

      // The live connection is replaced by one that signs in with the new token ...
      expect(stomp.clients).toHaveLength(2);
      expect(firstConnection.deactivate).toHaveBeenCalledTimes(1);
      const secondConnection = stomp.clients[1];
      expect(secondConnection.activate).toHaveBeenCalledTimes(1);
      secondConnection.config.beforeConnect();
      expect(secondConnection.connectHeaders).toEqual({ Authorization: 'Bearer jwt-after-change' });
      // ... and the shell's subscriptions move to it.
      secondConnection.connected = true;
      secondConnection.config.onConnect();
      expect(secondConnection.subscribe.mock.calls.map(([destination]) => destination)).toEqual(
        expect.arrayContaining(['/topic/admin/live', '/user/queue/notifications']),
      );

      expect(root.querySelector('.connection').textContent).toBe('Live updates: Live');

      // The shell reloads its counters after the reconnect; requests now carry the new token.
      await flush();
      const later = backend.calls.slice(backend.calls.findIndex((call) => call.path === '/api/auth/password') + 1);
      expect(later.length).toBeGreaterThan(0);
      expect(later.every((call) => call.headers.Authorization === 'Bearer jwt-after-change')).toBe(true);
    });

    it('gives the focus back to the account button when the dialog closes, because the menu item is hidden by then', async () => {
      signInAsAdmin();
      fakeBackend();
      await open('#/overview');
      const accountButton = root.querySelector('.account__button');
      accountButton.click();
      const item = buttonByText(root, 'Change password');
      item.focus();
      item.click();

      expect(topDialog()).toBeDefined();
      expect(root.querySelector('.account__menu').hidden).toBe(true);
      expect(accountButton.getAttribute('aria-expanded')).toBe('false');

      document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true, cancelable: true }));

      expect(document.querySelector('[role="dialog"]')).toBeNull();
      expect(document.activeElement).toBe(accountButton);
    });

    it('shows the server\'s message for a wrong current password and changes nothing', async () => {
      signInAsAdmin();
      fakeBackend({ 'PUT /api/auth/password': () => errorResponse(400, 'Your current password is incorrect') });
      await open('#/overview');

      const dialog = await submitPasswordDialog('Wrong@123', 'Better@456');

      expect(topDialog()).toBe(dialog);
      expect(dialog.querySelector('[role="alert"]').textContent).toContain('Your current password is incorrect');
      expect(window.sessionStorage.getItem(SESSION_KEY)).toContain('jwt-admin');
      expect(stomp.clients).toHaveLength(1);
      expect(stomp.clients[0].deactivate).not.toHaveBeenCalled();
    });
  });

  it('keeps a signed-in administrator away from the sign-in page', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('#/login');
    expect(window.location.hash).toBe('#/overview');
  });

  it('does not let a parent in', async () => {
    fakeBackend({ 'POST /api/auth/login': { ...LOGIN_OK, token: 'jwt-parent', user: { ...ADMIN_USER, role: 'PARENT' } } });
    await open('#/login');

    await fillSignIn('parent@example.lk', 'Parent@123');

    expect(window.location.hash).toBe('#/login');
    expect(root.querySelector('.form__error').textContent).toContain('This console is for NovaSys administrators only');
    expect(sidebar()).toBeNull();
    expect(window.sessionStorage.getItem(SESSION_KEY)).toBeNull();
    expect(stomp.clients).toHaveLength(0);
  });

  it('shows an offline banner while the browser reports no connection', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('#/overview');
    const banner = root.querySelector('.offline-banner');
    expect(banner.hidden).toBe(true);

    window.dispatchEvent(new Event('offline'));
    expect(banner.hidden).toBe(false);
    expect(banner.textContent).toContain('You are offline');

    window.dispatchEvent(new Event('online'));
    expect(banner.hidden).toBe(true);
  });

  it('opens and closes the sidebar with the menu button and Escape', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('#/overview');
    const menuButton = root.querySelector('.topbar__menu');
    const shell = root.querySelector('.shell');

    menuButton.click();
    expect(shell.classList.contains('is-menu-open')).toBe(true);
    expect(menuButton.getAttribute('aria-expanded')).toBe('true');
    expect(menuButton.getAttribute('aria-label')).toBe('Close menu');

    document.activeElement.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
    expect(shell.classList.contains('is-menu-open')).toBe(false);
    expect(menuButton.getAttribute('aria-expanded')).toBe('false');
    expect(document.activeElement).toBe(menuButton);
  });

  it('covers the page with "Something went wrong" after an unexpected error', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('#/overview');
    const logged = vi.spyOn(console, 'error').mockImplementation(() => {});

    window.dispatchEvent(new ErrorEvent('error', { error: new Error('view.showTrips is not a function') }));

    const panel = document.querySelector('[role="alertdialog"]');
    expect(panel.textContent).toContain('Something went wrong');
    expect(panel.textContent).toContain('view.showTrips is not a function');
    expect(document.activeElement).toBe(buttonByText(panel, 'Reload'));
    expect(logged).toHaveBeenCalledTimes(1);

    // A second error does not stack a second panel.
    window.dispatchEvent(new ErrorEvent('error', { error: new Error('again') }));
    expect(document.querySelectorAll('[role="alertdialog"]')).toHaveLength(1);

    buttonByText(panel, 'Dismiss').click();
    expect(document.querySelector('[role="alertdialog"]')).toBeNull();
  });

  it('shows the panel for an unhandled promise rejection, but a plain toast for a failed request', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('#/overview');
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const rejection = (reason) => Object.assign(new Event('unhandledrejection'), { reason });

    window.dispatchEvent(rejection(new ApiError({ kind: ErrorKind.SERVER, status: 500, message: 'Database is restarting' })));
    expect(document.querySelector('[role="alertdialog"]')).toBeNull();
    expect(document.querySelector('.toasts [role="alert"]').textContent).toContain('Database is restarting');

    window.dispatchEvent(rejection(new ApiError({ kind: ErrorKind.UNAUTHORIZED, status: 401, sessionExpired: true })));
    expect(document.querySelectorAll('.toast')).toHaveLength(1);

    window.dispatchEvent(rejection(new TypeError('rows is undefined')));
    expect(document.querySelector('[role="alertdialog"]').textContent).toContain('rows is undefined');
  });

  it('stop() leaves nothing behind', async () => {
    signInAsAdmin();
    fakeBackend();
    await open('#/overview');

    app.stop();
    app = null;

    expect(document.querySelector('.toasts')).toBeNull();
    expect(stomp.clients[0].deactivate).toHaveBeenCalledTimes(1);
    session.expire();
    await flush();
    expect(window.location.hash).toBe('#/overview');
  });
});

describe('route table', () => {
  it('guards pages by sign-in state', () => {
    const overview = routes.find((route) => route.path === '/overview');
    const login = routes.find((route) => route.path === '/login');
    expect(guardRoute(overview, false)).toBe('/login');
    expect(guardRoute(overview, true)).toBeNull();
    expect(guardRoute(login, true)).toBe('/overview');
    expect(guardRoute(login, false)).toBeNull();
    expect(guardRoute(notFoundRoute, false)).toBeNull();
    expect(guardRoute(notFoundRoute, true)).toBeNull();
  });

  describe('notification links', () => {
    const link = (refType, refId, type = 'SYSTEM') => notificationLink({ id: 1, type, title: 'x', message: 'y', refType, refId });
    const address = (target) => routeHref(target.path, target.query).slice(1);

    // One line for every refType in docs/CLIENT_GUIDE.md, "Notification links".
    it.each([
      ['COMPLAINT', 12, 'SUPPORT', '/support/C-12', 'Open ticket C-12'],
      ['SERVICE_REQUEST', 12, 'SUPPORT', '/support/S-12', 'Open ticket S-12'],
      ['Sos', 3, 'EMERGENCY', '/live', 'Open live trips'],
      ['Trip', 7, 'TRIP', '/live?trip=7', 'Open the trip record'],
      ['Absence', 4, 'ABSENCE', '/live?tab=today', 'Open today\'s trips'],
      ['Driver', 2, 'VERIFICATION', '/verification/2', 'Review the driver\'s documents'],
      ['Driver', 2, 'TRIP', '/drivers/2', 'Open the driver'],
      ['Student', 10, 'REQUEST', '/students/10', 'Open the student'],
      ['Rating', 5, 'SYSTEM', '/support?tab=ratings', 'Open ratings'],
      ['Invoice', 1, 'PAYMENT', '/payments', 'Open invoices'],
      ['Payment', 1, 'PAYMENT', '/payments?tab=transactions', 'Open transactions'],
      ['Payout', 1, 'PAYMENT', '/payments?tab=settlements', 'Open settlements'],
      ['TransportRequest', 9, 'REQUEST', '/assignments', 'Open assignments'],
      ['Assignment', 9, 'REQUEST', '/assignments', 'Open assignments'],
    ])('%s %i (%s) opens %s', (refType, refId, type, expectedAddress, label) => {
      const target = link(refType, refId, type);
      expect(address(target)).toBe(expectedAddress);
      expect(target.label).toBe(label);
      // Every address is one the route table knows.
      expect(routes.some((route) => matchRoute([route], target.path))).toBe(true);
    });

    it('falls back to the list page when a notification names a kind of record but no id', () => {
      expect(address(link('COMPLAINT', undefined))).toBe('/support');
      expect(address(link('Driver', null, 'VERIFICATION'))).toBe('/verification');
      expect(address(link('Student', undefined))).toBe('/students');
      expect(address(link('Trip', undefined))).toBe('/live');
    });

    it('has no link for a notification about nothing in particular or an unknown kind', () => {
      expect(link(undefined, undefined)).toBeNull();
      expect(link('SOMETHING_NEW', 4)).toBeNull();
      expect(notificationLink()).toBeNull();
    });
  });

  it('gives every route a controller with a dispose step, a page name and a title', () => {
    for (const route of [...routes.filter((entry) => !entry.redirect), notFoundRoute]) {
      expect(typeof route.controller.prototype.start).toBe('function');
      expect(typeof route.controller.prototype.dispose).toBe('function');
      expect(route.page).toBeTruthy();
      expect(route.title).toBeTruthy();
    }
  });
});
