// Opens every page of the console against a fake backend in four situations:
//   data      the sample data of fixtures.js (including a live trip and an open SOS alert)
//   empty     a system with no records yet
//   failing   every request answers 500
//   down      the server cannot be reached
// and checks that each page has its loading, content, empty and error states, shows hostile
// text as text, and never ends in the "Something went wrong" panel.

import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { startApp } from '../src/app.js';
import { session } from '../src/core/session.js';
import { HOSTILE, fakeApi } from './fixtures.js';
import { ADMIN_USER, buttonByText, flush } from './helpers.js';

vi.mock('@stomp/stompjs', () => ({
  Client: class FakeStompClient {
    constructor() {
      this.connected = false;
      this.activate = vi.fn();
      this.deactivate = vi.fn();
      this.subscribe = vi.fn(() => ({ unsubscribe: vi.fn() }));
    }
  },
}));

// hostile: the page shows a field that fixtures.js fills with markup typed by a parent or driver.
const PAGES = [
  { hash: '#/overview', title: 'Overview', hostile: true },
  { hash: '#/live', title: 'Live trips', hostile: true },
  { hash: '#/students', title: 'Students', hostile: true },
  { hash: '#/parents', title: 'Parents', hostile: false },
  { hash: '#/drivers', title: 'Drivers and vehicles', hostile: false },
  { hash: '#/verification', title: 'Verification', hostile: false },
  { hash: '#/routes', title: 'Routes and schools', hostile: true },
  { hash: '#/assignments', title: 'Assignments', hostile: false },
  { hash: '#/payments', title: 'Payments', hostile: true },
  { hash: '#/support', title: 'Support desk', hostile: false },
  { hash: '#/reports', title: 'Reports', hostile: true },
  { hash: '#/notify', title: 'Send notification', hostile: false },
  { hash: '#/activity', title: 'Activity log', hostile: true },
];

const DETAILS = [
  { hash: '#/students/10', title: 'Students', expects: ['Sanuli Perera', 'Peanuts', 'Grandmother', 'Ruwan Jayasinghe'] },
  { hash: '#/students/12', title: 'Students', expects: ['Dilani Fernando'] },
  { hash: '#/parents/5', title: 'Parents', expects: ['Kamal Perera', 'Sanuli Perera', 'Kavin Perera'] },
  { hash: '#/parents/6', title: 'Parents', expects: ['Dilani Fernando'] },
  { hash: '#/drivers/1', title: 'Drivers and vehicles', expects: ['Ruwan Jayasinghe', 'WP NB-4521', 'Always on time.'] },
  { hash: '#/drivers/3', title: 'Drivers and vehicles', expects: ['Nimal Silva', 'Suspended'] },
  { hash: '#/verification/2', title: 'Verification', expects: ['Sunil Bandara', 'Driving licence', 'Police clearance'] },
  { hash: '#/payments?tab=transactions', title: 'Payments', expects: ['RCP-000001', 'Card ending 4242', 'Mobile wallet', 'eZ Cash', 'The simulated bank declined the payment.'] },
  { hash: '#/payments?tab=settlements', title: 'Payments', expects: ['Ruwan Jayasinghe', 'PO-202609-0001'] },
  { hash: '#/support?tab=ratings', title: 'Support desk', expects: ['Always on time.', 'Nimal Silva'] },
  { hash: '#/support/C-3', title: 'Support desk', expects: ['Ticket C-3', 'Late pickup', 'Kamal Perera (Parent)'] },
  { hash: '#/support/S-3', title: 'Support desk', expects: ['Ticket S-3', 'Leave on Friday', 'Approved. A standby driver will cover the trips.'] },
  { hash: '#/assignments?tab=audit', title: 'Assignments', expects: ['Nimal Silva', 'Nadeesha Admin'] },
];

