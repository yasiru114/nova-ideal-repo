// Send notification page: write a message for parents, drivers or everyone, check the preview,
// confirm, and see how many people received it.

import { h, setChildren } from '../../core/dom.js';
import { formatDateTime, plural } from '../../core/format.js';
import { confirmDialog } from '../components/confirmDialog.js';
import { createForm } from '../components/form.js';
import { icon } from '../components/icons.js';
import { createRegion } from '../components/states.js';
import { banner, card, nameCell, pageHeader, simpleList } from '../components/ui.js';

/** How the message will look in the recipient's notification list. */
function messagePreview({ title, message }) {
  return h(
    'div',
    { class: 'message-preview' },
    h('div', { class: 'message-preview__app' }, icon('bell', { size: 14 }), ' NovaSys'),
    h('p', { class: ['message-preview__title', !title && 'is-placeholder'] }, title || 'Your title appears here'),
    h('p', { class: ['message-preview__body long-text', !message && 'is-placeholder'] }, message || 'Your message appears here.'),
  );
}

/**
 * @param audiences  [{ value, label, description }]
 * @param limits     { title, message } maximum lengths
 * @param validate   (values) => { field: message }, the broadcast rules (owned by NotificationModel)
 * @param events     { onSubmit(values) } called when the form is valid; the controller asks for confirmation
 */
export function createNotifyView({ audiences, limits, validate, events }) {
  let sizes = null;
  const previewBox = h('div', { 'aria-live': 'off' });
  const reach = h('p', { class: 'message-preview__reach' });
  const result = h('div', { role: 'status', 'aria-live': 'polite' });
  const recent = createRegion({ loading: 'list', label: 'Loading notifications sent earlier', className: 'region--compact' });

  const audienceOf = (value) => audiences.find((audience) => audience.value === value) ?? audiences[0];

  function refreshPreview() {
    const values = form.getValues();
    const audience = audienceOf(values.audience);
    setChildren(previewBox, messagePreview({ title: values.title.trim(), message: values.message.trim() }));
    reach.textContent =
      sizes === null
        ? `Goes to: ${audience.label} (${audience.description.toLowerCase()}). The number of recipients is shown after sending.`
        : `Goes to: ${audience.label} — ${plural(sizes[audience.value], 'active account')}.`;
  }

  const form = createForm({
    label: 'Notification',
    submitLabel: 'Review and send',
    submitIcon: 'send',
    validate,
    fields: [
      {
        name: 'audience',
        label: 'Audience',
        type: 'select',
        value: audiences[0].value,
        options: audiences.map((audience) => ({ value: audience.value, label: `${audience.label} (${audience.description.toLowerCase()})` })),
        required: true,
        requiredMessage: 'Choose who receives this',
        onInput: () => refreshPreview(),
      },
      { name: 'title', label: 'Title', maxLength: limits.title, counter: true, required: true, requiredMessage: 'Enter a title', onInput: () => refreshPreview() },
      { name: 'message', label: 'Message', type: 'textarea', rows: 6, maxLength: limits.message, counter: true, required: true, requiredMessage: 'Enter a message', onInput: () => refreshPreview() },
    ],
    onSubmit: (values) => events.onSubmit(values),
  });
  refreshPreview();

  return {
    el: h(
      'div',
      { class: 'page__content' },
      pageHeader({ title: 'Send notification', subtitle: 'One message to every parent, every driver, or everyone. It appears in their app straight away.' }),
      result,
      h(
        'div',
        { class: 'grid grid--2' },
        card({ title: 'Write the message', content: form.el }),
        h(
          'div',
          { class: 'stack' },
          card({ title: 'Preview', subtitle: 'What the recipient sees in the app', content: [previewBox, reach] }),
          card({ title: 'Recently sent', content: recent.el }),
        ),
      ),
    ),
    form,
    regions: { recent },

    /** sizes: { ALL, PARENTS, DRIVERS } number of active accounts, or null when not known. */
    setAudienceSizes(next) {
      sizes = next;
      refreshPreview();
    },

    /** After a successful send: say how many people received it and clear the text. */
    showSent({ count, audienceLabel, title }) {
      setChildren(
        result,
        banner({ tone: 'success', iconName: 'check', title: `Sent to ${plural(count, 'person', 'people')}`, message: `"${title}" was delivered to: ${audienceLabel.toLowerCase()}.` }),
      );
      form.setValues({ title: '', message: '' });
      form.clearErrors();
      refreshPreview();
    },

    /** entries: activity log rows of earlier broadcasts: [{ id, actorName, details, createdAt }] */
    showRecent(entries) {
      if (entries.length === 0) {
        recent.showEmpty({ title: 'Nothing sent yet', message: 'Notifications you send to parents and drivers are listed here.', iconName: 'notify' });
        return;
      }
      recent.show(simpleList(entries.map((entry) => nameCell(entry.details, `${entry.actorName ?? 'An administrator'} · ${formatDateTime(entry.createdAt)}`)), { label: 'Recently sent notifications' }));
    },
  };
}

/** The last check before a message goes out to many people. */
export function openBroadcastDialog({ audienceLabel, recipients, title, message, onConfirm }) {
  const who = recipients === null ? audienceLabel.toLowerCase() : `${plural(recipients, 'person', 'people')} (${audienceLabel.toLowerCase()})`;
  return confirmDialog({
    title: 'Send this notification?',
    confirmLabel: 'Send notification',
    size: 'md',
    message: [h('p', null, `This goes to ${who} now and cannot be recalled.`), messagePreview({ title, message })],
    onConfirm,
  });
}
