// Sign-in page.

import { h, setChildren } from '../../core/dom.js';
import { button } from '../components/button.js';
import { createForm } from '../components/form.js';
import { icon } from '../components/icons.js';
import { banner } from '../components/ui.js';

const NOTICES = {
  expired: { tone: 'warning', title: 'Your session has expired', message: 'Please sign in again. You will return to the page you were on.' },
};

/**
 * @param apiBaseUrl  address of the backend, shown when it cannot be reached
 * @param notice      'expired' or null
 * @param events      { onSubmit(values, form) => promise, onRetryServer() => promise }
 */
export function createLoginView({ apiBaseUrl, notice = null, events }) {
  const form = createForm({
    label: 'Sign in',
    submitLabel: 'Sign in',
    submitIcon: 'arrow-right',
    className: 'form--login',
    fields: [
      {
        name: 'identifier',
        label: 'Email address',
        type: 'email',
        required: true,
        requiredMessage: 'Enter your email address',
        autocomplete: 'username',
        placeholder: 'admin@novasys.lk',
        maxLength: 150,
        validate: (value) => (/^\S+@\S+\.\S+$/.test(value.trim()) ? null : 'Enter a valid email address, for example admin@novasys.lk'),
      },
      { name: 'password', label: 'Password', type: 'password', required: true, requiredMessage: 'Enter your password', autocomplete: 'current-password' },
      { name: 'remember', label: 'Keep me signed in on this computer', type: 'checkbox', hint: 'Leave this off on a shared computer: you are then signed out when the tab closes.' },
    ],
    onSubmit: (values, self) => events.onSubmit(values, self),
  });

  const serverStatus = h('div', { class: 'login__server', role: 'status' });
  const offlineBanner = h('div', { class: 'offline-banner offline-banner--card', role: 'status', hidden: true }, icon('offline', { size: 16 }), h('span', null, 'You are offline. Connect to the network to sign in.'));
  const noticeConfig = NOTICES[notice];

  const element = h(
    'div',
    { class: 'login' },
    h(
      'section',
      { class: 'login__brand', 'aria-label': 'About NovaSys' },
      h('div', { class: 'brand brand--large' }, h('span', { class: 'brand__mark', 'aria-hidden': 'true' }, 'N'), h('span', { class: 'brand__text' }, h('span', { class: 'brand__name' }, 'NovaSys'), h('span', { class: 'brand__tag' }, 'Smart School Transport'))),
      h('p', { class: 'login__headline' }, 'Every school trip, in one place.'),
      h(
        'ul',
        { class: 'login__points' },
        ['Follow every vehicle live and act on SOS alerts', 'Verify drivers and their documents', 'Manage students, routes, payments and support'].map((point) => h('li', null, icon('check', { size: 16 }), h('span', null, point))),
      ),
    ),
    h(
      'main',
      { class: 'login__main', id: 'main' },
      h(
        'div',
        { class: 'login__card' },
        h('h1', { class: 'login__title' }, 'Sign in to the admin console'),
        h('p', { class: 'login__subtitle' }, 'For NovaSys administrators only. Parents and drivers use the mobile app.'),
        noticeConfig ? banner({ tone: noticeConfig.tone, title: noticeConfig.title, message: noticeConfig.message, iconName: 'clock', live: true }) : null,
        offlineBanner,
        serverStatus,
        form.el,
      ),
    ),
  );

  return {
    el: element,
    form,

    focus() {
      form.focusFirst();
    },

    /** Shows or hides the "You are offline" strip (browser online/offline events). */
    setOffline(offline) {
      offlineBanner.hidden = !offline;
    },

    /** Shows whether the backend can be reached. state: 'checking' | 'up' | 'down' */
    setServerStatus(state, error = null) {
      if (state === 'checking') {
        setChildren(serverStatus, h('p', { class: 'login__checking' }, 'Checking the connection to the server…'));
      } else if (state === 'down') {
        setChildren(
          serverStatus,
          banner({
            tone: 'danger',
            title: 'Cannot reach the server',
            message: h('span', null, error?.message ?? 'The NovaSys server did not answer.', ' Configured address: ', h('code', null, apiBaseUrl), '. Check that the backend is running, then retry.'),
            iconName: 'offline',
            action: button({ label: 'Retry', size: 'sm', iconName: 'refresh', onClick: () => events.onRetryServer() }),
          }),
        );
      } else {
        setChildren(serverStatus);
      }
    },
  };
}
