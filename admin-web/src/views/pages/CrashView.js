// "Something went wrong" panel for unexpected JavaScript errors. It covers the page so that a
// half-working screen is never mistaken for a working one.

import { h } from '../../core/dom.js';
import { button } from '../components/button.js';
import { icon } from '../components/icons.js';

/**
 * @param detail     short technical description (the error's message), shown as plain text
 * @param onReload   reloads the application
 * @param onDismiss  hides the panel and carries on
 */
export function createCrashView({ detail, onReload, onDismiss }) {
  const reload = button({ label: 'Reload', variant: 'primary', iconName: 'refresh', onClick: onReload });
  const dismiss = button({ label: 'Dismiss', variant: 'secondary', onClick: onDismiss });
  const element = h(
    'div',
    { class: 'crash', role: 'alertdialog', 'aria-modal': 'true', 'aria-labelledby': 'crash-title', 'aria-describedby': 'crash-message' },
    h(
      'div',
      { class: 'crash__panel' },
      h('div', { class: 'full-state__icon full-state__icon--danger' }, icon('alert', { size: 28 })),
      h('h1', { class: 'full-state__title', id: 'crash-title' }, 'Something went wrong'),
      h('p', { class: 'full-state__message', id: 'crash-message' }, 'The console ran into an unexpected problem. Reload the page to continue. If you were in the middle of an action, check whether it was saved before repeating it.'),
      detail ? h('p', { class: 'crash__detail' }, 'Technical detail: ', h('code', null, detail)) : null,
      h('div', { class: 'full-state__actions' }, dismiss, reload),
    ),
  );

  // The panel is modal: Tab moves between its two buttons only, and Escape dismisses it.
  element.addEventListener('keydown', (event) => {
    if (event.key === 'Escape') {
      event.preventDefault();
      onDismiss();
    } else if (event.key === 'Tab') {
      event.preventDefault();
      (document.activeElement === reload ? dismiss : reload).focus();
    }
  });
  return { el: element, focus: () => reload.focus() };
}
