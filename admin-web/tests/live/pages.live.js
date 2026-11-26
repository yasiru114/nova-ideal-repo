// npm run check:pages
//
// Starts the real application in jsdom against the running backend, signs in through the sign-in
// form and opens every page and detail panel. The browser is simulated; the HTTP requests are
// real, and so is the data on the pages.
//
// It is read-only: apart from the sign-in, any request that is not a GET is refused before it is
// sent. The Reports page loads its preview (the server no longer records a preview); the CSV
// export, which the server does record, is never pressed.
//
// The WebSocket is not opened here (Node's WebSocket does not work inside jsdom); the real-time
// connection is checked by `npm run check:api` instead.
//
// Settings: VITE_API_BASE_URL, NOVASYS_ADMIN_EMAIL, NOVASYS_ADMIN_PASSWORD (same as check:api).

import { afterAll, beforeAll, describe, expect, it, vi } from 'vitest';

import { startApp } from '../../src/app.js';
import { API_BASE_URL } from '../../src/config.js';
import { session } from '../../src/core/session.js';
import { AssignmentModel } from '../../src/models/AssignmentModel.js';
import { BillingModel } from '../../src/models/BillingModel.js';
import { DriverModel } from '../../src/models/DriverModel.js';
import { ParentModel } from '../../src/models/ParentModel.js';
import { RouteModel } from '../../src/models/RouteModel.js';
import { StudentModel } from '../../src/models/StudentModel.js';
import { SupportModel } from '../../src/models/SupportModel.js';
import { TripModel, defaultHistoryRange } from '../../src/models/TripModel.js';

vi.mock('@stomp/stompjs', () => ({
  Client: class IdleStompClient {
    constructor() {
      this.connected = false;
    }

    activate() {}

    deactivate() {}

    subscribe() {
      return { unsubscribe() {} };
    }
  },
}));

const EMAIL = process.env.NOVASYS_ADMIN_EMAIL ?? 'admin@novasys.lk';
// The demo administrator of the development database (docs/CLIENT_GUIDE.md).
const PASSWORD = process.env.NOVASYS_ADMIN_PASSWORD ?? 'Admin@123';

// jsdom has no layout engine and creates no object URLs.
window.scrollTo = () => {};
Element.prototype.scrollIntoView = () => {};

const sent = { get: 0, signIn: 0, refused: [], paths: [] };

function installReadOnlyFetch() {
  const realFetch = globalThis.fetch;
  globalThis.fetch = async (url, options = {}) => {
    const method = String(options.method ?? 'GET').toUpperCase();
    const { pathname } = new URL(url);
    const isSignIn = method === 'POST' && pathname === '/api/auth/login';
    if (method !== 'GET' && !isSignIn) {
      sent.refused.push(`${method} ${pathname}`);
      throw new Error(`check:pages is read-only: ${method} ${pathname} was not sent`);
    }
    sent[isSignIn ? 'signIn' : 'get'] += 1;
    sent.paths.push(pathname);
    return realFetch(url, options);
  };
}

/** Waits until the condition holds; fails with a sentence that says what never happened. */
async function until(condition, what, timeoutMs = 15_000) {
  const deadline = Date.now() + timeoutMs;
  while (!condition()) {
    if (Date.now() > deadline) {
      throw new Error(`Timed out waiting for ${what}`);
    }
    await new Promise((resolve) => setTimeout(resolve, 25));
  }
}

function type(input, value) {
  input.value = value;
  input.dispatchEvent(new Event('input', { bubbles: true }));
}

