import { afterEach, beforeEach, describe, expect, it } from 'vitest';

import { session } from '../../src/core/session.js';
import { SosModel, applySosEvent, isOpenAlert, sosTypeLabel } from '../../src/models/SosModel.js';
import {
  TripModel,
  applyAttendance,
  applyLiveEvent,
  attendanceSummary,
  defaultHistoryRange,
  locationState,
  nextStop,
  recordedTrack,
  toLatLngs,
  tripPlan,
  tripRangeProblem,
} from '../../src/models/TripModel.js';
import { ADMIN_USER, encodePolyline, errorResponse, mockBackend } from '../helpers.js';

const NOW = new Date('2026-11-25T02:00:00Z').getTime();

function trip(id, overrides = {}) {
  return {
    id,
    status: 'IN_PROGRESS',
    tripType: 'MORNING',
    driverName: 'Ruwan Jayasinghe',
    lastLatitude: 6.9,
    lastLongitude: 79.86,
    lastLocationAt: '2026-11-25T01:59:40Z',
    totalStudents: 5,
    boarded: 3,
    droppedOff: 1,
    expected: 1,
    ...overrides,
  };
}

beforeEach(() => {
  session.start({ token: 'jwt-admin', user: ADMIN_USER });
});

afterEach(() => {
  session.end();
});

describe('live trips', () => {
  it('judges how fresh a position is', () => {
    expect(locationState(trip(1), NOW)).toEqual({ state: 'live', seconds: 20 });
    expect(locationState(trip(1, { lastLocationAt: '2026-11-25T01:56:00Z' }), NOW)).toEqual({ state: 'stale', seconds: 240 });
    expect(locationState(trip(1, { lastLocationAt: '2026-11-25T01:58:30Z' }), NOW, 120).state).toBe('live');
    expect(locationState(trip(1, { lastLatitude: null }), NOW)).toEqual({ state: 'none', seconds: null });
    expect(locationState(trip(1, { lastLocationAt: null }), NOW).state).toBe('none');
  });

  it('moves a trip when a LOCATION event arrives, without changing the old list', () => {
    const trips = [trip(1), trip(2)];
    const event = { type: 'LOCATION', tripId: 2, at: '2026-11-25T02:00:05Z', payload: { latitude: 6.91, longitude: 79.87, speed: 32, heading: 180, recordedAt: '2026-11-25T02:00:04Z' } };

    const next = applyLiveEvent(trips, event);

    expect(next[1]).toMatchObject({ id: 2, lastLatitude: 6.91, lastLongitude: 79.87, lastSpeed: 32, lastLocationAt: '2026-11-25T02:00:04Z', locationStale: false });
    expect(next[0]).toBe(trips[0]);
    expect(trips[1].lastLatitude).toBe(6.9);
  });

  it('adds a trip that started and removes one that ended', () => {
    const sos = { id: 9, status: 'ACTIVE' };
    const trips = [trip(1, { activeSos: sos }), trip(3)];

    const started = applyLiveEvent(trips, { type: 'TRIP_STATUS', tripId: 2, payload: trip(2) });
    expect(started.map((item) => item.id)).toEqual([1, 2, 3]);

    const updated = applyLiveEvent(trips, { type: 'TRIP_STATUS', tripId: 1, payload: trip(1, { boarded: 4 }) });
    expect(updated[0]).toMatchObject({ id: 1, boarded: 4, activeSos: sos });

    const ended = applyLiveEvent(trips, { type: 'TRIP_STATUS', tripId: 1, payload: trip(1, { status: 'COMPLETED' }) });
    expect(ended.map((item) => item.id)).toEqual([3]);
  });

  it('ignores events it does not know or that name no trip', () => {
    const trips = [trip(1)];
    expect(applyLiveEvent(trips, { type: 'SOMETHING_NEW', tripId: 1, payload: {} })).toBe(trips);
    expect(applyLiveEvent(trips, { type: 'LOCATION', tripId: null, payload: {} })).toBe(trips);
    expect(applyLiveEvent(trips, null)).toBe(trips);
  });

  it('applies an attendance event to the roster', () => {
    const roster = [{ studentId: 10, status: 'EXPECTED' }, { studentId: 11, status: 'EXPECTED' }];
    expect(applyAttendance(roster, { studentId: 11, status: 'BOARDED' })).toEqual([{ studentId: 10, status: 'EXPECTED' }, { studentId: 11, status: 'BOARDED' }]);
  });

  it('summarises attendance by trip status', () => {
    expect(attendanceSummary(trip(1))).toBe('3 on board, 1 dropped off, 1 still expected');
    expect(attendanceSummary(trip(1, { status: 'COMPLETED', droppedOff: 5 }))).toBe('5 of 5 dropped off');
    expect(attendanceSummary(trip(1, { status: 'SCHEDULED', totalStudents: 1 }))).toBe('1 student');
  });

  it('keeps only points with usable coordinates for the map', () => {
    expect(toLatLngs([{ latitude: 6.9, longitude: 79.8 }, { latitude: null, longitude: 79.8 }, { latitude: 6.95, longitude: 79.9 }])).toEqual([[6.9, 79.8], [6.95, 79.9]]);
    expect(toLatLngs(null)).toEqual([]);
  });

  it('turns the recorded GPS positions into a line and measures it', () => {
    const track = recordedTrack([{ latitude: 6.9, longitude: 79.86 }, { latitude: null, longitude: 79.86 }, { latitude: 6.91, longitude: 79.86 }]);
    expect(track.points).toEqual([[6.9, 79.86], [6.91, 79.86]]);
    expect(track.lengthKm).toBeCloseTo(1.112, 2);
    expect(recordedTrack([])).toEqual({ points: [], lengthKm: 0 });
    expect(recordedTrack(null)).toEqual({ points: [], lengthKm: 0 });
  });

  it('flattens the live list and keeps the open alert of each trip', async () => {
    mockBackend({ 'GET /api/admin/trips/live': [{ trip: trip(1), activeSos: { id: 9, status: 'ACTIVE' } }, { trip: trip(2) }] });

    const live = await TripModel.live();

    expect(live[0]).toMatchObject({ id: 1, activeSos: { id: 9 } });
    expect(live[1]).toMatchObject({ id: 2, activeSos: null });
  });
});

