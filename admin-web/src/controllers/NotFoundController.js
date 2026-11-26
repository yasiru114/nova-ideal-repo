// Controller for addresses that match no route (404).

import { session } from '../core/session.js';
import { createNotFoundView } from '../views/pages/NotFoundView.js';
import { BaseController } from './BaseController.js';

export class NotFoundController extends BaseController {
  start() {
    this.mount(createNotFoundView({ address: this.router.currentAddress(), signedIn: session.isSignedIn() }));
  }
}
