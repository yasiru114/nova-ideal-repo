import { afterEach, beforeEach, describe, expect, it } from 'vitest';

import { session } from '../../src/core/session.js';
import {
  RouteModel,
  canMoveStop,
  describeStops,
  fencesForStops,
  followsPhases,
  groupByDriver,
  isFixedStop,
  legTo,
  movableStopIds,
  moveStop,
  orderedStops,
  phaseTitle,
  replaceRoute,
  routeSummary,
  sameOrder,
  schoolFences,
  stopGroup,
} from '../../src/models/RouteModel.js';
import { SchoolModel, toSchoolRequest, validateSchool } from '../../src/models/SchoolModel.js';
import { ADMIN_USER, errorResponse, mockBackend } from '../helpers.js';

// A morning route: the start, two homes, two schools.
const start = { id: 1, stopOrder: 0, stopType: 'START', latitude: 6.9, longitude: 79.86, distanceFromPreviousKm: 0, minutesFromPrevious: 0 };
const pickupA = { id: 2, stopOrder: 1, stopType: 'PICKUP', studentId: 10, latitude: 6.91, longitude: 79.86, distanceFromPreviousKm: 1.4, minutesFromPrevious: 3 };
const pickupB = { id: 3, stopOrder: 2, stopType: 'PICKUP', studentId: 11, latitude: 6.92, longitude: 79.86, distanceFromPreviousKm: 0.6, minutesFromPrevious: 1 };
const school = { id: 4, stopOrder: 3, stopType: 'SCHOOL', schoolId: 1, latitude: 6.93, longitude: 79.86, distanceFromPreviousKm: 2.5, minutesFromPrevious: 6 };
const schoolB = { id: 5, stopOrder: 4, stopType: 'SCHOOL', schoolId: 2, latitude: 6.94, longitude: 79.86, distanceFromPreviousKm: 0, minutesFromPrevious: 0 };
const stops = [start, pickupA, pickupB, school, schoolB];
const ids = (list) => list.map((stop) => stop.id);

// The same places in the afternoon: the schools, then the homes.
const dropA = { ...pickupA, stopType: 'DROPOFF' };
const dropB = { ...pickupB, stopType: 'DROPOFF' };
const afternoon = [start, school, schoolB, dropA, dropB];

beforeEach(() => {
  session.start({ token: 'jwt-admin', user: ADMIN_USER });
});

afterEach(() => {
  session.end();
});

describe('route stops', () => {
  it('puts stops in visiting order without changing the route', () => {
    const route = { stops: [school, pickupA, start, pickupB] };
    expect(ids(orderedStops(route))).toEqual([1, 2, 3, 4]);
    expect(route.stops[0]).toBe(school);
    expect(orderedStops(null)).toEqual([]);
  });

  it('moves a stop up or down inside its phase and returns a new list', () => {
    const moved = moveStop(stops, 1, 1);
    expect(ids(moved)).toEqual([1, 3, 2, 4, 5]);
    expect(ids(stops)).toEqual([1, 2, 3, 4, 5]);
    expect(ids(moveStop(stops, 4, -1))).toEqual([1, 2, 3, 5, 4]);
    expect(ids(moveStop(afternoon, 3, 1))).toEqual([1, 4, 5, 3, 2]);
  });

  it('never moves the start, and never moves past either end', () => {
    expect(isFixedStop(start)).toBe(true);
    expect(moveStop(stops, 0, 1)).toBe(stops);
    expect(moveStop(stops, 1, -1)).toBe(stops);
    expect(moveStop(stops, 4, 1)).toBe(stops);
    expect(moveStop(stops, 9, -1)).toBe(stops);
  });

  it('never moves a home past a school, in either direction, morning or afternoon', () => {
    // Morning: the last home may not go below the first school, nor that school above it.
    expect(canMoveStop(stops, 2, 1)).toBe(false);
    expect(canMoveStop(stops, 3, -1)).toBe(false);
    expect(moveStop(stops, 2, 1)).toBe(stops);
    expect(moveStop(stops, 3, -1)).toBe(stops);
    // Afternoon: the last school may not go below the first home, nor that home above it.
    expect(canMoveStop(afternoon, 2, 1)).toBe(false);
    expect(canMoveStop(afternoon, 3, -1)).toBe(false);
    // Inside a phase both directions are open.
    expect(canMoveStop(stops, 1, 1)).toBe(true);
    expect(canMoveStop(stops, 2, -1)).toBe(true);
    expect(canMoveStop(afternoon, 1, 1)).toBe(true);
  });

  it('lists the ids the server expects: every stop except the start', () => {
    expect(movableStopIds(moveStop(stops, 1, 1))).toEqual([3, 2, 4, 5]);
  });

  it('compares two orders', () => {
    expect(sameOrder(stops, [...stops])).toBe(true);
    expect(sameOrder(stops, moveStop(stops, 1, 1))).toBe(false);
    expect(sameOrder(stops, stops.slice(1))).toBe(false);
  });
});

