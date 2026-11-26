// Send notification controller: write, confirm, broadcast, then report how many people got it.

import { ActivityModel, recentBroadcasts } from '../models/ActivityModel.js';
import { DriverModel } from '../models/DriverModel.js';
import { AUDIENCES, BROADCAST_LIMITS, NotificationModel, audienceSizes, validateBroadcast } from '../models/NotificationModel.js';
import { ParentModel } from '../models/ParentModel.js';
import { createNotifyView, openBroadcastDialog } from '../views/pages/NotifyView.js';
import { BaseController } from './BaseController.js';

export class NotifyController extends BaseController {
  start() {
    this.sizes = null;
    this.view = createNotifyView({
      audiences: AUDIENCES,
      limits: BROADCAST_LIMITS,
      validate: validateBroadcast,
      events: { onSubmit: (values) => this.confirm(values) },
    });
    this.mount(this.view);
    this.loadAudienceSizes();
    this.loadRecent();
  }

  /**
   * The recipient numbers are a convenience (the server counts again when it sends), so if they
   * cannot be loaded the page simply does not show them.
   */
  async loadAudienceSizes() {
    try {
      const [parents, drivers] = await Promise.all([ParentModel.list(), DriverModel.list()]);
      this.sizes = audienceSizes(parents, drivers);
    } catch (error) {
      if (this.sessionEnded(error)) {
        return;
      }
      this.sizes = null;
    }
    if (!this.disposed) {
      this.view.setAudienceSizes(this.sizes);
    }
  }

  loadRecent({ quiet = false } = {}) {
    return this.load(this.view.regions.recent, () => ActivityModel.list(), (entries) => this.view.showRecent(recentBroadcasts(entries)), { quiet });
  }

  confirm(values) {
    const audience = AUDIENCES.find((option) => option.value === values.audience);
    const title = values.title.trim();
    const message = values.message.trim();
    openBroadcastDialog({
      audienceLabel: audience.label,
      recipients: this.sizes ? this.sizes[audience.value] : null,
      title,
      message,
      onConfirm: (ignored, dialog) =>
        this.perform(() => NotificationModel.broadcast({ audience: audience.value, title, message }), {
          form: { showError: (error) => this.showSendError(error, dialog) },
          success: (result) => `Notification sent to ${result.count} ${result.count === 1 ? 'person' : 'people'}.`,
          onSuccess: (result) => {
            this.view.showSent({ count: result.count, audienceLabel: audience.label, title });
            this.loadRecent({ quiet: true });
          },
        }),
    });
  }

  /** Field errors belong under the inputs of the page form, so the dialog closes to show them there. */
  showSendError(error, dialog) {
    if (error.fieldErrors && Object.keys(error.fieldErrors).length > 0) {
      dialog.close();
      this.view.form.showError(error);
    } else {
      dialog.showError(error);
    }
  }
}
