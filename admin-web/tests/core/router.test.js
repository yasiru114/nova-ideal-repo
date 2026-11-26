import { beforeEach, describe, expect, it, vi } from 'vitest';

import { createRouter, matchRoute, parseHash, routeHref } from '../../src/core/router.js';

describe('parseHash', () => {
  it('splits the address into path and query', () => {
    expect(parseHash('#/live?tab=history&trip=12')).toEqual({ path: '/live', query: { tab: 'history', trip: '12' } });
  });

  it('treats an empty address as the root and drops trailing slashes', () => {
    expect(parseHash('')).toEqual({ path: '/', query: {} });
    expect(parseHash('#')).toEqual({ path: '/', query: {} });
    expect(parseHash('#/drivers/')).toEqual({ path: '/drivers', query: {} });
    expect(parseHash('#drivers')).toEqual({ path: '/drivers', query: {} });
  });
});

describe('routeHref', () => {
  it('builds an address and leaves out empty query values', () => {
    expect(routeHref('/live', { tab: 'history', trip: null, x: '' })).toBe('#/live?tab=history');
    expect(routeHref('/drivers/3')).toBe('#/drivers/3');
  });

  it('encodes query values', () => {
    expect(routeHref('/x', { q: 'a b&c' })).toBe('#/x?q=a+b%26c');
  });
});

describe('matchRoute', () => {
  const routes = [
    { path: '/drivers', page: 'drivers' },
    { path: '/drivers/:id', page: 'drivers' },
    { path: '/drivers/:id/documents/:documentId', page: 'documents' },
  ];
  const notFound = { path: '*', page: 'not-found' };

  it('matches a fixed path', () => {
    expect(matchRoute(routes, '/drivers', notFound)).toEqual({ route: routes[0], params: {} });
  });

  it('reads route parameters', () => {
    expect(matchRoute(routes, '/drivers/42', notFound)).toEqual({ route: routes[1], params: { id: '42' } });
    expect(matchRoute(routes, '/drivers/42/documents/7', notFound).params).toEqual({ id: '42', documentId: '7' });
  });

  it('decodes parameters', () => {
    expect(matchRoute(routes, '/drivers/a%20b', notFound).params).toEqual({ id: 'a b' });
  });

  it('falls back to the not-found route for anything else', () => {
    expect(matchRoute(routes, '/nowhere', notFound)).toEqual({ route: notFound, params: {} });
    expect(matchRoute(routes, '/drivers/1/2', notFound).route).toBe(notFound);
    expect(matchRoute(routes, '/drivers/%E0%A4%A', notFound).route).toBe(notFound);
  });

  it('returns null when there is no fallback', () => {
    expect(matchRoute(routes, '/nowhere')).toBeNull();
  });
});

/** A window whose address changes fire "hashchange" at once, so tests need no waiting. */
function fakeWindow(initialHash = '') {
  const listeners = new Set();
  let hash = initialHash;
  const fire = () => [...listeners].forEach((listener) => listener());
  return {
    document: { title: '' },
    location: {
      get hash() {
        return hash;
      },
      set hash(value) {
        hash = value;
        fire();
      },
      replace(value) {
        hash = value;
        fire();
      },
    },
    addEventListener: (type, listener) => listeners.add(listener),
    removeEventListener: (type, listener) => listeners.delete(listener),
    fire,
    listenerCount: () => listeners.size,
  };
}

function controllerClass(name, log) {
  return class {
    constructor(context) {
      this.context = context;
      log.push(`${name}:create`);
    }

    start() {
      log.push(`${name}:start:${JSON.stringify(this.context.params)}`);
      this.context.outlet.textContent = name;
    }

    dispose() {
      log.push(`${name}:dispose`);
    }
  };
}