describe('the two phases of a route', () => {
  it('sorts every stop into the start, the homes or the schools', () => {
    expect([start, pickupA, dropA, school].map(stopGroup)).toEqual(['start', 'home', 'home', 'school']);
  });

  it('names the phases so that morning and afternoon cannot be confused', () => {
    expect(phaseTitle('MORNING', 'home')).toBe('Phase 1: pick up at homes');
    expect(phaseTitle('MORNING', 'school')).toBe('Phase 2: drop at schools');
    expect(phaseTitle('AFTERNOON', 'school')).toBe('Phase 1: collect at schools');
    expect(phaseTitle('AFTERNOON', 'home')).toBe('Phase 2: drop at homes');
    expect(phaseTitle('MORNING', 'start')).toBe('Start');
    expect(phaseTitle('NIGHT', 'home')).toBe('Stops');
    expect(routeSummary('MORNING')).toBe('Morning route: the driver goes to every home first, then to the schools.');
    expect(routeSummary('AFTERNOON')).toBe('Afternoon route: the driver collects at the schools first, then goes to every home.');
    expect(routeSummary('NIGHT')).toBe('');
  });

  it('recognises an order that mixes homes and schools', () => {
    expect(followsPhases(stops, 'MORNING')).toBe(true);
    expect(followsPhases(afternoon, 'AFTERNOON')).toBe(true);
    expect(followsPhases([start, pickupA, school, pickupB, schoolB], 'MORNING')).toBe(false);
    expect(followsPhases([start, school, dropA, schoolB, dropB], 'AFTERNOON')).toBe(false);
    // The phases the wrong way round for the trip type are a mixed order as well.
    expect(followsPhases(stops, 'AFTERNOON')).toBe(false);
    expect(followsPhases([start], 'MORNING')).toBe(true);
    expect(followsPhases([], 'AFTERNOON')).toBe(true);
  });

  it('reads the drive to a stop from the server\'s figures', () => {
    expect(legTo(pickupA, start, true)).toEqual({ km: 1.4, minutes: 3, fromStart: true });
    expect(legTo(pickupB, pickupA)).toEqual({ km: 0.6, minutes: 1, fromStart: false });
    expect(legTo(pickupA, null)).toBeNull();
    expect(legTo({ id: 9 }, pickupA)).toEqual({ km: 0, minutes: 0, fromStart: false });
  });

  it('describes the rows of a morning stop list: numbers, phase headings, legs and allowed moves', () => {
    const rows = describeStops(stops, 'MORNING');
    expect(rows.map((row) => row.number)).toEqual([null, 1, 2, 3, 4]);
    expect(rows.map((row) => row.phase)).toEqual(['Start', 'Phase 1: pick up at homes', null, 'Phase 2: drop at schools', null]);
    expect(rows.map((row) => row.leg)).toEqual([
      null,
      { km: 1.4, minutes: 3, fromStart: true },
      { km: 0.6, minutes: 1, fromStart: false },
      { km: 2.5, minutes: 6, fromStart: false },
      { km: 0, minutes: 0, fromStart: false },
    ]);
    expect(rows.map((row) => [row.canMoveUp, row.canMoveDown])).toEqual([[false, false], [false, true], [true, false], [false, true], [true, false]]);
    expect(rows[1]).toMatchObject({ id: 2, stopType: 'PICKUP', studentId: 10 });
  });

  it('describes an afternoon stop list the other way round', () => {
    const rows = describeStops(afternoon, 'AFTERNOON');
    expect(rows.map((row) => row.phase)).toEqual(['Start', 'Phase 1: collect at schools', null, 'Phase 2: drop at homes', null]);
    expect(rows.map((row) => row.number)).toEqual([null, 1, 2, 3, 4]);
  });

  it('leaves the saved distances out while the order is being edited', () => {
    const rows = describeStops(moveStop(stops, 1, 1), 'MORNING', { withLegs: false });
    expect(rows.map((row) => row.leg)).toEqual([null, null, null, null, null]);
    expect(rows.map((row) => row.id)).toEqual([1, 3, 2, 4, 5]);
    expect(rows.map((row) => row.number)).toEqual([null, 1, 2, 3, 4]);
  });

  it('repeats a phase heading when a saved order mixes homes and schools', () => {
    const rows = describeStops([start, pickupA, school, pickupB, schoolB], 'MORNING');
    expect(rows.map((row) => row.phase)).toEqual(['Start', 'Phase 1: pick up at homes', 'Phase 2: drop at schools', 'Phase 1: pick up at homes', 'Phase 2: drop at schools']);
    expect(rows.every((row) => !row.canMoveUp && !row.canMoveDown)).toBe(true);
  });

  it('numbers a route without a start stop from 1', () => {
    const rows = describeStops([pickupA, school], 'MORNING');
    expect(rows.map((row) => row.number)).toEqual([1, 2]);
    expect(rows[0].leg).toBeNull();
    expect(rows[1].leg).toEqual({ km: 2.5, minutes: 6, fromStart: false });
  });
});

