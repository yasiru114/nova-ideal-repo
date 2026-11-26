// Shown when the server refuses to let this account read a page (HTTP 403).

import { h } from '../../core/dom.js';
import { routeHref } from '../../core/router.js';
import { linkButton } from '../components/button.js';
import { icon } from '../components/icons.js';

export function createAccessDeniedView({ message = null } = {}) {
  const element = h(
    'section',
    { class: 'full-state', role: 'alert' },
    h('div', { class: 'full-state__icon full-state__icon--danger' }, icon('lock', { size: 28 })),
    h('p', { class: 'full-state__code' }, 'Error 403'),
    h('h1', { class: 'full-state__title', tabindex: '-1' }, 'Access denied'),
    h('p', { class: 'full-state__message' }, message || 'You do not have permission to open this page.'),
    h('p', { class: 'full-state__hint' }, 'This console is for NovaSys administrators. If your role changed, sign out and sign in again.'),
    h('div', { class: 'full-state__actions' }, linkButton({ label: 'Back to overview', href: routeHref('/overview'), variant: 'primary' })),
  );
  return { el: element };
}
