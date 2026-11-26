// Pieces used wherever a trip is shown: the roster, the ordered stops and the location label.

import { h } from '../../core/dom.js';
import { formatKm, formatMinutes, formatTime, humanize, plural, timeAgo } from '../../core/format.js';
import { icon } from './icons.js';
import { phasedStops, stopBadge, stopMeta } from './routeParts.js';
import { emptyState } from './states.js';
import { chip, statusChip } from './statusChip.js';

/** "Morning trip" / "Afternoon trip". */
export function tripTitle(trip) {
  return `${humanize(trip.tripType)} trip`;
}

/**
 * Says how fresh the vehicle's position is, in words and with a chip.
 * location: { state: 'live' | 'stale' | 'none' } as computed by the trip model.
 */
export function locationLabel(location, lastLocationAt, now = Date.now()) {
  if (location.state === 'none') {
    return h('span', { class: 'location location--none' }, statusChip('location', 'NONE'));
  }
  if (location.state === 'stale') {
    return h(
      'span',
      { class: 'location location--stale' },
      statusChip('location', 'STALE'),
      h('span', { class: 'location__age' }, `Last updated ${timeAgo(lastLocationAt, now)}`),
    );
  }
  return h('span', { class: 'location location--live' }, statusChip('location', 'LIVE'), h('span', { class: 'location__age' }, `Updated ${timeAgo(lastLocationAt, now)}`));
}

function attendanceTime(entry) {
  if (entry.status === 'DROPPED_OFF' && entry.droppedAt) {
    return `Dropped off ${formatTime(entry.droppedAt)}${entry.receivedBy ? `, received by ${entry.receivedBy}` : ''}`;
  }
  if (entry.status === 'BOARDED' && entry.boardedAt) {
    return `Boarded ${formatTime(entry.boardedAt)}`;
  }
  if (entry.status === 'ABSENT' && entry.absenceReason) {
    return `Reason: ${entry.absenceReason}`;
  }
  return null;
}

/** The students of a trip with their attendance status. roster: RosterEntry[] */
export function rosterList(roster) {
  if (!roster || roster.length === 0) {
    return emptyState({ title: 'No students on this trip', message: 'Students assigned to the driver for this trip are listed here with their attendance.', iconName: 'students' });
  }
  return h(
    'ul',
    { class: 'roster', 'aria-label': 'Students on this trip' },
    roster.map((entry) =>
      h(
        'li',
        { class: 'roster__item' },
        h(
          'div',
          { class: 'roster__who' },
          h('span', { class: 'roster__name' }, entry.studentName),
          h('span', { class: 'roster__meta' }, [entry.grade, entry.schoolName].filter(Boolean).join(' · ')),
          attendanceTime(entry) ? h('span', { class: 'roster__meta' }, attendanceTime(entry)) : null,
          entry.allergies || entry.medicalNotes ? h('span', { class: 'roster__health' }, icon('alert', { size: 14 }), `Health note: ${[entry.allergies, entry.medicalNotes].filter(Boolean).join('; ')}`) : null,
        ),
        h('div', { class: 'roster__status' }, statusChip('attendance', entry.status), entry.handoverIssue ? chip('Handover issue', 'danger') : null),
      ),
    ),
  );
}

function stopProgress(stop) {
  if (stop.next) {
    return chip('Next stop', 'info');
  }
  return stop.done ? chip('Done', 'success') : chip('To do', 'neutral');
}

/**
 * The stops of a trip in driving order, under their phases, each with the drive to it.
 * stops: the stops of the trip's plan (see tripPlan in the trip model): StopDto plus
 * `number`, `phase`, `leg` and `next`.
 */
export function stopList(stops) {
  if (!stops || stops.length === 0) {
    return emptyState({ title: 'No stops planned', message: 'The ordered pickup, school and drop-off stops of the trip are listed here.', iconName: 'routes' });
  }
  return phasedStops(stops, (stop) =>
    h(
      'li',
      { class: ['stops__item', stop.done && 'is-done', stop.next && 'is-next'] },
      stopBadge(stop),
      h('div', { class: 'stops__text' }, h('span', { class: 'stops__name' }, stop.name), h('span', { class: 'stops__meta' }, stopMeta(stop))),
      stopProgress(stop),
    ),
  );
}

/**
 * The totals of a trip's planned route in one line:
 * "16.0 km by road · about 48 min · 2 of 5 stops done · next stop: Royal College".
 * plan: the trip's plan (see tripPlan in the trip model).
 */
export function planSummary(plan) {
  if (plan.stops.length === 0) {
    return null;
  }
  const parts = [
    `${formatKm(plan.totalDistanceKm)} ${plan.roadBased ? 'by road' : 'in straight lines'}`,
    plan.estimatedMinutes ? `about ${formatMinutes(plan.estimatedMinutes)}` : null,
    `${plan.doneCount} of ${plural(plan.stops.length, 'stop')} done`,
  ];
  return h(
    'p',
    { class: 'plan-summary' },
    h('span', { class: 'plan-summary__label' }, 'Planned route'),
    parts.filter(Boolean).join(' · '),
    plan.nextStop ? [' · next stop: ', h('strong', null, plan.nextStop.name)] : null,
  );
}