describe('the planned route of a trip', () => {
  const home = [6.8649, 79.8997];
  const roads = {
    toFirstHome: [home, [6.8668, 79.8975], [6.872, 79.889]],
    toSecondHome: [[6.872, 79.889], [6.8741, 79.8872], [6.876, 79.885]],
    toSchool: [[6.876, 79.885], [6.88, 79.878], [6.8846, 79.8655], [6.8892, 79.8571]],
  };
  const stop = (order, stopType, name, road, extra = {}) => ({
    key: `${stopType}-${order}`, order, stopType, name, latitude: road.at(-1)[0], longitude: road.at(-1)[1], studentIds: [order],
    distanceFromPreviousKm: order, minutesFromPrevious: order * 2, path: encodePolyline(road), done: false, ...extra,
  });
  const detail = (overrides = {}) => ({
    trip: trip(7),
    stops: [
      stop(1, 'PICKUP', '12 Temple Road', roads.toFirstHome, { done: true }),
      stop(2, 'PICKUP', '8 Lake View', roads.toSecondHome),
      stop(3, 'SCHOOL', 'Visakha Vidyalaya', roads.toSchool),
    ],
    totalDistanceKm: 6,
    estimatedMinutes: 18,
    roadBased: true,
    startLatitude: home[0],
    startLongitude: home[1],
    ...overrides,
  });

  it('finds the stop a trip is heading to: the first that is not done', () => {
    expect(nextStop(detail().stops).name).toBe('8 Lake View');
    expect(nextStop(detail().stops.map((item) => ({ ...item, done: true })))).toBeNull();
    expect(nextStop([])).toBeNull();
    expect(nextStop(null)).toBeNull();
  });

  it('numbers the stops, names the phases and reads each leg, the first one from the start', () => {
    const plan = tripPlan(detail());
    expect(plan.stops.map((row) => row.number)).toEqual([1, 2, 3]);
    expect(plan.stops.map((row) => row.phase)).toEqual(['Phase 1: pick up at homes', null, 'Phase 2: drop at schools']);
    expect(plan.stops.map((row) => row.leg)).toEqual([
      { km: 1, minutes: 2, fromStart: true },
      { km: 2, minutes: 4, fromStart: false },
      { km: 3, minutes: 6, fromStart: false },
    ]);
    expect(plan).toMatchObject({ start: { latitude: home[0], longitude: home[1] }, roadBased: true, totalDistanceKm: 6, estimatedMinutes: 18, doneCount: 1 });
  });

  it('follows the road of every leg', () => {
    expect(tripPlan(detail()).lines).toEqual([roads.toFirstHome, roads.toSecondHome, roads.toSchool]);
  });

  it('marks the next stop of a running trip only', () => {
    const running = tripPlan(detail());
    expect(running.stops.map((row) => row.next)).toEqual([false, true, false]);
    expect(running.nextStop.name).toBe('8 Lake View');

    for (const status of ['SCHEDULED', 'COMPLETED', 'CANCELLED']) {
      const plan = tripPlan(detail({ trip: trip(7, { status }) }));
      expect(plan.stops.some((row) => row.next)).toBe(false);
      expect(plan.nextStop).toBeNull();
    }
  });

  it('has no next stop once every stop is done', () => {
    const plan = tripPlan(detail({ stops: detail().stops.map((item) => ({ ...item, done: true })) }));
    expect(plan.nextStop).toBeNull();
    expect(plan.doneCount).toBe(3);
  });

  it('joins the stops with straight lines when the server had no road directions', () => {
    const plan = tripPlan(detail({ roadBased: false }));
    expect(plan.roadBased).toBe(false);
    expect(plan.lines).toEqual([
      [home, [6.872, 79.889]],
      [[6.872, 79.889], [6.876, 79.885]],
      [[6.876, 79.885], [6.8892, 79.8571]],
    ]);
  });

  it('draws nothing to the first stop of a driver without a home point', () => {
    // The server then sends no path for the first stop: nothing leads to it.
    const stops = detail().stops.map((item, index) => (index === 0 ? { ...item, path: null } : item));
    const plan = tripPlan(detail({ stops, startLatitude: null, startLongitude: null }));
    expect(plan.start).toBeNull();
    expect(plan.stops[0].leg).toBeNull();
    expect(plan.lines[0]).toEqual([]);
    expect(plan.lines[1]).toEqual(roads.toSecondHome);
  });

  it('names the phases of an afternoon trip the other way round', () => {
    const afternoon = detail({
      trip: trip(8, { tripType: 'AFTERNOON' }),
      stops: [stop(1, 'SCHOOL', 'Royal College', roads.toFirstHome), stop(2, 'DROPOFF', '8 Lake View', roads.toSecondHome)],
    });
    expect(tripPlan(afternoon).stops.map((row) => row.phase)).toEqual(['Phase 1: collect at schools', 'Phase 2: drop at homes']);
  });

  it('copes with a trip that has no stops, and with no trip at all', () => {
    expect(tripPlan(detail({ stops: [] }))).toMatchObject({ stops: [], lines: [], doneCount: 0, nextStop: null });
    expect(tripPlan(null)).toMatchObject({ stops: [], lines: [], start: null, roadBased: true, totalDistanceKm: null, estimatedMinutes: null });
  });
});

