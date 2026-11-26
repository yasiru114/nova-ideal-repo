// Controller of the application shell: sidebar badges, the top bar (live indicator, notification
// bell, account menu) and the banners. Unlike page controllers it lives for the whole signed-in
// session; app.js creates it at sign-in and disposes it at sign-out.

import { API_BASE_URL } from '../config.js';
import { AuthModel, passwordProblem } from '../models/AuthModel.js';
import { DashboardModel } from '../models/DashboardModel.js';
import { NotificationModel, addNotification, unreadCountOf } from '../models/NotificationModel.js';
import { sosTypeLabel } from '../models/SosModel.js';
import { navigation, notificationLink } from '../routes.js';
import { createShellView } from '../views/components/layout.js';
import { openNotificationsPanel } from '../views/components/notificationsPanel.js';
import { openPasswordDialog } from '../views/components/passwordDialog.js';
import { BaseController } from './BaseController.js';

const REFRESH_MS = 60_000;

export class ShellController extends BaseController {
  start() {
    this.notifications = null; // loaded when the drawer is first opened
    this.unread = 0;
    this.panel = null;

    this.view = createShellView({
      navigation,
      user: AuthModel.currentUser(),
      apiBaseUrl: API_BASE_URL,
      events: {
        onSignOut: () => AuthModel.signOut(),
        onChangePassword: () => this.changePassword(),
        onOpenNotifications: () => this.openNotifications(),
      },
    });
    this.mount(this.view);

    // Live connection: the indicator, and the two streams the shell itself listens to.
    this.onDispose(this.realtime.onStatus((status) => this.view.topbar.setConnection(status)));
    this.onDispose(this.realtime.onRefused(() => this.checkSession()));
    this.subscribe('/topic/admin/live', (event) => this.onLiveEvent(event));
    this.subscribe('/user/queue/notifications', (notification) => this.onNotification(notification));
    this.onReconnect(() => this.refresh());

    // Offline banner, driven by the browser.
    this.view.setOffline(globalThis.navigator?.onLine === false);
    this.listen(window, 'offline', () => this.view.setOffline(true));
    this.listen(window, 'online', () => {
      this.view.setOffline(false);
      this.refresh();
    });

    this.every(REFRESH_MS, () => this.refresh());
    this.refresh();
  }

  /** The element page controllers render into. */
  pageOutlet() {
    return this.view.outlet;
  }

  /** Called by app.js after every navigation. */
  showPage(route) {
    this.view.setActivePage(route.page);
    this.view.topbar.setPageTitle(route.title ?? '');
  }

  focusPage() {
    this.view.focusPage();
  }

  refresh() {
    this.loadBadges();
    this.loadUnreadCount();
  }

  // ---- sidebar badges

  /** Counters next to the sidebar links. A failure is not shown: the pages show their own errors. */
  async loadBadges() {
    try {
      const { badges } = await DashboardModel.load();
      if (!this.disposed) {
        this.view.setBadges({ live: badges.activeSos, verification: badges.pendingVerifications, support: badges.openTickets });
      }
    } catch (error) {
      this.sessionEnded(error);
    }
  }

  onLiveEvent(event) {
    if (event.type !== 'SOS_RAISED' && event.type !== 'SOS_UPDATED') {
      return;
    }
    this.soon('badges', () => this.loadBadges());
    if (event.type === 'SOS_RAISED') {
      const alert = event.payload ?? {};
      this.toast.error(`SOS: ${sosTypeLabel(alert.sosType)} reported by ${alert.driverName ?? 'a driver'}.`, {
        sticky: true,
        actionLabel: 'Open live trips',
        onAction: () => this.router.navigate('/live'),
      });
    }
  }

  /** The WebSocket was refused, usually because the token expired; a REST call confirms it (401 ends the session). */
  async checkSession() {
    try {
      await AuthModel.me();
    } catch (error) {
      this.sessionEnded(error);
    }
  }

  // ---- notifications

  setUnread(count) {
    this.unread = Math.max(0, count);
    this.view.topbar.setUnreadCount(this.unread);
  }

  async loadUnreadCount() {
    try {
      const count = await NotificationModel.unreadCount();
      if (!this.disposed) {
        this.setUnread(count);
      }
    } catch (error) {
      this.sessionEnded(error);
    }
  }

  /** A notification pushed over the WebSocket. */
  onNotification(notification) {
    if (!notification || notification.id === undefined) {
      return;
    }
    if (this.notifications) {
      this.notifications = addNotification(this.notifications, notification);
      this.setUnread(unreadCountOf(this.notifications));
    } else {
      this.setUnread(this.unread + 1);
    }
    this.showNotifications();
    this.toast.info(`${notification.title}: ${notification.message}`, {
      urgent: notification.type === 'EMERGENCY',
      actionLabel: this.panel ? null : 'View',
      onAction: () => this.openNotifications(),
    });
  }

  openNotifications() {
    if (this.panel) {
      return;
    }
    this.panel = openNotificationsPanel({
      events: {
        onOpen: (notification) => this.followNotification(notification),
        onMarkRead: (notification) => this.markRead(notification),
        onMarkAllRead: () => this.markAllRead(),
        onClose: () => {
          this.panel = null;
        },
      },
    });
    this.loadNotifications();
  }

  async loadNotifications() {
    const panel = this.panel;
    try {
      const notifications = await NotificationModel.list();
      if (this.disposed) {
        return;
      }
      this.notifications = notifications;
      this.setUnread(unreadCountOf(notifications));
      this.showNotifications();
    } catch (error) {
      if (!this.sessionEnded(error) && !this.disposed && panel === this.panel) {
        panel?.showError(error, () => this.loadNotifications());
      }
    }
  }

  /** Each notification is shown with the address of the page it is about (see routes.js). */
  showNotifications() {
    if (this.panel && this.notifications) {
      this.panel.showList(this.notifications.map((notification) => ({ ...notification, link: notificationLink(notification) })));
    }
  }

  /**
   * The administrator followed a notification's link: the drawer gets out of the way, the
   * notification counts as read, and the page it is about opens.
   */
  followNotification(notification) {
    this.panel?.close();
    if (!notification.read) {
      this.markRead(notification);
    }
    this.router.navigate(notification.link.path, { query: notification.link.query });
  }

  markRead(notification) {
    return this.perform(() => NotificationModel.markRead(notification.id), {
      onSuccess: () => {
        this.notifications = this.notifications.map((item) => (item.id === notification.id ? { ...item, read: true } : item));
        this.setUnread(unreadCountOf(this.notifications));
        this.showNotifications();
      },
    });
  }

  markAllRead() {
    return this.perform(() => NotificationModel.markAllRead(), {
      success: 'All notifications marked as read.',
      onSuccess: () => {
        this.notifications = this.notifications.map((item) => ({ ...item, read: true }));
        this.setUnread(0);
        this.showNotifications();
      },
    });
  }

  // ---- account

  changePassword() {
    openPasswordDialog({
      passwordProblem,
      onSubmit: (values, form) =>
        this.perform(() => AuthModel.changePassword(values), {
          form,
          success: 'Your password has been changed. Other devices signed in to this account have been signed out.',
        }),
    });
  }
}
