// Toast messages for the result of an action.
// Success and information go to a polite live region (role="status"); failures and emergencies
// go to an assertive one (role="alert"), so screen readers announce them.

import { h } from '../../core/dom.js';
import { button, iconButton } from './button.js';
import { icon } from './icons.js';

const DURATION_MS = { success: 5000, info: 6000, error: 9000 };
const ICON = { success: 'check', info: 'info', error: 'alert' };

// At most this many toasts are on screen. Live notifications can arrive several at a time; a
// taller pile would cover the page. The ones that make room remain in the notification bell.
const MAX_ON_SCREEN = 3;

export function createToaster() {
  const polite = h('div', { class: 'toasts__region', role: 'status', 'aria-live': 'polite' });
  const assertive = h('div', { class: 'toasts__region', role: 'alert', 'aria-live': 'assertive' });
  const element = h('div', { class: 'toasts' }, polite, assertive);
  const timers = new Set();
  const onScreen = []; // oldest first: { sticky, dismiss }

  /** Removes the oldest toasts beyond the limit; those that stay until closed go last. */
  function makeRoomFor(newest) {
    while (onScreen.length > MAX_ON_SCREEN) {
      const older = onScreen.filter((entry) => entry !== newest);
      (older.find((entry) => !entry.sticky) ?? older[0]).dismiss();
    }
  }

  /**
   * @param tone     'success' | 'info' | 'error'
   * @param options  { actionLabel, onAction, sticky, urgent } - an optional button inside the toast;
   *                 sticky toasts stay until closed; urgent ones are announced immediately
   */
  function show(tone, message, { actionLabel = null, onAction = null, sticky = false, urgent = tone === 'error' } = {}) {
    let timer = null;
    const entry = { sticky, dismiss: null };
    const dismiss = () => {
      if (timer) {
        clearTimeout(timer);
        timers.delete(timer);
      }
      toast.remove();
      const index = onScreen.indexOf(entry);
      if (index !== -1) {
        onScreen.splice(index, 1);
      }
    };
    entry.dismiss = dismiss;
    const toast = h(
      'div',
      { class: `toast toast--${tone}` },
      h('span', { class: 'toast__icon' }, icon(ICON[tone] ?? 'info', { size: 16 })),
      h('p', { class: 'toast__message' }, message),
      actionLabel
        ? button({
            label: actionLabel,
            size: 'sm',
            variant: 'secondary',
            onClick: () => {
              dismiss();
              onAction?.();
            },
          })
        : null,
      iconButton({ iconName: 'close', label: 'Dismiss message', size: 14, onClick: dismiss }),
    );
    (urgent ? assertive : polite).appendChild(toast);
    if (!sticky) {
      timer = setTimeout(dismiss, DURATION_MS[tone] ?? DURATION_MS.info);
      timers.add(timer);
    }
    onScreen.push(entry);
    makeRoomFor(entry);
    return dismiss;
  }

  return {
    el: element,
    success: (message, options) => show('success', message, options),
    info: (message, options) => show('info', message, options),
    error: (message, options) => show('error', message, options),
    /** Removes every toast and its timer (used when the application shuts down). */
    clear() {
      timers.forEach((timer) => clearTimeout(timer));
      timers.clear();
      onScreen.length = 0;
      polite.replaceChildren();
      assertive.replaceChildren();
    },
  };
}
