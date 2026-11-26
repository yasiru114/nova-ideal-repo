// Verification page controller: the queue, one driver's documents, and the decisions.

import { createObjectUrl, downloadBlob } from '../core/files.js';
import { DriverModel, VERIFICATION_FILTERS, documentSummary } from '../models/DriverModel.js';
import {
  createVerificationView,
  openApproveDriverDialog,
  openDocumentReviewDialog,
  openDocumentViewer,
  openRejectDriverDialog,
} from '../views/pages/VerificationView.js';
import { BaseController } from './BaseController.js';

export class VerificationController extends BaseController {
  start() {
    this.status = VERIFICATION_FILTERS[0].value;
    this.drivers = [];
    this.queueLoaded = false;
    this.summary = '';

    this.view = createVerificationView({
      statusOptions: VERIFICATION_FILTERS,
      status: this.status,
      events: {
        onStatusFilter: (status) => {
          this.status = status;
          this.loadQueue();
        },
        onViewDocument: (driver, slot) => this.viewDocument(driver, slot),
        onReviewDocument: (driver, slot, status) => this.reviewDocument(driver, slot, status),
        onApproveDriver: (driver) => this.approveDriver(driver),
        onRejectDriver: (driver) => this.rejectDriver(driver),
      },
    });
    this.mount(this.view);
    this.loadQueue();
    this.followAddress();
  }

  /** "#/verification/3" shows the documents of driver 3. */
  onRouteChange({ params }) {
    this.params = params;
    this.followAddress();
  }

  followAddress() {
    if (this.queueLoaded) {
      this.view.showQueue(this.drivers, this.params.id);
    }
    if (this.params.id) {
      this.loadDriver(this.params.id);
    } else {
      this.view.showNoSelection();
    }
  }

  loadQueue({ quiet = false } = {}) {
    if (!quiet) {
      this.queueLoaded = false;
    }
    return this.load(
      this.view.regions.queue,
      () => DriverModel.list(this.status),
      (drivers) => {
        this.drivers = drivers;
        this.queueLoaded = true;
        this.view.showQueue(drivers, this.params.id);
      },
      { quiet },
    );
  }

  loadDriver(id, { quiet = false } = {}) {
    return this.load(
      this.view.regions.detail,
      () => DriverModel.get(id),
      (detail) => {
        this.summary = documentSummary(detail.documents);
        this.view.showDriver({ driver: detail.driver, slots: detail.documents, summary: this.summary });
      },
      { quiet },
    );
  }

  /** After a decision: the queue, the open driver and the sidebar badge may all have changed. */
  reloadAfterDecision(driverId) {
    this.loadQueue({ quiet: true });
    if (String(this.params.id) === String(driverId)) {
      this.loadDriver(driverId, { quiet: true });
    }
    this.refreshBadges();
  }

  /** Downloads the file with the token and shows it from a temporary object URL. */
  viewDocument(driver, slot) {
    let file = null; // { address, blob, fileName } once loaded
    let closed = false;
    const viewer = openDocumentViewer({
      title: `${slot.label}: ${driver.fullName}`,
      onDownload: () => file && downloadBlob(file.blob, file.fileName),
      onClose: () => {
        // The temporary address is released as soon as the viewer closes.
        closed = true;
        file?.address.revoke();
        file = null;
      },
    });
    this.load(viewer.region, () => DriverModel.documentFile(driver.id, slot.document.id), ({ blob, contentType }) => {
      if (closed) {
        return;
      }
      const address = createObjectUrl(blob, contentType);
      file = { address, blob, fileName: slot.document.fileName };
      viewer.showFile({ url: address.url, kind: address.kind, fileName: slot.document.fileName });
    });
  }

  reviewDocument(driver, slot, status) {
    openDocumentReviewDialog({
      driver,
      slot,
      status,
      onConfirm: (values, dialog) =>
        this.perform(() => DriverModel.reviewDocument(driver.id, slot.document.id, { status, note: values.note }), {
          form: dialog,
          success: status === 'REJECTED' ? `${slot.label} rejected.` : `${slot.label} approved.`,
          onSuccess: () => this.reloadAfterDecision(driver.id),
          onConflict: () => this.reloadAfterDecision(driver.id),
        }),
    });
  }

  approveDriver(driver) {
    openApproveDriverDialog({
      driver,
      summary: this.summary,
      onConfirm: (values, dialog) =>
        this.perform(() => DriverModel.approve(driver.id), {
          form: dialog,
          success: `${driver.fullName} is approved.`,
          onSuccess: () => this.reloadAfterDecision(driver.id),
          onConflict: () => this.reloadAfterDecision(driver.id),
        }),
    });
  }

  rejectDriver(driver) {
    openRejectDriverDialog({
      driver,
      onConfirm: (values, dialog) =>
        this.perform(() => DriverModel.reject(driver.id, values.reason), {
          form: dialog,
          success: `${driver.fullName} is rejected and has been sent the reason.`,
          onSuccess: () => this.reloadAfterDecision(driver.id),
          onConflict: () => this.reloadAfterDecision(driver.id),
        }),
    });
  }
}