describe('createRouter', () => {
  let log;
  let outlet;
  let windowObject;
  let Home;
  let Drivers;
  let Login;
  let Missing;
  let signedIn;

  function build(initialHash) {
    windowObject = fakeWindow(initialHash);
    const router = createRouter({
      routes: [
        { path: '/', redirect: '/home' },
        { path: '/home', page: 'home', title: 'Home', controller: Home },
        { path: '/drivers', page: 'drivers', title: 'Drivers', controller: Drivers },
        { path: '/drivers/:id', page: 'drivers', title: 'Drivers', controller: Drivers },
        { path: '/login', page: 'login', title: 'Sign in', controller: Login, open: true },
      ],
      notFound: { path: '*', page: 'not-found', title: 'Page not found', controller: Missing, open: true },
      guard: (match) => (match.route.open || signedIn ? null : '/login'),
      getOutlet: () => outlet,
      context: { toast: 'the toaster' },
      onNavigate: (entry) => log.push(`navigate:${entry.path}`),
      windowObject,
    });
    return router;
  }

  beforeEach(() => {
    log = [];
    signedIn = true;
    outlet = document.createElement('div');
    Home = controllerClass('home', log);
    Login = controllerClass('login', log);
    Missing = controllerClass('missing', log);
    Drivers = class extends controllerClass('drivers', log) {
      onRouteChange({ params, query }) {
        log.push(`drivers:change:${JSON.stringify(params)}:${JSON.stringify(query)}`);
      }
    };
  });

  it('follows the redirect of the root address and shows the page', () => {
    const router = build('');
    router.start();
    expect(windowObject.location.hash).toBe('#/home');
    expect(outlet.textContent).toBe('home');
    expect(windowObject.document.title).toBe('Home - NovaSys Admin');
    expect(router.current().route.page).toBe('home');
  });

  it('hands the shared services, the outlet and the parameters to the controller', () => {
    const seen = [];
    Drivers = class {
      constructor(context) {
        seen.push(context);
      }

      start() {}

      dispose() {}
    };
    const router = build('#/drivers/7?tab=reviews');
    router.start();
    expect(seen[0]).toMatchObject({ toast: 'the toaster', outlet, params: { id: '7' }, query: { tab: 'reviews' }, router });
  });

  it('disposes the previous controller before showing the next page', () => {
    const router = build('#/home');
    router.start();
    router.navigate('/drivers');
    expect(log).toEqual(['home:create', 'navigate:/home', 'home:start:{}', 'home:dispose', 'drivers:create', 'navigate:/drivers', 'drivers:start:{}']);
  });

  it('keeps the controller when only the parameters of the same page change', () => {
    const router = build('#/drivers');
    router.start();
    router.navigate('/drivers/3', { query: { tab: 'reviews' } });
    expect(log).not.toContain('drivers:dispose');
    expect(log.filter((entry) => entry === 'drivers:create')).toHaveLength(1);
    expect(log).toContain('drivers:change:{"id":"3"}:{"tab":"reviews"}');
    expect(router.current().params).toEqual({ id: '3' });
  });

  it('shows the not-found controller for an unknown address', () => {
    const router = build('#/no/such/page');
    router.start();
    expect(outlet.textContent).toBe('missing');
    expect(windowObject.document.title).toBe('Page not found - NovaSys Admin');
    expect(router.currentAddress()).toBe('/no/such/page');
  });

  it('lets the guard send a visitor to another page', () => {
    signedIn = false;
    const router = build('#/drivers');
    router.start();
    expect(windowObject.location.hash).toBe('#/login');
    expect(outlet.textContent).toBe('login');
    expect(log).not.toContain('drivers:create');
  });

  it('does not rebuild the page when the browser reports an address it has already shown', () => {
    const router = build('#/home');
    router.start();
    windowObject.fire();
    windowObject.fire();
    expect(log.filter((entry) => entry === 'home:create')).toHaveLength(1);
  });

  it('rebuilds the page on reload()', () => {
    const router = build('#/home');
    router.start();
    router.reload();
    expect(log.filter((entry) => entry === 'home:create')).toHaveLength(2);
    expect(log).toContain('home:dispose');
  });

  it('stop() disposes the page and removes its listener', () => {
    const router = build('#/home');
    router.start();
    router.stop();
    expect(log).toContain('home:dispose');
    expect(windowObject.listenerCount()).toBe(0);
    expect(router.current()).toBeNull();
  });

  it('navigate() to the address already shown re-runs the guard (used after signing out)', () => {
    const guard = vi.fn(() => null);
    windowObject = fakeWindow('#/home');
    const router = createRouter({ routes: [{ path: '/home', page: 'home', controller: Home }], notFound: { path: '*', page: 'x', controller: Missing }, guard, getOutlet: () => outlet, windowObject });
    router.start();
    router.navigate('/home');
    expect(guard).toHaveBeenCalledTimes(2);
  });
});
