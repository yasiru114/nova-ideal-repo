// Confirmation dialog for destructive or wide-reaching actions (suspend, reject, disable an
// account, end an assignment, broadcast ...). It can ask for input, typically a required reason.

import { h } from '../../core/dom.js';
import { createForm } from './form.js';
import { openModal } from './modal.js';

/**
 * Opens the dialog and returns a handle: { close(), showError(error), form }.
 *
 * @param title        what is about to happen ("Suspend Ruwan Jayasinghe?")
 * @param message      consequence in plain words; a string or node(s)
 * @param confirmLabel text of the confirming button ("Suspend driver")
 * @param tone         'danger' for destructive actions, 'primary' otherwise
 * @param fields       optional inputs (see createField), for example a required reason
 * @param onConfirm    (values, dialog) => promise<boolean>. The dialog stays open, disabled, while
 *                     the promise is pending; it closes when the promise resolves to anything but false.
 */
export function confirmDialog({
  title,
  message = null,
  confirmLabel = 'Confirm',
  cancelLabel = 'Cancel',
  tone = 'primary',
  fields = [],
  validate = null,
  size = 'sm',
  onConfirm,
}) {
  let modal = null;

  const form = createForm({
    fields,
    validate,
    submitLabel: confirmLabel,
    submitVariant: tone === 'danger' ? 'danger' : 'primary',
    cancelLabel,
    onCancel: () => modal.close(),
    intro: message ? h('div', { class: 'confirm__message' }, typeof message === 'string' ? h('p', null, message) : message) : null,
    className: 'form--dialog',
    onSubmit: async (values) => {
      modal.setBusy(true);
      let keepOpen = false;
      try {
        keepOpen = (await onConfirm(values, dialog)) === false;
      } finally {
        modal.setBusy(false);
      }
      if (!keepOpen) {
        modal.close();
      }
    },
  });

  const dialog = {
    form,
    close: () => modal.close({ force: true }),
    showError: (error) => form.showError(error),
  };

  modal = openModal({ title, content: form.el, size });
  if (fields.length === 0) {
    // Nothing to type: start on Cancel so that Enter cannot confirm a destructive action by accident.
    form.el.querySelector('.form__actions .btn--secondary')?.focus();
  }
  return dialog;
}
