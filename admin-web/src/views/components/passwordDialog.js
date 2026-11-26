// Dialog for changing the signed-in administrator's password.

import { h } from '../../core/dom.js';
import { openFormDialog } from './formDialog.js';

/**
 * @param passwordProblem  (password) => message | null, the password rule (owned by AuthModel)
 * @param onSubmit         ({ currentPassword, newPassword }, form) => promise<boolean>;
 *                         the dialog closes when it resolves to true
 */
export function openPasswordDialog({ passwordProblem, onSubmit }) {
  return openFormDialog({
    title: 'Change password',
    size: 'sm',
    form: {
      label: 'Change password',
      submitLabel: 'Change password',
      intro: h(
        'p',
        { class: 'form__intro' },
        'Use 8 to 72 characters with at least one letter and one number. You stay signed in here; every other device signed in to this account is signed out.',
      ),
      fields: [
        { name: 'currentPassword', label: 'Current password', type: 'password', required: true, requiredMessage: 'Enter your current password', autocomplete: 'current-password' },
        {
          name: 'newPassword',
          label: 'New password',
          type: 'password',
          required: true,
          requiredMessage: 'Enter a new password',
          autocomplete: 'new-password',
          validate: (value) => passwordProblem(value),
        },
        {
          name: 'confirmPassword',
          label: 'Repeat the new password',
          type: 'password',
          required: true,
          requiredMessage: 'Repeat the new password',
          autocomplete: 'new-password',
          validate: (value, values) => (value === values.newPassword ? null : 'The two new passwords do not match'),
        },
      ],
      validate: (values) => (values.newPassword && values.newPassword === values.currentPassword ? { newPassword: 'Choose a password different from the current one' } : {}),
    },
    onSubmit: (values, form) => onSubmit({ currentPassword: values.currentPassword, newPassword: values.newPassword }, form),
  });
}
