// Status chips. A status is always written as text; the colour only reinforces it.

import { h } from '../../core/dom.js';
import { humanize } from '../../core/format.js';

// tone: success (green), info (teal), warning (amber), danger (red), neutral (grey)
const TONES = {
  verification: { PENDING_DOCUMENTS: 'neutral', UNDER_REVIEW: 'warning', APPROVED: 'success', REJECTED: 'danger' },
  account: { ACTIVE: 'success', DISABLED: 'danger' },
  vehicle: { ACTIVE: 'success', MAINTENANCE: 'warning', INACTIVE: 'neutral' },
  trip: { SCHEDULED: 'neutral', IN_PROGRESS: 'info', COMPLETED: 'success', CANCELLED: 'danger' },
  attendance: { EXPECTED: 'neutral', BOARDED: 'info', DROPPED_OFF: 'success', ABSENT: 'warning', NO_SHOW: 'danger' },
  invoice: { UNPAID: 'warning', PAID: 'success', OVERDUE: 'danger', CANCELLED: 'neutral' },
  payment: { SUCCESS: 'success', FAILED: 'danger' },
  payout: { SCHEDULED: 'warning', PAID: 'success' },
  sos: { ACTIVE: 'danger', ACKNOWLEDGED: 'warning', RESOLVED: 'success', CANCELLED: 'neutral' },
  ticket: { OPEN: 'warning', IN_PROGRESS: 'info', RESOLVED: 'success', REJECTED: 'danger', CLOSED: 'neutral' },
  document: { PENDING: 'warning', APPROVED: 'success', REJECTED: 'danger', MISSING: 'neutral' },
  assignment: { ACTIVE: 'success', ENDED: 'neutral' },
  location: { LIVE: 'success', STALE: 'warning', NONE: 'neutral' },
  geofence: { APPROACHING: 'info', ENTER: 'success', EXIT: 'neutral' },
};

// Wording where the raw code would read badly.
const LABELS = {
  verification: { PENDING_DOCUMENTS: 'Awaiting documents', UNDER_REVIEW: 'Under review' },
  attendance: { NO_SHOW: 'Not present', DROPPED_OFF: 'Dropped off' },
  ticket: { REJECTED: 'Declined' },
  sos: { ACTIVE: 'Open' },
  payment: { SUCCESS: 'Successful' },
  payout: { SCHEDULED: 'Awaiting payment' },
  document: { PENDING: 'Awaiting review', MISSING: 'Not uploaded' },
  location: { LIVE: 'Live', STALE: 'GPS stale', NONE: 'No location yet' },
  geofence: { APPROACHING: 'Approaching', ENTER: 'Arrived', EXIT: 'Left' },
};

export function statusLabel(domain, code) {
  return LABELS[domain]?.[code] ?? humanize(code);
}

/**
 * @param domain which kind of status this is ('trip', 'invoice', 'sos' ...); the same code can
 *               mean different things (ACTIVE is good for an account and bad for an SOS alert)
 * @param code   the status code from the API
 * @param label  optional text to show instead of the default wording
 */
export function statusChip(domain, code, label = null) {
  const tone = TONES[domain]?.[code] ?? 'neutral';
  return h(
    'span',
    { class: `chip chip--${tone}` },
    h('span', { class: 'chip__dot', 'aria-hidden': 'true' }),
    label ?? statusLabel(domain, code),
  );
}

/** A chip with free text and an explicit tone, for labels that are not API statuses. */
export function chip(text, tone = 'neutral') {
  return h('span', { class: `chip chip--${tone}` }, text);
}
