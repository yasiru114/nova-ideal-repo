// The administrator's own notifications, and broadcasts to parents and drivers.

import { apiPath, http } from '../core/http.js';

export const AUDIENCES = [
  { value: 'ALL', label: 'Everyone', description: 'Parents and drivers' },
  { value: 'PARENTS', label: 'Parents', description: 'Every active parent account' },
  { value: 'DRIVERS', label: 'Drivers', description: 'Every active driver account' },
];

export const BROADCAST_LIMITS = { title: 150, message: 1000 };

/**
 * How many people each audience reaches: active accounts only, the same rule the server applies
 * when it sends. Used to show the numbers before the administrator confirms.
 */
export function audienceSizes(parents, drivers) {
  const activeParents = parents.filter((parent) => parent.status === 'ACTIVE').length;
  const activeDrivers = drivers.filter((driver) => driver.accountStatus === 'ACTIVE').length;
  return { ALL: activeParents + activeDrivers, PARENTS: activeParents, DRIVERS: activeDrivers };
}

/** Client-side checks that mirror the server's rules. Returns { field: message } (empty when valid). */
export function validateBroadcast({ audience, title, message }) {
  const problems = {};
  if (!AUDIENCES.some((option) => option.value === audience)) {
    problems.audience = 'Choose who receives this';
  }
  const trimmedTitle = String(title ?? '').trim();
  if (!trimmedTitle) {
    problems.title = 'Enter a title';
  } else if (trimmedTitle.length > BROADCAST_LIMITS.title) {
    problems.title = `The title can be at most ${BROADCAST_LIMITS.title} characters`;
  }
  const trimmedMessage = String(message ?? '').trim();
  if (!trimmedMessage) {
    problems.message = 'Enter a message';
  } else if (trimmedMessage.length > BROADCAST_LIMITS.message) {
    problems.message = `The message can be at most ${BROADCAST_LIMITS.message} characters`;
  }
  return problems;
}

/** Adds a notification that arrived over WebSocket to the list (newest first, no duplicates). */
export function addNotification(notifications, incoming) {
  if (!incoming || notifications.some((item) => item.id === incoming.id)) {
    return notifications;
  }
  return [incoming, ...notifications];
}

export function unreadCountOf(notifications) {
  return notifications.filter((item) => !item.read).length;
}

export const NotificationModel = {
  /** The signed-in administrator's latest notifications, newest first. */
  list() {
    return http.get('/api/notifications');
  },

  async unreadCount() {
    const response = await http.get('/api/notifications/unread-count');
    return response?.count ?? 0;
  },

  markRead(id) {
    return http.put(apiPath`/api/notifications/${id}/read`);
  },

  markAllRead() {
    return http.put('/api/notifications/read-all');
  },

  /** Sends one message to an audience. Returns { count } - the number of recipients. */
  broadcast({ audience, title, message }) {
    return http.post('/api/admin/notifications/broadcast', {
      audience,
      title: title.trim(),
      message: message.trim(),
    });
  },
};
