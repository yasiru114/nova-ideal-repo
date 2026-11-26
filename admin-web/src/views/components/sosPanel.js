// List of open SOS alerts with the two responses an administrator can give.

import { h } from '../../core/dom.js';
import { formatDateTime, humanize, plural, timeAgo } from '../../core/format.js';
import { button } from './button.js';
import { icon } from './icons.js';
import { statusChip } from './statusChip.js';
import { detailList } from './ui.js';

/**
 * @param alerts  SosDto[] with an added `typeLabel` ("Vehicle breakdown")
 * @param events  { onAcknowledge(alert), onResolve(alert), onLocate(alert) }
 */
export function sosAlertList(alerts, events, now = Date.now()) {
  return h(
    'ul',
    { class: 'sos-list', 'aria-label': 'Open SOS alerts' },
    alerts.map((alert) => {
      const hasPosition = Number.isFinite(alert.latitude) && Number.isFinite(alert.longitude);
      return h(
        'li',
        { class: ['sos', alert.status === 'ACTIVE' && 'sos--active'] },
        h(
          'div',
          { class: 'sos__head' },
          h('span', { class: 'sos__icon', 'aria-hidden': 'true' }, icon('alert', { size: 18 })),
          h('div', { class: 'sos__titles' }, h('h3', { class: 'sos__title' }, `${alert.typeLabel}: ${alert.driverName}`), h('p', { class: 'sos__time' }, `Raised ${timeAgo(alert.createdAt, now)} (${formatDateTime(alert.createdAt)})`)),
          statusChip('sos', alert.status),
        ),
        alert.message ? h('p', { class: 'sos__message' }, `Driver's message: ${alert.message}`) : null,
        detailList(
          [
            { label: 'Vehicle', value: alert.vehicleRegistrationNo },
            { label: 'Driver phone', value: alert.driverPhone ? h('a', { href: `tel:${alert.driverPhone}` }, alert.driverPhone) : null },
            { label: 'Trip', value: alert.tripType ? `${humanize(alert.tripType)} trip` : null },
            { label: 'Students on board', value: plural(alert.studentsOnBoard ?? 0, 'student') },
            { label: 'Parents notified', value: alert.parentsNotified ? 'Yes' : 'Not yet (they are told when you acknowledge)' },
            alert.acknowledgedByName ? { label: 'Acknowledged by', value: `${alert.acknowledgedByName}, ${formatDateTime(alert.acknowledgedAt)}` } : null,
          ],
          { columns: 3 },
        ),
        h(
          'div',
          { class: 'sos__actions' },
          hasPosition ? button({ label: 'Show on map', size: 'sm', iconName: 'live', ariaLabel: `Show the alert from ${alert.driverName} on the map`, onClick: () => events.onLocate(alert) }) : null,
          alert.status === 'ACTIVE'
            ? button({ label: 'Acknowledge', size: 'sm', variant: 'primary', iconName: 'check', ariaLabel: `Acknowledge the alert from ${alert.driverName}`, onClick: () => events.onAcknowledge(alert) })
            : null,
          button({ label: 'Resolve', size: 'sm', variant: 'danger', ariaLabel: `Resolve the alert from ${alert.driverName}`, onClick: () => events.onResolve(alert) }),
        ),
      );
    }),
  );
}
