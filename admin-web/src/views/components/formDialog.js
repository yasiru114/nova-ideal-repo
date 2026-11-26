// A dialog that holds one form (edit a vehicle, add a school, change the password ...).

import { createForm } from './form.js';
import { openModal } from './modal.js';

/**
 * Opens the dialog and returns { form, modal, close() }.
 *
 * @param title     heading of the dialog
 * @param size      'sm' | 'md' | 'lg' | 'xl'
 * @param form      options for createForm (fields, submitLabel, validate, intro, className ...)
 * @param extra     optional node(s) shown above the form, for example a map
 * @param onSubmit  (values, form) => promise<boolean>. The dialog stays open and disabled while
 *                  the promise is pending and closes when it resolves to true.
 * @param onClose   called when the dialog has closed
 */
export function openFormDialog({ title, subtitle = null, size = 'md', form: formOptions, extra = null, onSubmit, onClose = null }) {
  let modal = null;
  const form = createForm({
    cancelLabel: 'Cancel',
    ...formOptions,
    onCancel: () => modal.close(),
    onSubmit: async (values) => {
      modal.setBusy(true);
      let done = false;
      try {
        done = await onSubmit(values, form);
      } finally {
        modal.setBusy(false);
      }
      if (done) {
        modal.close();
      }
    },
  });
  modal = openModal({ title, subtitle, size, content: [extra, form.el], onClose });
  return { form, modal, close: () => modal.close({ force: true }) };
}
