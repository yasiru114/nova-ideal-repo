// Controller for the access-denied page (403).

import { createAccessDeniedView } from '../views/pages/AccessDeniedView.js';
import { BaseController } from './BaseController.js';

export class AccessDeniedController extends BaseController {
  start() {
    this.mount(createAccessDeniedView());
  }
}