describe('routes and geofences', () => {
  it('groups routes into one entry per driver, by name', () => {
    const routes = [
      { id: 1, driverId: 2, driverName: 'Sunil Bandara', tripType: 'MORNING' },
      { id: 2, driverId: 1, driverName: 'Ruwan Jayasinghe', tripType: 'AFTERNOON', vehicleRegistrationNo: 'WP NB-4521' },
      { id: 3, driverId: 2, driverName: 'Sunil Bandara', tripType: 'AFTERNOON' },
    ];
    const groups = groupByDriver(routes);
    expect(groups.map((group) => group.driverName)).toEqual(['Ruwan Jayasinghe', 'Sunil Bandara']);
    expect(groups[0]).toMatchObject({ driverId: 1, MORNING: null, AFTERNOON: routes[1], vehicleRegistrationNo: 'WP NB-4521' });
    expect(groups[1].MORNING).toBe(routes[0]);

    const saved = { ...routes[0], manualOrder: true };
    const next = replaceRoute(groups, saved);
    expect(next[1].MORNING).toBe(saved);
    expect(next[0]).toBe(groups[0]);
  });

  it('picks the geofences that belong to the stops shown', () => {
    const fences = [
      { id: 1, studentId: 10, schoolId: null, radiusMeters: 150 },
      { id: 2, studentId: 99, schoolId: null, radiusMeters: 150 },
      { id: 3, studentId: null, schoolId: 1, radiusMeters: 200 },
    ];
    expect(fencesForStops(fences, stops).map((fence) => fence.id)).toEqual([1, 3]);
    expect(schoolFences(fences).map((fence) => fence.id)).toEqual([3]);
  });
});

describe('RouteModel requests', () => {
  it('saves a manual order as the list of movable stop ids', async () => {
    const backend = mockBackend({ 'PUT /api/admin/routes/5/order': { id: 5, stops: [] } });
    await RouteModel.saveOrder(5, moveStop(stops, 1, 1));
    expect(backend.calls[0].body).toEqual({ stopIds: [3, 2, 4, 5] });
  });

  it('passes on the explanation when the server refuses an order', async () => {
    mockBackend({ 'PUT /api/admin/routes/5/order': () => errorResponse(400, 'The stop list does not match this route. Refresh and try again.') });
    await expect(RouteModel.saveOrder(5, moveStop(stops, 1, 1))).rejects.toMatchObject({
      kind: 'invalid',
      message: 'The stop list does not match this route. Refresh and try again.',
    });
  });

  it('re-optimises a route and loads routes and geofences', async () => {
    const backend = mockBackend({ 'POST /api/admin/routes/5/optimise': { id: 5 }, 'GET /api/admin/routes': [], 'GET /api/admin/geofences': [] });
    await RouteModel.optimise(5);
    await RouteModel.list();
    await RouteModel.geofences();
    expect(backend.calls.map((call) => `${call.method} ${call.path}`)).toEqual(['POST /api/admin/routes/5/optimise', 'GET /api/admin/routes', 'GET /api/admin/geofences']);
  });
});

describe('schools', () => {
  const form = { name: ' Royal College ', address: '', latitude: '6.9049', longitude: '79.8612', morningBell: '07:30', afternoonClose: '' };

  it('checks the form the way the server does', () => {
    expect(validateSchool(form)).toEqual({});
    expect(validateSchool({ ...form, name: '  ' })).toEqual({ name: 'Enter the school name' });
    expect(validateSchool({ ...form, latitude: '', longitude: '' })).toEqual({
      latitude: 'Click the map to choose the location',
      longitude: 'Click the map to choose the location',
    });
    expect(validateSchool({ ...form, latitude: '91' })).toHaveProperty('latitude');
    expect(validateSchool({ ...form, longitude: 'abc' })).toHaveProperty('longitude');
  });

  it('converts the form into the request: numbers, seconds on times, null for empty', () => {
    expect(toSchoolRequest(form)).toEqual({ name: 'Royal College', address: null, latitude: 6.9049, longitude: 79.8612, morningBell: '07:30:00', afternoonClose: null });
    expect(toSchoolRequest({ ...form, morningBell: '07:30:00' }).morningBell).toBe('07:30:00');
  });

  it('creates and updates a school', async () => {
    const backend = mockBackend({ 'POST /api/admin/schools': { id: 3 }, 'PUT /api/admin/schools/3': { id: 3 }, 'GET /api/schools': [] });
    await SchoolModel.create(form);
    await SchoolModel.update(3, { ...form, name: 'Royal College Colombo' });
    await SchoolModel.list();
    expect(backend.calls[0].body.name).toBe('Royal College');
    expect(backend.calls[1].body.name).toBe('Royal College Colombo');
    expect(backend.calls[2].path).toBe('/api/schools');
  });
});
