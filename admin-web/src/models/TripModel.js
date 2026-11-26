// Trips: the live picture, today's trips, history, and the detail of one trip.

import { apiPath, http } from '../core/http.js';
import { addDays, secondsSince, todayIso } from '../core/format.js';
import { legTo, phaseTitle, stopGroup } from './RouteModel.js';
import { legLines, lineLengthKm } from './roadPath.js';

export const TRIP_STATUSES = ['SCHEDULED', 'IN_PROGRESS', 'COMPLETED', 'CANCELLED'];

/** The history tab starts with the last 7 days. */
export function defaultHistoryRange(now = new Date()) {
  const to = todayIso(now);
  return { from: addDays(to, -7), to, status: '' };
}

/** Checks a history date range before it is sent. Returns a message, or null when it is fine. */
export function tripRangeProblem(from, to) {
  if (!from || !to) {
    return 'Choose both a start date and an end date.';
  }
  if (from > to) {
    return 'The start date must be on or before the end date.';
  }
  return null;
}

/** "3 of 5 on board", the short attendance summary shown in trip lists. */
export function attendanceSummary(trip) {
  const total = trip.totalStudents ?? 0;
  if (trip.status === 'COMPLETED') {
    return `${trip.droppedOff ?? 0} of ${total} dropped off`;
  }
  if (trip.status === 'IN_PROGRESS') {
    return `${trip.boarded ?? 0} on board, ${trip.droppedOff ?? 0} dropped off, ${trip.expected ?? 0} still expected`;
  }
  return `${total} ${total === 1 ? 'student' : 'students'}`;
}

/** Used until the server's settings are loaded (same value as the backend default). */
export const DEFAULT_STALE_SECONDS = 60;

/**
 * How trustworthy a trip's last position is.
 *   { state: 'none' }                 no position has been received yet
 *   { state: 'live',  seconds }       a fix arrived within the stale limit
 *   { state: 'stale', seconds }       the last fix is older: show "last updated n min ago"
 */
export function locationState(trip, now = Date.now(), staleAfterSeconds = DEFAULT_STALE_SECONDS) {
  const hasPosition = Number.isFinite(trip?.lastLatitude) && Number.isFinite(trip?.lastLongitude);
  const seconds = secondsSince(trip?.lastLocationAt, now);
  if (!hasPosition || seconds === null) {
    return { state: 'none', seconds: null };
  }
  return { state: seconds > staleAfterSeconds ? 'stale' : 'live', seconds };
}

/**
 * Applies one event from /topic/admin/live to the list of running trips and returns a new list.
 * LOCATION moves a trip; TRIP_STATUS adds a trip that started and removes one that ended.
 * The list is kept in id order, so a trip that starts does not make the other rows jump.
 */
export function applyLiveEvent(trips, event) {
  if (!event || event.tripId === null || event.tripId === undefined) {
    return trips;
  }
  if (event.type === 'LOCATION' && event.payload) {
    return trips.map((trip) =>
      trip.id === event.tripId
        ? {
            ...trip,
            lastLatitude: event.payload.latitude,
            lastLongitude: event.payload.longitude,
            lastSpeed: event.payload.speed ?? null,
            lastHeading: event.payload.heading ?? null,
            lastLocationAt: event.payload.recordedAt ?? event.at,
            locationStale: false,
          }
        : trip,
    );
  }
  if (event.type === 'TRIP_STATUS' && event.payload) {
    const summary = event.payload;
    const others = trips.filter((trip) => trip.id !== summary.id);
    if (summary.status !== 'IN_PROGRESS') {
      return others;
    }
    const existing = trips.find((trip) => trip.id === summary.id);
    return [...others, { ...summary, activeSos: existing?.activeSos ?? null }].sort((a, b) => a.id - b.id);
  }
  return trips;
}

