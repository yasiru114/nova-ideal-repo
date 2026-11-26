// Emergency (SOS) alerts raised by drivers during a trip.

import { apiPath, http } from '../core/http.js';

const OPEN_STATUSES = ['ACTIVE', 'ACKNOWLEDGED'];

export const SOS_TYPE_LABELS = {
  ACCIDENT: 'Accident',
  BREAKDOWN: 'Vehicle breakdown',
  CHILD_UNWELL: 'Child unwell',
  SECURITY_THREAT: 'Security threat',
  OTHER: 'Other emergency',
};

export function isOpenAlert(alert) {
  return OPEN_STATUSES.includes(alert?.status);
}

export function sosTypeLabel(type) {
  return SOS_TYPE_LABELS[type] ?? 'Emergency';
}

/**
 * Applies an SOS_RAISED or SOS_UPDATED event to the list of open alerts and returns a new list
 * (newest first). An alert that was resolved or cancelled leaves the list.
 */
export function applySosEvent(alerts, alert) {
  if (!alert || alert.id === null || alert.id === undefined) {
    return alerts;
  }
  const others = alerts.filter((item) => item.id !== alert.id);
  if (!isOpenAlert(alert)) {
    return others;
  }
  return [alert, ...others].sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)));
}

export const SosModel = {
  /** Open alerts only (ACTIVE or ACKNOWLEDGED), newest first. */
  open() {
    return http.get('/api/admin/sos', { query: { open: true } });
  },

  /** Tells the driver help is coming and notifies the parents of students on the trip. */
  acknowledge(id) {
    return http.post(apiPath`/api/admin/sos/${id}/acknowledge`);
  },

  resolve(id, resolution) {
    return http.post(apiPath`/api/admin/sos/${id}/resolve`, { resolution: resolution.trim() });
  },
};
