// Top bar: menu button (tablet width), live-connection indicator, notification bell, account menu.

import { h, setChildren, uniqueId, visuallyHidden } from '../../core/dom.js';
import { avatar, emailText } from './ui.js';
import { iconButton } from './button.js';
import { icon } from './icons.js';

const CONNECTION = {
  live: { text: 'Live', tone: 'live', title: 'Live updates are connected' },
  connecting: { text: 'Connecting…', tone: 'waiting', title: 'Connecting to live updates' },
  reconnecting: { text: 'Reconnecting…', tone: 'waiting', title: 'Live updates were interrupted. Trying again; pages refresh on a timer meanwhile.' },
  offline: { text: 'Not connected', tone: 'off', title: 'Live updates are not connected' },
};

/**
 * @param user    { fullName, email }
 * @param events  { onSignOut, onChangePassword, onOpenNotifications }
 */
export function createTopbar({ user, events, onToggleMenu }) {
  const menuButton = iconButton({ iconName: 'menu', label: 'Open menu', className: 'topbar__menu', onClick: onToggleMenu });
  menuButton.setAttribute('aria-controls', 'sidebar');
  menuButton.setAttribute('aria-expanded', 'false');

  const connectionText = h('span', { class: 'connection__text' });
  const connection = h('div', { class: 'connection', role: 'status' }, h('span', { class: 'connection__dot', 'aria-hidden': 'true' }), visuallyHidden('Live updates: '), connectionText);

  const unreadBadge = h('span', { class: 'bell__count', hidden: true });
  const bell = h(
    'button',
    { type: 'button', class: 'btn btn--ghost btn--icon bell', onClick: () => events.onOpenNotifications() },
    icon('bell', { size: 18 }),
    unreadBadge,
  );
  bell.setAttribute('aria-label', 'Notifications');

  // Account menu: a button that discloses two actions.
  // Choosing an action closes the menu, which hides the item that was pressed. The focus moves to
  // the account button first, so a dialog the action opens can return it to a visible control.
  const choose = (action) => {
    setAccountOpen(false);
    accountButton.focus();
    action();
  };
  const menuId = uniqueId('account-menu');
  const accountButton = h(
    'button',
    { type: 'button', class: 'account__button', 'aria-expanded': 'false', 'aria-controls': menuId },
    avatar(user.fullName, { size: 'sm' }),
    h('span', { class: 'account__name' }, h('span', { class: 'account__full-name' }, user.fullName), h('span', { class: 'account__role' }, 'Administrator')),
    icon('chevron-down', { size: 14 }),
  );
  const accountMenu = h(
    'div',
    { class: 'account__menu', id: menuId, hidden: true },
    h('p', { class: 'account__email' }, emailText(user.email)),
    h('button', { type: 'button', class: 'account__item', onClick: () => choose(() => events.onChangePassword()) }, icon('lock', { size: 16 }), 'Change password'),
    h('button', { type: 'button', class: 'account__item account__item--danger', onClick: () => choose(() => events.onSignOut()) }, icon('sign-out', { size: 16 }), 'Sign out'),
  );
  const account = h('div', { class: 'account' }, accountButton, accountMenu);

  function setAccountOpen(open) {
    accountMenu.hidden = !open;
    accountButton.setAttribute('aria-expanded', String(open));
  }
  accountButton.addEventListener('click', () => setAccountOpen(accountMenu.hidden));
  account.addEventListener('keydown', (event) => {
    if (event.key === 'Escape' && !accountMenu.hidden) {
      event.stopPropagation();
      setAccountOpen(false);
      accountButton.focus();
    }
  });
  account.addEventListener('focusout', (event) => {
    if (!account.contains(event.relatedTarget)) {
      setAccountOpen(false);
    }
  });

  const title = h('p', { class: 'topbar__title' });
  const element = h('header', { class: 'topbar' }, menuButton, title, h('div', { class: 'topbar__tools' }, connection, bell, account));

  return {
    el: element,

    setPageTitle(text) {
      title.textContent = text;
    },

    setMenuExpanded(open) {
      menuButton.setAttribute('aria-expanded', String(open));
      menuButton.setAttribute('aria-label', open ? 'Close menu' : 'Open menu');
    },

    focusMenuButton() {
      menuButton.focus();
    },

    /** status: 'live' | 'connecting' | 'reconnecting' | 'offline' */
    setConnection(status) {
      const state = CONNECTION[status] ?? CONNECTION.offline;
      connection.className = `connection connection--${state.tone}`;
      connection.title = state.title;
      connectionText.textContent = state.text;
    },

    setUnreadCount(count) {
      unreadBadge.hidden = count <= 0;
      setChildren(unreadBadge, count > 99 ? '99+' : String(count));
      bell.setAttribute('aria-label', count > 0 ? `Notifications, ${count} unread` : 'Notifications');
    },
  };
}