describe('every page', () => {
  let root;
  let app;
  let consoleError;

  function start(hash) {
    window.location.hash = hash;
    app = startApp({ root });
  }

  async function open(hash) {
    window.location.hash = hash;
    await flush();
    app = startApp({ root });
    await flush(8);
  }

  const crashPanel = () => document.querySelector('[role="alertdialog"]');
  const everything = () => document.body;

  beforeEach(() => {
    session.start({ token: 'jwt-admin', user: ADMIN_USER, expiresInMinutes: 720 });
    root = document.createElement('div');
    root.id = 'app';
    document.body.appendChild(root);
    consoleError = vi.spyOn(console, 'error').mockImplementation(() => {});
  });

  afterEach(async () => {
    app?.stop();
    app = null;
    session.end();
    session.takeNotice();
    window.location.hash = '';
    await flush();
  });

  describe.each(PAGES)('$title ($hash)', (page) => {
    it('shows skeletons first, then the sample data, with hostile text kept as text', async () => {
      fakeApi();
      await flush();
      start(page.hash);

      expect(root.querySelector('.topbar__title').textContent).toBe(page.title);
      expect(root.querySelectorAll('.page [aria-busy="true"]').length).toBeGreaterThan(0);

      await flush(8);

      expect(root.querySelector('.page h1')).not.toBeNull();
      expect(root.querySelectorAll('.page [aria-busy="true"]')).toHaveLength(0);
      expect(root.querySelectorAll('.page .state--error')).toHaveLength(0);
      expect(everything().querySelector('img[src="x"]')).toBeNull();
      if (page.hostile) {
        expect(root.textContent).toContain(HOSTILE);
      }
      expect(crashPanel()).toBeNull();
      expect(consoleError).not.toHaveBeenCalled();
    });

    it('says what would appear when there is nothing yet', async () => {
      fakeApi({ mode: 'empty' });
      await open(page.hash);

      expect(root.querySelectorAll('.page .state--error')).toHaveLength(0);
      const empty = root.querySelectorAll('.page .state--empty');
      expect(empty.length).toBeGreaterThan(0);
      for (const state of empty) {
        expect(state.querySelector('.state__title').textContent.trim()).not.toBe('');
      }
      expect(crashPanel()).toBeNull();
      expect(consoleError).not.toHaveBeenCalled();
    });

    it('shows the server message with Retry when loading fails, and recovers', async () => {
      const backend = fakeApi({ mode: 'failing' });
      await open(page.hash);

      const errors = root.querySelectorAll('.page .state--error');
      expect(errors.length).toBeGreaterThan(0);
      for (const state of errors) {
        expect(state.getAttribute('role')).toBe('alert');
        expect(state.textContent).toContain('The database is restarting');
        expect(buttonByText(state, 'Retry')).toBeDefined();
      }
      expect(crashPanel()).toBeNull();
      expect(consoleError).not.toHaveBeenCalled();

      // Retry asks the server again.
      const before = backend.calls.length;
      buttonByText(errors[0], 'Retry').click();
      await flush(8);
      expect(backend.calls.length).toBeGreaterThan(before);
    });

    it('names the configured address when the server cannot be reached', async () => {
      fakeApi({ mode: 'down' });
      await open(page.hash);

      const errors = root.querySelectorAll('.page .state--error');
      expect(errors.length).toBeGreaterThan(0);
      expect(errors[0].textContent).toContain('Cannot reach the server');
      expect(errors[0].textContent).toContain('http://localhost:8085');
      expect(buttonByText(errors[0], 'Retry')).toBeDefined();
      expect(crashPanel()).toBeNull();
    });

    it('leaves no timer, listener or dialog behind when the page is left', async () => {
      fakeApi();
      await open(page.hash);
      const setIntervalSpy = vi.spyOn(window, 'setInterval');
      const clearIntervalSpy = vi.spyOn(window, 'clearInterval');

      app.router.navigate('/access-denied');
      await flush();
      app.router.navigate(page.hash.slice(1));
      await flush(8);
      const started = setIntervalSpy.mock.results.length;
      app.router.navigate('/access-denied');
      await flush();

      expect(root.querySelector('.page h1').textContent).toBe('Access denied');
      expect(document.querySelector('[role="dialog"]')).toBeNull();
      expect(root.querySelector('.leaflet-container')).toBeNull();
      // Every interval the page started was cleared again.
      const startedIds = setIntervalSpy.mock.results.slice(0, started).map((result) => result.value);
      const clearedIds = clearIntervalSpy.mock.calls.map(([id]) => id);
      for (const id of startedIds) {
        expect(clearedIds).toContain(id);
      }
    });
  });

  describe.each(DETAILS)('$hash', (detail) => {
    it('shows the record', async () => {
      fakeApi();
      await open(detail.hash);

      expect(root.querySelector('.topbar__title').textContent).toBe(detail.title);
      const text = everything().textContent;
      for (const expected of detail.expects) {
        expect(text).toContain(expected);
      }
      expect(everything().querySelector('img[src="x"]')).toBeNull();
      expect(document.querySelectorAll('.state--error')).toHaveLength(0);
      expect(crashPanel()).toBeNull();
      expect(consoleError).not.toHaveBeenCalled();
    });
  });

  it('shows "not found" inside a detail panel for a record that does not exist', async () => {
    fakeApi();
    await open('#/drivers/999');
    const error = document.querySelector('.state--error');
    expect(error.textContent).toContain('Not found');
    expect(crashPanel()).toBeNull();
  });
});