describe('trip history', () => {
  it('starts with the last seven days in Colombo', () => {
    expect(defaultHistoryRange(new Date('2026-11-24T19:00:00Z'))).toEqual({ from: '2026-11-18', to: '2026-11-25', status: '' });
  });

  it('checks the range before sending it', () => {
    expect(tripRangeProblem('', '2026-11-25')).toMatch(/both/);
    expect(tripRangeProblem('2026-11-26', '2026-11-25')).toMatch(/on or before/);
    expect(tripRangeProblem('2026-11-25', '2026-11-25')).toBeNull();
  });

  it('sends only the filters that are set', async () => {
    const backend = mockBackend({ 'GET /api/admin/trips': [] });
    await TripModel.list({ from: '2026-11-18', to: '2026-11-25', status: '' });
    await TripModel.list();
    expect(backend.calls[0].query).toEqual({ from: '2026-11-18', to: '2026-11-25' });
    expect(backend.calls[1].query).toEqual({});
  });

  it('loads the detail, path and geofence events of a trip', async () => {
    const backend = mockBackend({
      'GET /api/admin/trips/7': { trip: trip(7), roster: [], stops: [] },
      'GET /api/admin/trips/7/path': [{ latitude: 6.9, longitude: 79.8, recordedAt: '2026-11-25T01:00:00Z' }],
      'GET /api/admin/trips/7/geofence-events': [],
    });
    await TripModel.get(7);
    await expect(TripModel.path(7)).resolves.toHaveLength(1);
    await TripModel.geofenceEvents(7);
    expect(backend.calls.map((call) => call.path)).toEqual(['/api/admin/trips/7', '/api/admin/trips/7/path', '/api/admin/trips/7/geofence-events']);
  });

  it('reports a trip that does not exist', async () => {
    mockBackend({ 'GET /api/admin/trips/999': () => errorResponse(404, 'Trip not found') });
    await expect(TripModel.get(999)).rejects.toMatchObject({ kind: 'notFound', message: 'Trip not found' });
  });
});

