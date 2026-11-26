// Sign-in page controller.

import { API_BASE_URL } from '../config.js';
import { ErrorKind } from '../core/http.js';
import { session } from '../core/session.js';
import { AuthModel } from '../models/AuthModel.js';
import { createLoginView } from '../views/pages/LoginView.js';
import { BaseController } from './BaseController.js';

export class LoginController extends BaseController {
  start() {
    this.view = createLoginView({
      apiBaseUrl: API_BASE_URL,
      notice: session.takeNotice(),
      events: {
        onSubmit: (values, form) => this.signIn(values, form),
        onRetryServer: () => this.checkServer(),
      },
    });
    this.mount(this.view);
    this.view.focus();
    this.checkServer();

    this.view.setOffline(globalThis.navigator?.onLine === false);
    this.listen(window, 'offline', () => this.view.setOffline(true));
    this.listen(window, 'online', () => {
      this.view.setOffline(false);
      this.checkServer();
    });
  }

  /** Asks the health endpoint so an unreachable backend is visible before a password is typed. */
  async checkServer() {
    this.view.setServerStatus('checking');
    try {
      await AuthModel.serverIsUp();
      if (!this.disposed) {
        this.view.setServerStatus('up');
      }
    } catch (error) {
      if (this.disposed || this.sessionEnded(error)) {
        return;
      }
      // Any answer at all means the server is there; only "no answer" is reported as down.
      this.view.setServerStatus(error.kind === ErrorKind.NETWORK ? 'down' : 'up', error);
    }
  }

  async signIn(values, form) {
    try {
      await AuthModel.signIn(values);
    } catch (error) {
      if (this.disposed || this.sessionEnded(error)) {
        return;
      }
      if (error.kind === ErrorKind.NETWORK) {
        // The typed password is kept so that Retry followed by Sign in is enough.
        this.view.setServerStatus('down', error);
        return;
      }
      this.view.setServerStatus('up');
      form.showError(error);
      form.fields.password.setValue('');
      return;
    }
    // Return to the page the administrator was on when the session ended, if there was one.
    this.router.navigate(session.takeReturnPath() ?? '/overview', { replace: true });
  }
}
