// Application wiring: creates the shared services and connects router, session and shell.
// Nothing here knows about a particular page; pages are listed in routes.js.

import { WEBSOCKET_URL } from './config.js';
import { ShellController } from './controllers/ShellController.js';
import { ApiError } from './core/http.js';
import { createRealtime } from './core/realtime.js';
import { createRouter } from './core/router.js';
import { session } from './core/session.js';
import { LOGIN_PATH, guardRoute, notFoundRoute, routes } from './routes.js';
import { closeAllOverlays } from './views/components/modal.js';
import { createToaster } from './views/components/toast.js';
import { createCrashView } from './views/pages/CrashView.js';

/**
 * Starts the console inside `root` and returns { router, stop }.
 * stop() undoes everything start did; the unit tests use it, a browser tab simply closes.
 */
export function startApp({ root = document.getElementById('app') } = {}) {
  // Toasts sit outside the root, so they stay usable while a dialog makes the page behind it inert.
  const toast = createToaster();
  document.body.appendChild(toast.el);

  const realtime = createRealtime({ url: WEBSOCKET_URL, getToken: () => session.getToken() });

  // ---- shell (sidebar and top bar): exists only while an administrator is signed in

  let shell = null;

  function openShell() {
    if (!shell) {
      shell = new ShellController({ router, outlet: root, toast, realtime });
      shell.start();
    }
    return shell;
  }

  /** Called when a page without the shell (sign-in) is shown, which means nobody is signed in. */
  function closeShell() {
    shell?.dispose();
    shell = null;
    realtime.disconnect();
  }

  // ---- router

  let pageOnScreen = null;

  const router = createRouter({
    routes,
    notFound: notFoundRoute,

    guard(match) {
      const redirect = guardRoute(match.route, session.isSignedIn());
      if (redirect === LOGIN_PATH) {
        // Come back to the requested page after signing in.
        session.rememberReturnPath(router.currentAddress());
      }
      return redirect;
    },

    /** Pages with the 'shell' layout render inside the shell; the sign-in page takes the whole window. */
    getOutlet(route) {
      if ((route.layout ?? 'shell') === 'shell' && session.isSignedIn()) {
        return openShell().pageOutlet();
      }
      closeShell();
      return root;
    },

    context: { toast, realtime, refreshBadges: () => shell?.loadBadges() },

    onNavigate({ route }) {
      shell?.showPage(route);
      if (route.page !== pageOnScreen) {
        pageOnScreen = route.page;
        // After the new page has rendered, start keyboard and screen-reader users at its heading.
        queueMicrotask(() => shell?.focusPage());
      }
    },
  });

  // ---- session: sign-in starts the live connection; sign-out or an expired token ends everything

  const stopListeningToSession = session.subscribe(({ type }) => {
    if (type === 'started') {
      realtime.connect();
      return;
    }
    if (type === 'renewed') {
      // The password was changed: the live connection is opened again with the new token.
      realtime.reconnect();
      return;
    }
    if (type === 'expired') {
      session.rememberReturnPath(router.currentAddress());
    }
    realtime.disconnect();
    closeAllOverlays();
    toast.clear();
    if (type === 'signedOut') {
      toast.info('You have signed out.');
    }
    // The sign-in page shows the "Your session has expired" notice itself.
    router.navigate(LOGIN_PATH);
  });
  const stopFollowingOtherTabs = session.followOtherTabs(window);

  // ---- unexpected errors: never leave a half-working screen without saying so

  let crashPanel = null;

  function closeCrashPanel() {
    crashPanel?.el.remove();
    crashPanel = null;
  }

  function showCrashPanel(detail) {
    if (crashPanel) {
      return;
    }
    const previousFocus = document.activeElement;
    crashPanel = createCrashView({
      detail,
      onReload: () => window.location.reload(),
      onDismiss: () => {
        closeCrashPanel();
        previousFocus?.focus?.();
      },
    });
    document.body.appendChild(crashPanel.el);
    crashPanel.focus();
  }

  function reportUnexpected(problem) {
    if (problem instanceof ApiError) {
      // A request failed where no page was waiting for it. An expired session is already handled.
      if (!problem.sessionExpired) {
        toast.error(problem.message);
      }
      return;
    }
    const detail = String(problem?.message ?? problem ?? 'Unknown error');
    // Browsers report this harmless layout notice as an error; it is not a failure.
    if (detail.includes('ResizeObserver loop')) {
      return;
    }
    console.error(problem);
    showCrashPanel(detail);
  }

  const onError = (event) => reportUnexpected(event.error ?? event.message);
  const onUnhandledRejection = (event) => reportUnexpected(event.reason);
  window.addEventListener('error', onError);
  window.addEventListener('unhandledrejection', onUnhandledRejection);

  // ---- start

  if (session.isSignedIn()) {
    realtime.connect();
  }
  router.start();

  return {
    router,

    stop() {
      stopListeningToSession();
      stopFollowingOtherTabs();
      window.removeEventListener('error', onError);
      window.removeEventListener('unhandledrejection', onUnhandledRejection);
      router.stop();
      closeShell();
      closeCrashPanel();
      toast.clear();
      toast.el.remove();
    },
  };
}
