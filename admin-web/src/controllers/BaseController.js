// Base class of every page controller.
//
// A controller is created by the router when its page is opened and disposed when the page is
// left. Everything a controller starts (timers, listeners, WebSocket subscriptions, maps) is
// registered here so dispose() can stop it.

import { setChildren } from '../core/dom.js';
import { ApiError, ErrorKind } from '../core/http.js';
import { createAccessDeniedView } from '../views/pages/AccessDeniedView.js';
import { closeAllOverlays } from '../views/components/modal.js';

export class BaseController {
  /**
   * @param context  { router, outlet, route, params, query, toast, realtime, refreshBadges }
   */
  constructor(context) {
    this.router = context.router;
    this.outlet = context.outlet;
    this.route = context.route;
    this.params = context.params ?? {};
    this.query = context.query ?? {};
    this.toast = context.toast;
    this.realtime = context.realtime;
    this.refreshBadges = context.refreshBadges ?? (() => {});
    this.disposed = false;
    this.cleanups = [];
    this.loadCounters = new Map();
    this.readyRegions = new Set();
    this.pendingTasks = new Map();
    this.detailId = null;
    this.detailHandle = null;
  }

  /** Called once by the router after construction. Subclasses build their view and load data here. */
  start() {}

  /** Called by the router when the page is left. Stops everything registered with the helpers below. */
  dispose() {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    for (const cleanup of this.cleanups.reverse()) {
      cleanup();
    }
    this.cleanups = [];
    for (const timer of this.pendingTasks.values()) {
      clearTimeout(timer);
    }
    closeAllOverlays();
  }

  /** Registers something to undo when the page is left. */
  onDispose(cleanup) {
    this.cleanups.push(cleanup);
  }

  /** Puts the page view on screen. */
  mount(view) {
    setChildren(this.outlet, view.el);
  }

  /** addEventListener that is removed on dispose. */
  listen(target, type, handler, options) {
    target.addEventListener(type, handler, options);
    this.onDispose(() => target.removeEventListener(type, handler, options));
  }

  /** setInterval that is cleared on dispose. */
  every(milliseconds, task) {
    const timer = setInterval(() => {
      if (!this.disposed) {
        task();
      }
    }, milliseconds);
    this.onDispose(() => clearInterval(timer));
  }

  /**
   * Runs the task once, shortly after the last call with the same name. A burst of live events
   * (ten students boarding) then causes one reload instead of ten.
   */
  soon(name, task, milliseconds = 600) {
    clearTimeout(this.pendingTasks.get(name));
    const timer = setTimeout(() => {
      this.pendingTasks.delete(name);
      if (!this.disposed) {
        task();
      }
    }, milliseconds);
    this.pendingTasks.set(name, timer);
  }

  /** WebSocket subscription that ends on dispose. */
  subscribe(destination, handler) {
    const unsubscribe = this.realtime.subscribe(destination, (message) => {
      if (!this.disposed) {
        handler(message);
      }
    });
    this.onDispose(unsubscribe);
  }

  /** Runs the task whenever the WebSocket connection comes back, because events were missed. */
  onReconnect(task) {
    this.onDispose(this.realtime.onReconnect(() => {
      if (!this.disposed) {
        task();
      }
    }));
  }

  /**
   * Loads data for one region of the page and shows the right state:
   * skeleton while waiting, the server's message with Retry on failure, the content on success.
   *
   * @param region  a region from createRegion()
   * @param request () => promise of the data (calls a model)
   * @param render  (data) => void, hands the data to the view
   * @param quiet   true for background refreshes: keep what is on screen while loading and on failure
   * @returns true when the data was shown
   */
  async load(region, request, render, { quiet = false } = {}) {
    const ticket = (this.loadCounters.get(region) ?? 0) + 1;
    this.loadCounters.set(region, ticket);
    // A slower, older request must not overwrite the answer of a newer one.
    const outdated = () => this.disposed || this.loadCounters.get(region) !== ticket;

    if (!quiet) {
      this.readyRegions.delete(region);
      region.showLoading();
    }
    try {
      const data = await request();
      if (outdated()) {
        return false;
      }
      this.readyRegions.add(region);
      render(data);
      return true;
    } catch (error) {
      if (outdated() || this.sessionEnded(error)) {
        return false;
      }
      if (error.kind === ErrorKind.FORBIDDEN) {
        // The server says this account may not read this page at all.
        closeAllOverlays();
        setChildren(this.outlet, createAccessDeniedView({ message: error.message }).el);
        return false;
      }
      if (!quiet) {
        // A 400 is about the values that were sent (a date range, a filter): the server's message
        // says what to change, and asking again with the same values cannot succeed.
        const retry = error.kind === ErrorKind.INVALID ? null : () => this.load(region, request, render);
        region.showError(error, retry);
      }
      return false;
    }
  }

  /**
   * True when the region shows loaded data (not its skeleton or an error). Filters check this
   * before redrawing, so typing in a search box never replaces an error with "nothing found".
   */
  isReady(region) {
    return this.readyRegions.has(region);
  }

  /**
   * Runs an action that changes something on the server (approve, suspend, save ...).
   * Returns true on success. On failure the server's message is shown in the form or dialog that
   * started the action (field errors under their inputs), or as a toast when there is none.
   *
   * @param action     () => promise (calls a model)
   * @param options    { form, success, onSuccess, onConflict }
   *                   form: anything with showError(error) - a form or a confirm dialog
   *                   success: toast text, or (result) => text
   *                   onSuccess: (result) => void, typically reloads the page data
   *                   onConflict: () => void, called on HTTP 409: the record changed since the
   *                   page loaded it, so the page should reload it
   */
  async perform(action, { form = null, success = null, onSuccess = null, onConflict = null } = {}) {
    let result;
    try {
      result = await action();
    } catch (error) {
      if (this.disposed || this.sessionEnded(error)) {
        return false;
      }
      if (form) {
        form.showError(error);
      } else {
        this.toast.error(error.message);
      }
      if (error.kind === ErrorKind.CONFLICT) {
        onConflict?.();
      }
      return false;
    }
    if (success) {
      this.toast.success(typeof success === 'function' ? success(result) : success);
    }
    if (!this.disposed) {
      onSuccess?.(result);
    }
    return true;
  }

  /**
   * Keeps a detail drawer in step with the address: "#/drivers/3" opens driver 3 and "#/drivers"
   * closes it, so a detail can be linked to and the Back button works.
   *
   * @param id      the record id in the address, or null/undefined when there is none
   * @param goBack  () => void, navigates to the address without the id; called when the
   *                administrator closes the drawer
   * @param open    (id, onClose) => handle with close(); opens the drawer and loads the record
   */
  followDetail(id, goBack, open) {
    const next = id ?? null;
    if (next === this.detailId) {
      return;
    }
    this.detailId = next;
    const previous = this.detailHandle;
    this.detailHandle = null;
    previous?.close();
    if (next !== null) {
      this.detailHandle = open(next, () => {
        // Closed by the administrator (not by a change of address or by leaving the page).
        if (!this.disposed && this.detailId === next) {
          goBack();
        }
      });
    }
  }

  /**
   * True when the request failed because the session ended. The page shows nothing for it:
   * the application is already returning to the sign-in page.
   * Anything that is not an API error is a bug, so it is passed on to the global error handler.
   */
  sessionEnded(error) {
    if (!(error instanceof ApiError)) {
      throw error;
    }
    return error.sessionExpired;
  }
}
