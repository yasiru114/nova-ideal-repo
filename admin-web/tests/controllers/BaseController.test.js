import { beforeEach, describe, expect, it, vi } from 'vitest';

import { BaseController } from '../../src/controllers/BaseController.js';
import { ApiError, ErrorKind } from '../../src/core/http.js';
import { openModal } from '../../src/views/components/modal.js';
import { createRegion } from '../../src/views/components/states.js';
import { createToaster } from '../../src/views/components/toast.js';
import { buttonByText, flush } from '../helpers.js';

function deferred() {
  let resolve;
  let reject;
  const promise = new Promise((resolvePromise, rejectPromise) => {
    resolve = resolvePromise;
    reject = rejectPromise;
  });
  return { promise, resolve, reject };
}

const serverError = () => new ApiError({ kind: ErrorKind.SERVER, status: 500, message: 'Database is restarting' });
const expiredError = () => new ApiError({ kind: ErrorKind.UNAUTHORIZED, status: 401, sessionExpired: true });

describe('BaseController', () => {
  let controller;
  let outlet;
  let toast;
  let region;
  let realtime;

  beforeEach(() => {
    outlet = document.createElement('div');
    document.body.appendChild(outlet);
    toast = createToaster();
    region = createRegion({ label: 'Loading drivers' });
    outlet.appendChild(region.el);
    realtime = {
      unsubscribe: vi.fn(),
      handlers: {},
      reconnectListeners: [],
      subscribe(destination, handler) {
        realtime.handlers[destination] = handler;
        return realtime.unsubscribe;
      },
      onReconnect(listener) {
        realtime.reconnectListeners.push(listener);
        return vi.fn();
      },
    };
    controller = new BaseController({ router: { navigate: vi.fn() }, outlet, toast, realtime, params: {}, query: {} });
  });

  describe('load', () => {
    it('shows the skeleton, then hands the data to the view', async () => {
      const request = deferred();
      const render = vi.fn((drivers) => region.show(`${drivers.length} drivers`));

      const loading = controller.load(region, () => request.promise, render);
      expect(region.el.querySelector('[aria-busy="true"]')).not.toBeNull();
      expect(controller.isReady(region)).toBe(false);

      request.resolve([{ id: 1 }, { id: 2 }]);
      await expect(loading).resolves.toBe(true);
      expect(region.el.textContent).toBe('2 drivers');
      expect(controller.isReady(region)).toBe(true);
    });

    it('shows the server message with a Retry button that loads again', async () => {
      const fetch = vi.fn().mockRejectedValueOnce(serverError()).mockResolvedValueOnce(['driver']);
      const render = vi.fn(() => region.show('loaded'));

      await expect(controller.load(region, fetch, render)).resolves.toBe(false);
      expect(region.el.querySelector('[role="alert"]').textContent).toContain('Database is restarting');
      expect(controller.isReady(region)).toBe(false);

      buttonByText(region.el, 'Retry').click();
      await flush();
      expect(fetch).toHaveBeenCalledTimes(2);
      expect(region.el.textContent).toBe('loaded');
    });

    it('ignores the answer of an older request that arrives late', async () => {
      const slow = deferred();
      const fast = deferred();
      const render = vi.fn((text) => region.show(text));

      const first = controller.load(region, () => slow.promise, render);
      const second = controller.load(region, () => fast.promise, render);
      fast.resolve('newer');
      await second;
      slow.resolve('older');
      await expect(first).resolves.toBe(false);

      expect(render).toHaveBeenCalledTimes(1);
      expect(region.el.textContent).toBe('newer');
    });

    it('keeps what is on screen during and after a failed background refresh', async () => {
      await controller.load(region, async () => 'first', (text) => region.show(text));

      const refresh = controller.load(region, () => Promise.reject(serverError()), vi.fn(), { quiet: true });
      expect(region.el.textContent).toBe('first');
      await expect(refresh).resolves.toBe(false);
      expect(region.el.textContent).toBe('first');
      expect(controller.isReady(region)).toBe(true);
    });

    it('replaces the page with "Access denied" when the server answers 403', async () => {
      const forbidden = new ApiError({ kind: ErrorKind.FORBIDDEN, status: 403, message: 'Administrators only' });
      await controller.load(region, () => Promise.reject(forbidden), vi.fn());
      expect(outlet.querySelector('h1').textContent).toBe('Access denied');
      expect(outlet.textContent).toContain('Administrators only');
      expect(outlet.textContent).toContain('Error 403');
    });

    it('shows nothing for an expired session: the application is already going to sign-in', async () => {
      await expect(controller.load(region, () => Promise.reject(expiredError()), vi.fn())).resolves.toBe(false);
      expect(region.el.querySelector('[role="alert"]')).toBeNull();
    });

    it('does not touch the page after it was left', async () => {
      const request = deferred();
      const render = vi.fn();
      const loading = controller.load(region, () => request.promise, render);
      controller.dispose();
      request.resolve('late');
      await expect(loading).resolves.toBe(false);
      expect(render).not.toHaveBeenCalled();
    });

    it('passes a programming error on instead of hiding it', async () => {
      const bug = new TypeError('view.showDrivers is not a function');
      await expect(controller.load(region, () => Promise.reject(bug), vi.fn())).rejects.toBe(bug);
    });
  });

  describe('perform', () => {
    it('announces success and lets the page reload', async () => {
      document.body.appendChild(toast.el);
      const onSuccess = vi.fn();

      const done = await controller.perform(async () => ({ count: 3 }), { success: (result) => `${result.count} reminders sent.`, onSuccess });

      expect(done).toBe(true);
      expect(toast.el.querySelector('[role="status"]').textContent).toContain('3 reminders sent.');
      expect(onSuccess).toHaveBeenCalledWith({ count: 3 });
    });

    it('shows a failure in the form or dialog that started the action', async () => {
      const form = { showError: vi.fn() };
      const error = new ApiError({ kind: ErrorKind.INVALID, status: 400, message: 'Validation failed', fieldErrors: { reason: 'must not be blank' } });
      const onSuccess = vi.fn();

      const done = await controller.perform(() => Promise.reject(error), { form, success: 'Saved.', onSuccess });

      expect(done).toBe(false);
      expect(form.showError).toHaveBeenCalledWith(error);
      expect(onSuccess).not.toHaveBeenCalled();
      expect(toast.el.textContent).toBe('');
    });

    it('shows a failure as a toast when there is no form', async () => {
      await controller.perform(() => Promise.reject(serverError()));
      expect(toast.el.querySelector('[role="alert"]').textContent).toContain('Database is restarting');
    });

    it('asks the page to reload when the record changed in the meantime (409)', async () => {
      const onConflict = vi.fn();
      const conflict = new ApiError({ kind: ErrorKind.CONFLICT, status: 409, message: 'This settlement has already been paid.' });
      await controller.perform(() => Promise.reject(conflict), { onConflict });
      expect(onConflict).toHaveBeenCalledTimes(1);
      expect(toast.el.textContent).toContain('This settlement has already been paid.');
    });

    it('stays silent when the session ended', async () => {
      const form = { showError: vi.fn() };
      await expect(controller.perform(() => Promise.reject(expiredError()), { form })).resolves.toBe(false);
      expect(form.showError).not.toHaveBeenCalled();
      expect(toast.el.textContent).toBe('');
    });
  });

  describe('followDetail', () => {
    it('opens, switches and closes a drawer as the address changes', () => {
      const goBack = vi.fn();
      const handles = [];
      const open = vi.fn((id, onClose) => {
        const handle = { id, close: vi.fn(), userCloses: onClose };
        handles.push(handle);
        return handle;
      });

      controller.followDetail('3', goBack, open);
      controller.followDetail('3', goBack, open);
      expect(open).toHaveBeenCalledTimes(1);

      controller.followDetail('4', goBack, open);
      expect(handles[0].close).toHaveBeenCalledTimes(1);
      expect(open).toHaveBeenLastCalledWith('4', expect.any(Function));

      // The old drawer reporting that it closed must not change the address.
      handles[0].userCloses();
      expect(goBack).not.toHaveBeenCalled();

      // The administrator closes the drawer that is open: the address loses the id.
      handles[1].userCloses();
      expect(goBack).toHaveBeenCalledTimes(1);

      controller.followDetail(undefined, goBack, open);
      expect(handles[1].close).toHaveBeenCalledTimes(1);
      expect(open).toHaveBeenCalledTimes(2);
    });
  });

  describe('dispose', () => {
    it('stops listeners, timers, live subscriptions and dialogs', () => {
      vi.useFakeTimers();
      const onResize = vi.fn();
      const tick = vi.fn();
      const later = vi.fn();
      const onMessage = vi.fn();
      const onReconnect = vi.fn();
      const cleanup = vi.fn();

      controller.listen(window, 'resize', onResize);
      controller.every(1000, tick);
      controller.soon('reload', later, 500);
      controller.subscribe('/topic/admin/live', onMessage);
      controller.onReconnect(onReconnect);
      controller.onDispose(cleanup);
      openModal({ title: 'Details', content: 'x' });

      vi.advanceTimersByTime(1000);
      window.dispatchEvent(new Event('resize'));
      realtime.handlers['/topic/admin/live']({ type: 'LOCATION' });
      expect(tick).toHaveBeenCalledTimes(1);
      expect(later).toHaveBeenCalledTimes(1);
      expect(onResize).toHaveBeenCalledTimes(1);
      expect(onMessage).toHaveBeenCalledTimes(1);

      controller.soon('reload', later, 500);
      controller.dispose();
      controller.dispose();

      vi.advanceTimersByTime(5000);
      window.dispatchEvent(new Event('resize'));
      realtime.handlers['/topic/admin/live']({ type: 'LOCATION' });
      realtime.reconnectListeners[0]();

      expect(tick).toHaveBeenCalledTimes(1);
      expect(later).toHaveBeenCalledTimes(1);
      expect(onResize).toHaveBeenCalledTimes(1);
      expect(onMessage).toHaveBeenCalledTimes(1);
      expect(onReconnect).not.toHaveBeenCalled();
      expect(realtime.unsubscribe).toHaveBeenCalledTimes(1);
      expect(cleanup).toHaveBeenCalledTimes(1);
      expect(document.querySelector('[role="dialog"]')).toBeNull();
    });

    it('runs a burst of soon() calls once', () => {
      vi.useFakeTimers();
      const reload = vi.fn();
      for (let index = 0; index < 10; index += 1) {
        controller.soon('roster', reload, 600);
      }
      vi.advanceTimersByTime(600);
      expect(reload).toHaveBeenCalledTimes(1);
    });
  });
});
