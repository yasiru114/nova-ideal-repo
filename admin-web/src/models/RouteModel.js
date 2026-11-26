// Stored routes (one per driver and trip type) and the geofences around stops and schools.
//
// A route has two phases. Morning: every home first, then the schools. Afternoon: the schools
// first, then every home. Within a phase the server chooses the order with the least road
// distance; an administrator may change the order inside a phase by hand.

import { apiPath, http } from '../core/http.js';

export const TRIP_TYPE_OPTIONS = [
  { value: 'MORNING', label: 'Morning' },
  { value: 'AFTERNOON', label: 'Afternoon' },
];

const PHASE_TITLES = {
  MORNING: { home: 'Phase 1: pick up at homes', school: 'Phase 2: drop at schools' },
  AFTERNOON: { school: 'Phase 1: collect at schools', home: 'Phase 2: drop at homes' },
};

const ROUTE_SUMMARIES = {
  MORNING: 'Morning route: the driver goes to every home first, then to the schools.',
  AFTERNOON: 'Afternoon route: the driver collects at the schools first, then goes to every home.',
};

/** One sentence that says in which order a morning or an afternoon route visits its stops. */
export function routeSummary(tripType) {
  return ROUTE_SUMMARIES[tripType] ?? '';
}

/** A route's stops in visiting order (a copy, so it can be rearranged). */
export function orderedStops(route) {
  return [...(route?.stops ?? [])].sort((a, b) => a.stopOrder - b.stopOrder);
}

/** Puts an updated route (after saving or re-optimising) into the grouped list. Returns a new list. */
export function replaceRoute(groups, route) {
  return groups.map((group) => (group.driverId === route.driverId ? { ...group, [route.tripType]: route } : group));
}

/** The geofences around the pickup points and schools of the given stops. */
export function fencesForStops(geofences, stops) {
  const studentIds = new Set(stops.map((stop) => stop.studentId).filter((id) => id !== null && id !== undefined));
  const schoolIds = new Set(stops.map((stop) => stop.schoolId).filter((id) => id !== null && id !== undefined));
  return geofences.filter((fence) => studentIds.has(fence.studentId) || schoolIds.has(fence.schoolId));
}

/** Only the geofences drawn around schools. */
export function schoolFences(geofences) {
  return geofences.filter((fence) => fence.schoolId !== null && fence.schoolId !== undefined);
}

/** The START stop (the driver's home point) always stays first and cannot be moved. */
export function isFixedStop(stop) {
  return stop.stopType === 'START';
}

/** The part of a route a stop belongs to: 'start', 'home' (a pickup or a drop-off) or 'school'. */
export function stopGroup(stop) {
  if (isFixedStop(stop)) {
    return 'start';
  }
  return stop.stopType === 'SCHOOL' ? 'school' : 'home';
}

/** The heading of a group of stops: "Phase 1: pick up at homes" on a morning route. */
export function phaseTitle(tripType, group) {
  return group === 'start' ? 'Start' : PHASE_TITLES[tripType]?.[group] ?? 'Stops';
}

/**
 * True when the stops keep the two phases apart: on a morning route no home comes after a
 * school, on an afternoon route no school comes after a home.
 */
export function followsPhases(stops, tripType) {
  const firstPhase = tripType === 'AFTERNOON' ? 'school' : 'home';
  let secondPhaseReached = false;
  for (const stop of stops) {
    const group = stopGroup(stop);
    if (group === 'start') {
      continue;
    }
    if (group !== firstPhase) {
      secondPhaseReached = true;
    } else if (secondPhaseReached) {
      return false;
    }
  }
  return true;
}

/**
 * What the server says about the drive to a stop: { km, minutes, fromStart }.
 * `previous` is the place the drive begins at; without one nothing leads to the stop (null).
 */
export function legTo(stop, previous, fromStart = false) {
  if (!previous) {
    return null;
  }
  return { km: Number(stop.distanceFromPreviousKm) || 0, minutes: Number(stop.minutesFromPrevious) || 0, fromStart };
}

