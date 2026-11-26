// Activity log: the record of important operations (who did what, and when).

import { http } from '../core/http.js';

/** Distinct action codes of a list of entries, sorted, for the action filter. */
export function actionsOf(entries) {
  return [...new Set(entries.map((entry) => entry.action).filter(Boolean))].sort();
}

export function filterActivity(entries, { search = '', action = '' } = {}) {
  const needle = search.trim().toLowerCase();
  return entries.filter((entry) => {
    if (action && entry.action !== action) {
      return false;
    }
    if (!needle) {
      return true;
    }
    return [entry.actorName, entry.action, String(entry.action ?? '').replace(/_/g, ' '), entry.entityType, entry.details]
      .filter(Boolean)
      .join(' ')
      .toLowerCase()
      .includes(needle);
  });
}

/** Broadcasts sent earlier, taken from the activity log (there is no separate endpoint for them). */
export function recentBroadcasts(entries, limit = 5) {
  return entries.filter((entry) => entry.action === 'BROADCAST_NOTIFICATION').slice(0, limit);
}

export const ActivityModel = {
  /** The most recent entries, newest first (the server returns at most 300). */
  list() {
    return http.get('/api/admin/activity');
  },
};
