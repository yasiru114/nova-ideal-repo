// Shown for an address that is not a page of the console (404).

import { h } from '../../core/dom.js';
import { routeHref } from '../../core/router.js';
import { linkButton } from '../components/button.js';
import { icon } from '../components/icons.js';

/**
 * @param address   the address that was asked for, shown as plain text
 * @param signedIn  decides where the button leads
 */
export function createNotFoundView({ address, signedIn }) {
  const element = h(
    'section',
    { class: 'full-state' },
    h('div', { class: 'full-state__icon' }, icon('search', { size: 28 })),
    h('p', { class: 'full-state__code' }, 'Error 404'),
    h('h1', { class: 'full-state__title', tabindex: '-1' }, 'Page not found'),
    h('p', { class: 'full-state__message' }, 'There is no page at ', h('code', { class: 'full-state__address' }, address), ' in the admin console.'),
    h('p', { class: 'full-state__hint' }, 'The link may be out of date, or the address may have been typed incorrectly.'),
    h(
      'div',
      { class: 'full-state__actions' },
      signedIn
        ? linkButton({ label: 'Go to overview', href: routeHref('/overview'), variant: 'primary' })
        : linkButton({ label: 'Go to sign in', href: routeHref('/login'), variant: 'primary' }),
    ),
  );
  return { el: element };
}