/** Groups routes into one entry per driver: { driverId, driverName, vehicleRegistrationNo, MORNING, AFTERNOON }. */
export function groupByDriver(routes) {
  const byDriver = new Map();
  for (const route of routes) {
    if (!byDriver.has(route.driverId)) {
      byDriver.set(route.driverId, {
        driverId: route.driverId,
        driverName: route.driverName,
        vehicleRegistrationNo: route.vehicleRegistrationNo ?? null,
        MORNING: null,
        AFTERNOON: null,
      });
    }
    byDriver.get(route.driverId)[route.tripType] = route;
  }
  return [...byDriver.values()].sort((a, b) => String(a.driverName).localeCompare(String(b.driverName)));
}

/**
 * True when the stop at `index` may change places with its neighbour above (direction -1) or
 * below (+1). A stop moves inside its own phase only: a home never passes a school, so the
 * route keeps "homes, then schools" in the morning and "schools, then homes" in the afternoon.
 * The start never moves.
 */
export function canMoveStop(stops, index, direction) {
  const stop = stops[index];
  const neighbour = stops[index + direction];
  return Boolean(stop && neighbour) && !isFixedStop(stop) && stopGroup(stop) === stopGroup(neighbour);
}

/**
 * Moves the stop at `index` one place up (direction -1) or down (+1) and returns a new list.
 * Returns the same list when the move is not allowed (see canMoveStop).
 */
export function moveStop(stops, index, direction) {
  if (!canMoveStop(stops, index, direction)) {
    return stops;
  }
  const target = index + direction;
  const next = [...stops];
  [next[index], next[target]] = [next[target], next[index]];
  return next;
}

/** The ids the reorder endpoint expects: every stop except START, in the chosen order. */
export function movableStopIds(stops) {
  return stops.filter((stop) => !isFixedStop(stop)).map((stop) => stop.id);
}

export function sameOrder(first, second) {
  return first.length === second.length && first.every((stop, index) => stop.id === second[index].id);
}

/**
 * The stops of a route as the rows of the stop list. Each row is the stop plus:
 *   number      its place in the driving order, counted from 1 (null for the start)
 *   phase       the heading of its phase when the row is the first of that phase, otherwise null
 *   leg         { km, minutes, fromStart } for the drive to it, or null
 *   canMoveUp / canMoveDown   which moves are allowed
 *
 * @param withLegs  false while the order is being edited: the saved distances and times
 *                  belong to the saved order, so they are left out until the order is saved
 */
export function describeStops(stops, tripType, { withLegs = true } = {}) {
  let number = 0;
  return stops.map((stop, index) => {
    const previous = stops[index - 1];
    const group = stopGroup(stop);
    const fixed = isFixedStop(stop);
    if (!fixed) {
      number += 1;
    }
    return {
      ...stop,
      number: fixed ? null : number,
      phase: !previous || stopGroup(previous) !== group ? phaseTitle(tripType, group) : null,
      leg: withLegs ? legTo(stop, previous, Boolean(previous) && isFixedStop(previous)) : null,
      canMoveUp: canMoveStop(stops, index, -1),
      canMoveDown: canMoveStop(stops, index, 1),
    };
  });
}

export const RouteModel = {
  /**
   * Every stored route. A route says whether it follows real roads (roadBased) and each stop
   * carries the road from the stop before it (path), its length and its driving time.
   */
  list() {
    return http.get('/api/admin/routes');
  },

  /** Discards a manual order and lets the server compute the shortest order again. */
  optimise(routeId) {
    return http.post(apiPath`/api/admin/routes/${routeId}/optimise`);
  },

  /**
   * Saves a manual stop order and returns the route with the road paths of the new order.
   * The server refuses an order in which a student would be picked up after the bus reaches
   * their school, and a list of stops that no longer matches the route (status 400 with an
   * explanation).
   */
  saveOrder(routeId, stops) {
    return http.put(apiPath`/api/admin/routes/${routeId}/order`, { stopIds: movableStopIds(stops) });
  },

  geofences() {
    return http.get('/api/admin/geofences');
  },
};
