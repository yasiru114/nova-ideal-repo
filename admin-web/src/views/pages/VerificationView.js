// Verification page: the queue of drivers, one driver's documents with an in-page viewer,
// and the decisions (approve/reject a document, approve/reject the driver).

import { h } from '../../core/dom.js';
import { formatDate, formatDateTime, formatFileSize } from '../../core/format.js';
import { routeHref } from '../../core/router.js';
import { button, linkButton } from '../components/button.js';
import { confirmDialog } from '../components/confirmDialog.js';
import { openModal } from '../components/modal.js';
import { createRegion } from '../components/states.js';
import { chip, statusChip } from '../components/statusChip.js';
import { banner, card, detailList, emailText, nameCell, pageHeader, sectionTitle, selectFilter } from '../components/ui.js';

const QUEUE_EMPTY = {
  UNDER_REVIEW: { title: 'No drivers are waiting for review', message: 'A driver appears here after uploading the required documents and submitting them.' },
  PENDING_DOCUMENTS: { title: 'No drivers are missing documents', message: 'Drivers who registered but have not yet submitted their documents appear here.' },
  APPROVED: { title: 'No approved drivers yet', message: 'Drivers you approve appear here.' },
  REJECTED: { title: 'No rejected drivers', message: 'Drivers whose verification you rejected appear here until they submit again.' },
  '': { title: 'No drivers yet', message: 'Drivers appear here when they register in the mobile app.' },
};

/**
 * @param statusOptions  [{ value, label }] for the queue filter
 * @param status         the filter value shown first
 * @param events         { onStatusFilter(status), onViewDocument(driver, slot), onReviewDocument(driver, slot, status),
 *                         onApproveDriver(driver), onRejectDriver(driver) }
 */
