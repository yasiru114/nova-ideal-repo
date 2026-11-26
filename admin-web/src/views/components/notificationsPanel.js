// Drawer that lists the administrator's own notifications.

import { h } from '../../core/dom.js';
import { formatDateTime, humanize, timeAgo } from '../../core/format.js';
import { routeHref } from '../../core/router.js';
import { button } from './button.js';
import { icon } from './icons.js';
import { openModal } from './modal.js';
import { createRegion } from './states.js';
import { chip } from './statusChip.js';

const TYPE_TONE = { EMERGENCY: 'danger', VERIFICATION: 'warning', SUPPORT: 'info', PAYMENT: 'success' };

/**
 * Opens the drawer in its loading state and returns a handle:
 * { showList(notifications), showError(error, onRetry), isOpen(), close() }.
 *
 * A notification may carry `link`: { path, query, label }, the page that shows what it is about.
 * Its whole card then works as that link.
 *
 * @param events  { onOpen(notification), onMarkRead(notification), onMarkAllRead(), onClose() }
 *                onOpen is called when the administrator follows a notification's link
 */
export function openNotificationsPanel({ events }) {
  const region = createRegion({ loading: 'list', label: 'Loading notifications' });
  const markAll = button({ label: 'Mark all as read', size: 'sm', iconName: 'check', onClick: () => events.onMarkAllRead() });
  markAll.hidden = true;
  region.showLoading();

  const modal = openModal({
    title: 'Notifications',
    subtitle: 'Messages sent to your administrator account',
    variant: 'drawer',
    size: 'md',
    content: [h('div', { class: 'notifications__tools' }, markAll), region.el],
    onClose: () => events.onClose?.(),
  });

  function item(notification) {
    const { link } = notification;
    return h(
      'li',
      { class: ['notification', !notification.read && 'is-unread', link && 'notification--link'] },
      h(
        'div',
        { class: 'notification__head' },
        chip(humanize(notification.type), TYPE_TONE[notification.type] ?? 'neutral'),
        notification.read ? null : chip('Unread', 'info'),
        h('time', { class: 'notification__time', datetime: notification.createdAt, title: formatDateTime(notification.createdAt) }, timeAgo(notification.createdAt)),
      ),
      h('p', { class: 'notification__title' }, notification.title),
      h('p', { class: 'notification__message' }, notification.message),
      h(
        'div',
        { class: 'notification__actions' },
        // A real link (it can be copied or opened in another tab). A plain click is handed to the
        // controller, which closes this drawer before going to the page.
        link
          ? h(
              'a',
              {
                class: 'notification__open',
                href: routeHref(link.path, link.query),
                'aria-label': `${link.label}: ${notification.title}`,
                onClick: (event) => {
                  event.preventDefault();
                  events.onOpen(notification);
                },
              },
              link.label,
              icon('arrow-right', { size: 14 }),
            )
          : null,
        notification.read
          ? null
          : button({ label: 'Mark as read', size: 'sm', variant: 'ghost', ariaLabel: `Mark as read: ${notification.title}`, onClick: () => events.onMarkRead(notification) }),
      ),
    );
  }

  return {
    isOpen: modal.isOpen,
    close: () => modal.close({ force: true }),

    showList(notifications) {
      markAll.hidden = !notifications.some((notification) => !notification.read);
      if (notifications.length === 0) {
        region.showEmpty({
          title: 'No notifications yet',
          message: 'Emergency alerts, new driver applications and support tickets addressed to you will be listed here.',
          iconName: 'bell',
        });
        return;
      }
      region.show(h('ul', { class: 'notifications' }, notifications.map(item)));
    },

    showError(error, onRetry) {
      markAll.hidden = true;
      region.showError(error, onRetry);
    },
  };
}