// `names` picks, from the data the server holds, texts of which at least one must be on the page.
const PAGES = [
  { hash: '#/overview', title: 'Overview' },
  { hash: '#/live', title: 'Live trips' },
  { hash: '#/live?tab=today', title: 'Live trips', names: (data) => data.tripsToday.map((trip) => trip.driverName) },
  { hash: '#/live?tab=history', title: 'Live trips', names: (data) => data.trips.map((trip) => trip.driverName) },
  { hash: '#/students', title: 'Students', names: (data) => data.students.map((student) => student.fullName) },
  { hash: '#/parents', title: 'Parents', names: (data) => data.parents.map((parent) => parent.fullName) },
  { hash: '#/drivers', title: 'Drivers and vehicles', names: (data) => data.drivers.map((driver) => driver.fullName) },
  { hash: '#/verification', title: 'Verification' },
  { hash: '#/routes', title: 'Routes and schools', names: (data) => data.routes.map((route) => route.driverName) },
  { hash: '#/assignments', title: 'Assignments', names: (data) => data.assignments.map((assignment) => assignment.studentName) },
  { hash: '#/assignments?tab=audit', title: 'Assignments' },
  { hash: '#/payments', title: 'Payments', names: (data) => data.invoices.map((invoice) => invoice.invoiceNo) },
  { hash: '#/payments?tab=transactions', title: 'Payments' },
  { hash: '#/payments?tab=settlements', title: 'Payments' },
  { hash: '#/support', title: 'Support desk', names: (data) => data.tickets.map((ticket) => ticket.ref) },
  { hash: '#/support?tab=ratings', title: 'Support desk' },
  { hash: '#/reports', title: 'Reports', requests: ['/api/admin/reports/TRIPS'] },
  { hash: '#/notify', title: 'Send notification' },
  { hash: '#/activity', title: 'Activity log' },
];

// Detail panels, opened for the first record of each kind: the address of the panel, the request
// it must send, and a text it must then show.
const DETAILS = [
  { what: 'a student', record: (data) => data.students[0], hash: (student) => `#/students/${student.id}`,
    request: (student) => `/api/admin/students/${student.id}`, shows: (student) => student.fullName },
  { what: 'a parent', record: (data) => data.parents[0], hash: (parent) => `#/parents/${parent.id}`,
    request: (parent) => `/api/admin/parents/${parent.id}`, shows: (parent) => parent.fullName },
  { what: 'a driver', record: (data) => data.drivers[0], hash: (driver) => `#/drivers/${driver.id}`,
    request: (driver) => `/api/admin/drivers/${driver.id}`, shows: (driver) => driver.fullName },
  { what: 'the documents of a driver', record: (data) => data.drivers[0], hash: (driver) => `#/verification/${driver.id}`,
    request: (driver) => `/api/admin/drivers/${driver.id}`, shows: (driver) => driver.fullName },
  { what: 'a trip', record: (data) => data.trips[0], hash: (trip) => `#/live?tab=history&trip=${trip.id}`,
    request: (trip) => `/api/admin/trips/${trip.id}/path`, shows: (trip) => trip.driverName },
  // The address a support notification links to. The last ticket in the list is the oldest one.
  { what: 'a support ticket', record: (data) => data.tickets.at(-1), hash: (ticket) => `#/support/${ticket.ref}`,
    request: () => '/api/admin/tickets', shows: (ticket) => `Ticket ${ticket.ref}` },
];