export function createVerificationView({ statusOptions, status, events }) {
  const queue = createRegion({ loading: 'list', label: 'Loading the verification queue' });
  const detail = createRegion({ loading: 'detail', label: 'Loading the driver\'s documents' });
  let currentStatus = status;

  const element = h(
    'div',
    { class: 'page__content' },
    pageHeader({ title: 'Verification', subtitle: 'Check each driver\'s documents, then approve or reject the driver' }),
    h(
      'div',
      { class: 'split' },
      card({
        title: 'Drivers',
        className: 'split__list',
        actions: selectFilter({
          label: 'Show',
          value: status,
          options: statusOptions,
          onChange: (value) => {
            currentStatus = value;
            events.onStatusFilter(value);
          },
        }),
        content: queue.el,
      }),
      h('div', { class: 'split__detail' }, detail.el),
    ),
  );

  function documentRow(driver, slot) {
    const { document: file } = slot;
    const name = h('div', { class: 'document__name' }, h('span', { class: 'document__label' }, slot.label), slot.required ? chip('Required', 'neutral') : chip('Optional', 'neutral'));
    if (!file) {
      return h('li', { class: 'document document--missing' }, h('div', { class: 'document__main' }, name, h('p', { class: 'document__meta' }, 'The driver has not uploaded this document.')), h('div', { class: 'document__status' }, statusChip('document', 'MISSING')));
    }
    return h(
      'li',
      { class: 'document' },
      h(
        'div',
        { class: 'document__main' },
        name,
        h('p', { class: 'document__meta' }, `${file.fileName} · ${formatFileSize(file.sizeBytes)} · uploaded ${formatDateTime(file.uploadedAt)}`),
        file.reviewNote ? h('p', { class: 'document__note' }, `Review note: ${file.reviewNote}`) : null,
      ),
      h('div', { class: 'document__status' }, statusChip('document', file.status)),
      h(
        'div',
        { class: 'document__actions' },
        button({ label: 'View', size: 'sm', iconName: 'eye', ariaLabel: `View ${slot.label}`, onClick: () => events.onViewDocument(driver, slot) }),
        file.status === 'APPROVED' ? null : button({ label: 'Approve', size: 'sm', variant: 'primary', ariaLabel: `Approve ${slot.label}`, onClick: () => events.onReviewDocument(driver, slot, 'APPROVED') }),
        file.status === 'REJECTED' ? null : button({ label: 'Reject', size: 'sm', variant: 'danger-outline', ariaLabel: `Reject ${slot.label}`, onClick: () => events.onReviewDocument(driver, slot, 'REJECTED') }),
      ),
    );
  }

  function decisionSection(driver) {
    if (driver.verificationStatus === 'APPROVED') {
      return h('p', { class: 'muted' }, `Approved${driver.reviewedAt ? ` on ${formatDateTime(driver.reviewedAt)}` : ''}. To stop this driver from working, suspend them on the Drivers page.`);
    }
    return [
      h(
        'div',
        { class: 'drawer__actions' },
        button({ label: 'Approve driver', variant: 'primary', iconName: 'check', onClick: () => events.onApproveDriver(driver) }),
        driver.verificationStatus === 'UNDER_REVIEW' ? button({ label: 'Reject driver', variant: 'danger-outline', iconName: 'ban', onClick: () => events.onRejectDriver(driver) }) : null,
      ),
      driver.verificationStatus === 'UNDER_REVIEW'
        ? null
        : h('p', { class: 'muted' }, 'A driver can only be rejected while under review, that is after submitting documents.'),
    ];
  }

  return {
    el: element,
    regions: { queue, detail },

    /** drivers: DriverProfileDto[] in the chosen status. */
    showQueue(drivers, selectedId) {
      if (drivers.length === 0) {
        queue.showEmpty({ ...(QUEUE_EMPTY[currentStatus] ?? QUEUE_EMPTY['']), iconName: 'verification' });
        return;
      }
      queue.show(
        h(
          'ul',
          { class: 'queue', 'aria-label': 'Drivers' },
          drivers.map((driver) => {
            const selected = String(driver.id) === String(selectedId);
            return h(
              'li',
              null,
              h(
                'a',
                { class: ['queue__item', selected && 'is-selected'], href: routeHref(`/verification/${driver.id}`), 'aria-current': selected ? 'true' : null },
                nameCell(driver.fullName, `${driver.phone ?? 'No phone'} · registered ${formatDate(driver.createdAt)}`, { withAvatar: true }),
                statusChip('verification', driver.verificationStatus),
              ),
            );
          }),
        ),
      );
    },

    showNoSelection() {
      detail.showEmpty({ title: 'Select a driver', message: 'Choose a driver from the list to see their documents and decide on their verification.', iconName: 'verification' });
    },

    /** driver: DriverProfileDto; slots: DocumentSlot[]; summary: one sentence about the documents. */
    showDriver({ driver, slots, summary }) {
      detail.show(
        card({
          title: driver.fullName,
          subtitle: `Registered ${formatDate(driver.createdAt)}`,
          actions: [statusChip('verification', driver.verificationStatus), driver.suspended ? chip('Suspended', 'danger') : null, linkButton({ label: 'Driver profile', href: routeHref(`/drivers/${driver.id}`), size: 'sm' })],
          content: [
            driver.verificationStatus === 'REJECTED' && driver.reviewNote ? banner({ tone: 'warning', iconName: 'info', title: 'Previously rejected', message: `Reason given: ${driver.reviewNote}` }) : null,
            detailList(
              [
                { label: 'Phone', value: driver.phone ? h('a', { href: `tel:${driver.phone}` }, driver.phone) : null },
                { label: 'Email', value: emailText(driver.email) },
                { label: 'Driving licence no.', value: driver.licenseNo },
                { label: 'National ID no.', value: driver.nicNo },
                { label: 'Vehicle', value: driver.vehicle ? [driver.vehicle.registrationNo, driver.vehicle.model].filter(Boolean).join(' · ') : 'Not registered yet' },
                { label: 'Home address', value: driver.homeAddress },
              ],
              { columns: 3 },
            ),

            sectionTitle('Documents', slots.length),
            h('p', { class: 'muted' }, summary),
            h('ul', { class: 'documents', 'aria-label': 'Documents' }, slots.map((slot) => documentRow(driver, slot))),

            sectionTitle('Decision'),
            decisionSection(driver),
          ],
        }),
      );
    },
  };
}

