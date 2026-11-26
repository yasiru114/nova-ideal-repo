// Buttons.
//
// Double-click protection lives here: when a click handler returns a promise (a request is in
// flight), the button is disabled and marked busy until that promise settles.

import { h } from '../../core/dom.js';
import { icon } from './icons.js';

/** Disables or re-enables a button and tells assistive technology it is working. */
export function setButtonBusy(element, busy) {
  element.disabled = busy;
  element.classList.toggle('is-busy', busy);
  if (busy) {
    element.setAttribute('aria-busy', 'true');
  } else {
    element.removeAttribute('aria-busy');
  }
}

/**
 * @param label     visible text
 * @param onClick   handler; may return a promise, the button stays disabled until it settles
 * @param variant   'primary' | 'secondary' | 'danger' | 'danger-outline' | 'ghost'
 * @param size      'md' | 'sm'
 * @param iconName  optional icon shown before the label
 * @param ariaLabel accessible name when the visible label alone is ambiguous ("Suspend" in a table row)
 */
export function button({
  label,
  onClick,
  variant = 'secondary',
  size = 'md',
  iconName = null,
  type = 'button',
  disabled = false,
  ariaLabel = null,
  title = null,
  className = '',
}) {
  const element = h(
    'button',
    {
      type,
      class: ['btn', `btn--${variant}`, size === 'sm' && 'btn--sm', className],
      disabled,
      'aria-label': ariaLabel,
      title,
    },
    iconName ? icon(iconName, { size: size === 'sm' ? 14 : 16 }) : null,
    h('span', { class: 'btn__label' }, label),
  );

  if (onClick) {
    element.addEventListener('click', (event) => {
      if (element.disabled) {
        return;
      }
      const result = onClick(event);
      if (result && typeof result.then === 'function') {
        setButtonBusy(element, true);
        const done = () => {
          // The page may have re-rendered while the request ran; only touch a button still on screen.
          if (element.isConnected) {
            setButtonBusy(element, false);
          }
        };
        // A rejection here is a bug (controllers handle API errors themselves), so after
        // re-enabling the button it is passed on to the global error handler.
        result.then(done, (error) => {
          done();
          throw error;
        });
      }
    });
  }
  return element;
}

/** A square button that shows only an icon. The label is required: it is the accessible name. */
export function iconButton({ iconName, label, onClick, className = '', size = 18, disabled = false }) {
  const element = button({ label: '', onClick, variant: 'ghost', className: `btn--icon ${className}`, ariaLabel: label, title: label, disabled });
  element.replaceChildren(icon(iconName, { size }));
  return element;
}

/** A link that looks like a button, for navigation inside the console. */
export function linkButton({ label, href, variant = 'secondary', size = 'md', iconName = null, className = '', ariaLabel = null }) {
  return h(
    'a',
    { href, class: ['btn', `btn--${variant}`, size === 'sm' && 'btn--sm', className], 'aria-label': ariaLabel },
    iconName ? icon(iconName, { size: 16 }) : null,
    h('span', { class: 'btn__label' }, label),
  );
}