describe(`the console against ${API_BASE_URL}`, () => {
  let root;
  let app;
  const data = {};
  const summary = [];

  const title = () => root.querySelector('.topbar__title')?.textContent;
  const busy = () => document.querySelectorAll('.page [aria-busy="true"], [role="dialog"] [aria-busy="true"]').length;
  const errors = () => Array.from(document.querySelectorAll('.state--error'), (state) => state.textContent.trim());
  const crashPanel = () => document.querySelector('[role="alertdialog"]');

  async function open(hash, expectedTitle) {
    window.location.hash = hash;
    await until(() => title() === expectedTitle, `the page "${expectedTitle}" at ${hash}`);
    // One tick lets the page start its requests before the wait for them to finish.
    await new Promise((resolve) => setTimeout(resolve, 50));
    await until(() => busy() === 0, `${hash} to finish loading`);
  }

  beforeAll(() => {
    installReadOnlyFetch();
    root = document.createElement('div');
    root.id = 'app';
    document.body.appendChild(root);
    window.location.hash = '#/overview';
    app = startApp({ root });
  });

  afterAll(() => {
    app?.stop();
    session.end();
    process.stdout.write(`\ncheck:pages against ${API_BASE_URL}\n${summary.join('\n')}\nRequests sent: ${sent.signIn} sign-in, ${sent.get} GET. Other requests refused: ${sent.refused.length}.\n\n`);
  });

  it('signs in through the sign-in form and lands on the page that was asked for', async () => {
    await until(() => root.querySelector('input[name="identifier"]'), 'the sign-in form');
    type(root.querySelector('input[name="identifier"]'), EMAIL);
    type(root.querySelector('input[name="password"]'), PASSWORD);
    root.querySelector('form').dispatchEvent(new Event('submit', { bubbles: true, cancelable: true }));

    // One attempt only: the server locks an account after repeated failures.
    const refusal = () => Array.from(root.querySelectorAll('[role="alert"]'), (alert) => alert.textContent.trim()).join(' ');
    await until(() => root.querySelector('nav[aria-label="Main"]') || refusal(), 'the answer to the sign-in');
    expect(refusal()).toBe('');
    expect(session.getUser().role).toBe('ADMIN');
    await until(() => title() === 'Overview', 'the Overview page');
    summary.push(`  signed in through the form as ${session.getUser().email}`);
  });

  it('reads the records the pages are expected to show', async () => {
    [data.drivers, data.students, data.parents, data.routes, data.assignments, data.invoices, data.tickets, data.tripsToday, data.trips] = await Promise.all([
      DriverModel.list(), StudentModel.list(), ParentModel.list(), RouteModel.list(), AssignmentModel.list('ACTIVE'),
      BillingModel.invoices(), SupportModel.tickets(), TripModel.list(), TripModel.list(defaultHistoryRange()),
    ]);
    expect(data.drivers.length).toBeGreaterThan(0);
  });

  it.each(PAGES)('shows $title at $hash without an error state', async (page) => {
    const alreadySent = sent.paths.length;
    await open(page.hash, page.title);

    for (const path of page.requests ?? []) {
      expect(sent.paths.slice(alreadySent), `${page.hash} must ask for ${path} when it opens`).toContain(path);
    }
    expect(errors()).toEqual([]);
    expect(crashPanel()).toBeNull();
    expect(root.querySelector('.page h1')).not.toBeNull();

    const rows = root.querySelectorAll('.page tbody tr').length;
    const empty = root.querySelectorAll('.page .state--empty').length;
    const names = page.names?.(data) ?? [];
    if (names.length > 0) {
      const text = root.querySelector('.page').textContent;
      expect(names.some((name) => text.includes(name)), `${page.hash} shows none of: ${names.slice(0, 5).join(', ')}`).toBe(true);
    }
    summary.push(`  ok ${page.hash.padEnd(30)} ${String(rows).padStart(3)} table rows, ${empty} empty-state panels${names.length > 0 ? ', server data found on the page' : ''}`);
  });

  it.each(DETAILS)('opens the panel of $what', async (detail) => {
    const record = detail.record(data);
    if (!record) {
      summary.push(`  -- panel of ${detail.what}: the server has no such record`);
      return;
    }
    const hash = detail.hash(record);
    const alreadySent = sent.paths.length;
    window.location.hash = hash;
    await until(() => sent.paths.slice(alreadySent).includes(detail.request(record)), `GET ${detail.request(record)} after opening ${hash}`);
    await new Promise((resolve) => setTimeout(resolve, 50));
    await until(() => busy() === 0, `${hash} to finish loading`);

    expect(errors()).toEqual([]);
    expect(crashPanel()).toBeNull();
    expect(document.body.textContent).toContain(detail.shows(record));
    summary.push(`  ok ${hash.padEnd(30)} panel loaded, shows "${detail.shows(record)}"`);
  });

  it('sent nothing but GET requests after the sign-in', () => {
    expect(sent.refused).toEqual([]);
    expect(sent.signIn).toBe(1);
  });
});