/**
 * Opens the document viewer in its loading state.
 * Returns { region, showFile({ url, kind, fileName }), close() }.
 * @param onDownload  saves the file; shown once the file has loaded
 */
export function openDocumentViewer({ title, onClose, onDownload }) {
  const region = createRegion({ loading: 'map', label: 'Loading the document', className: 'viewer' });
  region.showLoading();
  const download = button({ label: 'Download', iconName: 'download', onClick: () => onDownload() });
  download.hidden = true;
  const modal = openModal({
    title,
    size: 'xl',
    content: region.el,
    footer: [download, button({ label: 'Close', variant: 'primary', onClick: () => modal.close() })],
    onClose,
  });

  return {
    region,
    close: () => modal.close({ force: true }),

    /** kind: 'pdf' | 'image' | null (a type that is not shown in the page). url: object URL of the file. */
    showFile({ url, kind, fileName }) {
      download.hidden = false;
      if (kind === 'pdf') {
        region.show(h('iframe', { class: 'viewer__frame', src: url, title: `${title} (${fileName})` }));
      } else if (kind === 'image') {
        region.show(h('img', { class: 'viewer__image', src: url, alt: `${title} (${fileName})` }));
      } else {
        region.showEmpty({ title: 'This file type cannot be shown here', message: `${fileName} is not a PDF, PNG or JPEG. Use Download to open it on your computer.`, iconName: 'file' });
      }
    },
  };
}

/** Asks for the note that goes with approving or rejecting one document. */
export function openDocumentReviewDialog({ driver, slot, status, onConfirm }) {
  const rejecting = status === 'REJECTED';
  return confirmDialog({
    title: rejecting ? `Reject the ${slot.label.toLowerCase()}?` : `Approve the ${slot.label.toLowerCase()}?`,
    tone: rejecting ? 'danger' : 'primary',
    confirmLabel: rejecting ? 'Reject document' : 'Approve document',
    message: rejecting
      ? `Say what is wrong so ${driver.fullName} can upload a corrected file.`
      : `Confirms that the ${slot.label.toLowerCase()} of ${driver.fullName} is valid.`,
    fields: [
      {
        name: 'note',
        label: rejecting ? 'Why is it rejected?' : 'Note (optional)',
        type: 'textarea',
        rows: 3,
        maxLength: 500,
        counter: true,
        required: rejecting,
        requiredMessage: 'Say why the document is rejected so the driver can fix it',
      },
    ],
    onConfirm,
  });
}

export function openApproveDriverDialog({ driver, summary, onConfirm }) {
  return confirmDialog({
    title: `Approve ${driver.fullName}?`,
    confirmLabel: 'Approve driver',
    message: [
      h('p', null, `${driver.fullName} will be verified and can start receiving transport requests. Documents still awaiting review are marked approved. The driver is notified.`),
      h('p', { class: 'muted' }, summary),
    ],
    onConfirm,
  });
}

export function openRejectDriverDialog({ driver, onConfirm }) {
  return confirmDialog({
    title: `Reject ${driver.fullName}?`,
    tone: 'danger',
    confirmLabel: 'Reject driver',
    message: `${driver.fullName} will not be able to work until they upload corrected documents and submit again. The driver is sent your reason.`,
    fields: [{ name: 'reason', label: 'Reason for the rejection', type: 'textarea', required: true, requiredMessage: 'Enter a reason', maxLength: 500, rows: 3, counter: true, hint: 'Sent to the driver.' }],
    onConfirm,
  });
}