/** Applies an ATTENDANCE event to a trip's roster and returns a new roster. */
export function applyAttendance(roster, payload) {
  return roster.map((entry) => (entry.studentId === payload.studentId ? { ...entry, status: payload.status } : entry));
}

/** Points with usable coordinates, as [latitude, longitude] pairs for the map. */
export function toLatLngs(points) {
  return (points ?? [])
    .filter((point) => Number.isFinite(point.latitude) && Number.isFinite(point.longitude))
    .map((point) => [point.latitude, point.longitude]);
}

/** The GPS fixes recorded during a trip as a line for the map, with the distance they cover. */
export function recordedTrack(points) {
  const line = toLatLngs(points);
  return { points: line, lengthKm: lineLengthKm(line) };
}

/** The stop a trip is heading to: the first one that is not done. Null when every stop is done. */
export function nextStop(stops) {
  return (stops ?? []).find((stop) => !stop.done) ?? null;
}

/**
 * The planned route of a trip, shaped for the page. The order is the one the driver follows:
 * it is fixed from the moment the trip starts.
 *
 *   stops        each stop plus `number` (its place in the order), `phase` (the heading of its
 *                phase on the first stop of the phase), `leg` ({ km, minutes, fromStart } for
 *                the drive to it, or null) and `next` (true on the stop a running trip heads to)
 *   lines        the line that leads to each stop, as [latitude, longitude] points
 *   start        { latitude, longitude } where the trip begins (the driver's home point), or null
 *   roadBased    false when the server had no road directions: the lines are then straight
 *                and the distances are estimates
 *   doneCount    how many stops are done
 *   nextStop     the stop a running trip is heading to, or null
 */
export function tripPlan(detail) {
  const stops = detail?.stops ?? [];
  const tripType = detail?.trip?.tripType;
  const hasStart = Number.isFinite(detail?.startLatitude) && Number.isFinite(detail?.startLongitude);
  const start = hasStart ? { latitude: detail.startLatitude, longitude: detail.startLongitude } : null;
  const roadBased = detail?.roadBased !== false;
  const heading = detail?.trip?.status === 'IN_PROGRESS' ? nextStop(stops) : null;

  const rows = stops.map((stop, index) => {
    const previous = stops[index - 1] ?? null;
    const group = stopGroup(stop);
    return {
      ...stop,
      number: stop.order ?? index + 1,
      phase: !previous || stopGroup(previous) !== group ? phaseTitle(tripType, group) : null,
      leg: legTo(stop, previous ?? start, !previous),
      next: stop === heading,
    };
  });

  return {
    stops: rows,
    lines: legLines(stops, { start, roads: roadBased }),
    start,
    roadBased,
    totalDistanceKm: detail?.totalDistanceKm ?? null,
    estimatedMinutes: detail?.estimatedMinutes ?? null,
    doneCount: stops.filter((stop) => stop.done).length,
    nextStop: rows.find((row) => row.next) ?? null,
  };
}

export const TripModel = {
  /** Trips in progress. Each item is a trip summary with its open alert (activeSos) when there is one. */
  async live() {
    const items = await http.get('/api/admin/trips/live');
    return items.map((item) => ({ ...item.trip, activeSos: item.activeSos ?? null }));
  },

  /** Trips between two dates (YYYY-MM-DD). Without dates the server returns today's trips. */
  list({ from, to, status } = {}) {
    return http.get('/api/admin/trips', { query: { from, to, status } });
  },

  /**
   * { trip, roster, stops, totalDistanceKm, estimatedMinutes, roadBased, startLatitude,
   *   startLongitude, activeSos }. Each stop carries the road from the stop before it (path).
   */
  get(id) {
    return http.get(apiPath`/api/admin/trips/${id}`);
  },

  /** The GPS fixes recorded during the trip, oldest first. */
  path(id) {
    return http.get(apiPath`/api/admin/trips/${id}/path`);
  },

  geofenceEvents(id) {
    return http.get(apiPath`/api/admin/trips/${id}/geofence-events`);
  },
};
