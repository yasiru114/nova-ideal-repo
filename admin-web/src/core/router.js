// Hash-based router. The address after "#" decides which controller is on screen:
//   #/drivers        -> DriversController
//   #/drivers/3      -> the same page with params { id: '3' }
//   #/anything-else  -> the not-found controller
//
// The router creates the controller for a route and calls dispose() on the previous one, so
// timers, listeners, maps and WebSocket subscriptions never outlive their page.

/** "#/trips/7?tab=history" -> { path: '/trips/7', query: { tab: 'history' } }. */
export function parseHash(hash) {
  const text = String(hash ?? '').replace(/^#/, '');
  const questionMark = text.indexOf('?');
  const rawPath = questionMark === -1 ? text : text.slice(0, questionMark);
  const rawQuery = questionMark === -1 ? '' : text.slice(questionMark + 1);
  let path = rawPath.startsWith('/') ? rawPath : `/${rawPath}`;
  if (path.length > 1) {
    path = path.replace(/\/+$/, '');
  }
  return { path, query: Object.fromEntries(new URLSearchParams(rawQuery)) };
}

/** ('/trips/7', { tab: 'history' }) -> "#/trips/7?tab=history". Views use it for links. */
export function routeHref(path, query) {
  const params = new URLSearchParams();
  for (const [key, value] of Object.entries(query ?? {})) {
    if (value !== null && value !== undefined && value !== '') {
      params.append(key, String(value));
    }
  }
  const text = params.toString();
  return `#${path}${text ? `?${text}` : ''}`;
}

function matchPattern(pattern, path) {
  const patternParts = pattern.split('/').filter(Boolean);
  const pathParts = path.split('/').filter(Boolean);
  if (patternParts.length !== pathParts.length) {
    return null;
  }
  const params = {};
  for (let index = 0; index < patternParts.length; index += 1) {
    const expected = patternParts[index];
    const actual = pathParts[index];
    if (expected.startsWith(':')) {
      try {
        params[expected.slice(1)] = decodeURIComponent(actual);
      } catch {
        return null;
      }
    } else if (expected !== actual) {
      return null;
    }
  }
  return params;
}

/**
 * Finds the route for a path. Returns { route, params }, or the notFound route when nothing matches.
 */
export function matchRoute(routes, path, notFound = null) {
  for (const route of routes) {
    const params = matchPattern(route.path, path);
    if (params) {
      return { route, params };
    }
  }
  return notFound ? { route: notFound, params: {} } : null;
}

/**
 * @param routes     [{ path, page, title, controller, access, redirect }]
 * @param notFound   route used when no path matches
 * @param guard      (match, location) => null to continue, or a path to redirect to
 * @param getOutlet  (route) => the element the page controller renders into
 * @param context    services handed to every controller (session, realtime, toast ...)
 * @param onNavigate called after each navigation with { route, params, query, path }
 */
export function createRouter({ routes, notFound, guard, getOutlet, context = {}, onNavigate, windowObject = window }) {
  let current = null; // { route, params, query, path, controller }
  let started = false;
  let handledHash = null; // the address handleLocation last worked on

  function navigate(path, { query, replace = false } = {}) {
    const hash = routeHref(path, query);
    if (windowObject.location.hash === hash) {
      handleLocation();
    } else if (replace) {
      windowObject.location.replace(hash);
    } else {
      windowObject.location.hash = hash;
    }
  }

  function disposeCurrent() {
    if (current?.controller) {
      current.controller.dispose();
    }
    current = null;
  }

  function handleLocation() {
    handledHash = windowObject.location.hash;
    const location = parseHash(handledHash);
    const match = matchRoute(routes, location.path, notFound);

    if (match.route.redirect) {
      navigate(match.route.redirect, { replace: true });
      return;
    }
    const redirect = guard ? guard(match, location) : null;
    if (redirect) {
      navigate(redirect, { replace: true });
      return;
    }

    const entry = { route: match.route, params: match.params, query: location.query, path: location.path };

    // Same page, different parameters (for example another row was opened): keep the controller.
    const samePage = current && current.route.page === match.route.page && current.route.controller === match.route.controller;
    if (samePage && typeof current.controller.onRouteChange === 'function') {
      current = { ...entry, controller: current.controller };
      current.controller.onRouteChange({ params: entry.params, query: entry.query });
      onNavigate?.(entry);
      return;
    }

    disposeCurrent();
    const outlet = getOutlet(match.route);
    outlet.replaceChildren();
    const Controller = match.route.controller;
    const controller = new Controller({ ...context, router: api, outlet, route: match.route, params: entry.params, query: entry.query });
    current = { ...entry, controller };
    windowObject.document.title = match.route.title ? `${match.route.title} - NovaSys Admin` : 'NovaSys Admin';
    onNavigate?.(entry);
    controller.start();
  }

  // The browser reports a change of address a moment after it happens. When navigate() has
  // already shown that address in the meantime, the late report must not rebuild the page.
  function onHashChange() {
    if (windowObject.location.hash !== handledHash) {
      handleLocation();
    }
  }

  const api = {
    start() {
      if (!started) {
        started = true;
        windowObject.addEventListener('hashchange', onHashChange);
      }
      handleLocation();
    },

    /** Removes the listener and disposes the page on screen. */
    stop() {
      started = false;
      windowObject.removeEventListener('hashchange', onHashChange);
      disposeCurrent();
    },

    navigate,

    /** Disposes and recreates the current page, for example after the session changed. */
    reload() {
      disposeCurrent();
      handleLocation();
    },

    /** { route, params, query, path } of the page on screen, or null. */
    current() {
      return current ? { route: current.route, params: current.params, query: current.query, path: current.path } : null;
    },

    /** The current address as path plus query, used to return here after signing in again. */
    currentAddress() {
      return windowObject.location.hash.replace(/^#/, '') || '/';
    },
  };

  return api;
}