describe('SOS alerts', () => {
  const active = { id: 1, status: 'ACTIVE', createdAt: '2026-11-25T01:00:00Z' };
  const acknowledged = { id: 2, status: 'ACKNOWLEDGED', createdAt: '2026-11-25T01:30:00Z' };

  it('knows which alerts are still open', () => {
    expect(isOpenAlert(active)).toBe(true);
    expect(isOpenAlert(acknowledged)).toBe(true);
    expect(isOpenAlert({ status: 'RESOLVED' })).toBe(false);
    expect(isOpenAlert(null)).toBe(false);
    expect(sosTypeLabel('CHILD_UNWELL')).toBe('Child unwell');
    expect(sosTypeLabel('SOMETHING_NEW')).toBe('Emergency');
  });

  it('adds a raised alert on top, updates one in place and drops a resolved one', () => {
    expect(applySosEvent([active], acknowledged).map((alert) => alert.id)).toEqual([2, 1]);
    expect(applySosEvent([acknowledged, active], { ...active, status: 'ACKNOWLEDGED' })[1].status).toBe('ACKNOWLEDGED');
    expect(applySosEvent([acknowledged, active], { ...active, status: 'RESOLVED' })).toEqual([acknowledged]);
    expect(applySosEvent([active], null)).toEqual([active]);
  });

  it('asks for open alerts, acknowledges, and resolves with a note', async () => {
    const backend = mockBackend({
      'GET /api/admin/sos': [active],
      'POST /api/admin/sos/1/acknowledge': { ...active, status: 'ACKNOWLEDGED' },
      'POST /api/admin/sos/1/resolve': { ...active, status: 'RESOLVED' },
    });

    await SosModel.open();
    await SosModel.acknowledge(1);
    const resolved = await SosModel.resolve(1, '  Replacement van sent ');

    expect(backend.calls[0].query).toEqual({ open: 'true' });
    expect(backend.calls[1].body).toBeUndefined();
    expect(backend.calls[2].body).toEqual({ resolution: 'Replacement van sent' });
    expect(resolved.status).toBe('RESOLVED');
  });
});
