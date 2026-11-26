// The page tests are only as good as their sample data. This test compares every fixture object
// with the type of the same name in the backend's API description (docs/openapi.json, one folder
// above this project), so the fixtures can neither invent a field nor forget one.

import { existsSync, readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

import { decodePolyline } from '../src/models/roadPath.js';
import { buildFixtures } from './fixtures.js';
import { encodePolyline } from './helpers.js';

const descriptionPath = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..', 'docs', 'openapi.json');
const available = existsSync(descriptionPath);
const schemas = available ? JSON.parse(readFileSync(descriptionPath, 'utf8')).components.schemas : {};

const refName = (node) => String(node?.$ref ?? '').split('/').pop();

/** Returns what is wrong with `value` as an object of the named type (an empty list when nothing is). */
function compare(value, typeName, where) {
  const schema = schemas[typeName];
  if (!schema) {
    return [`${where}: the API description has no type ${typeName}`];
  }
  if (value === null || value === undefined) {
    return [];
  }
  const problems = [];
  const properties = schema.properties ?? {};
  for (const [key, entry] of Object.entries(value)) {
    const spec = properties[key];
    if (!spec) {
      problems.push(`${where}: ${typeName} has no field "${key}"`);
    } else if (spec.enum && entry !== null && !spec.enum.includes(entry)) {
      problems.push(`${where}.${key}: "${entry}" is not one of ${spec.enum.join(', ')}`);
    } else if (spec.$ref) {
      problems.push(...compare(entry, refName(spec), `${where}.${key}`));
    } else if (spec.type === 'array' && spec.items?.$ref && Array.isArray(entry)) {
      entry.forEach((item, index) => problems.push(...compare(item, refName(spec.items), `${where}.${key}[${index}]`)));
    }
  }
  for (const key of Object.keys(properties)) {
    if (!(key in value)) {
      problems.push(`${where}: ${typeName}.${key} is missing from the fixture`);
    }
  }
  return problems;
}

const compareAll = (items, typeName, name) => items.flatMap((item, index) => compare(item, typeName, `${name}[${index}]`));

describe.skipIf(!available)('test fixtures and the API description', () => {
  const data = buildFixtures();

  it('has the fields of the API types, no more and no fewer', () => {
    const problems = [
      ...compareAll(data.schools, 'SchoolDto', 'schools'),
      ...compareAll(data.drivers, 'DriverProfileDto', 'drivers'),
      ...compareAll(data.students, 'StudentDto', 'students'),
      ...compareAll(data.parents, 'ParentDto', 'parents'),
      ...compareAll([data.liveTrip, data.staleTrip, data.scheduledTrip, data.completedTrip], 'TripSummaryDto', 'trips'),
      ...compare(data.sos, 'SosDto', 'sos'),
      ...compareAll(data.roster, 'RosterEntry', 'roster'),
      ...compareAll(data.stops, 'StopDto', 'stops'),
      ...compareAll(data.path, 'LocationPoint', 'path'),
      ...compareAll(data.geofenceEvents, 'GeofenceEventDto', 'geofenceEvents'),
      ...compareAll(data.routes, 'RouteDto', 'routes'),
      ...compareAll(data.geofences, 'GeofenceDto', 'geofences'),
      ...compareAll(data.assignments, 'AssignmentDto', 'assignments'),
      ...compareAll(data.audits, 'AuditDto', 'audits'),
      ...compareAll(data.invoices, 'InvoiceDto', 'invoices'),
      ...compareAll(data.payments, 'PaymentDto', 'payments'),
      ...compareAll(data.payouts, 'PayoutDto', 'payouts'),
      ...compare(data.billingSummary, 'BillingSummaryDto', 'billingSummary'),
      ...compareAll(data.tickets, 'TicketDto', 'tickets'),
      ...compareAll(data.ratings, 'ReviewDto', 'ratings'),
      ...compare(data.report, 'ReportTable', 'report'),
      ...compareAll(data.notifications, 'NotificationDto', 'notifications'),
      ...compareAll(data.activity, 'ActivityDto', 'activity'),
      ...compare(data.dashboard, 'DashboardDto', 'dashboard'),
      ...compareAll(data.documents, 'DocumentSlot', 'documents'),
      ...compare(data.tripDetail(data.liveTrip, data.sos), 'TripDetailDto', 'tripDetail'),
      ...compare(data.tripDetail(data.scheduledTrip), 'TripDetailDto', 'afternoonTripDetail'),
      ...compare(data.tripDetail(data.completedTrip), 'TripDetailDto', 'completedTripDetail'),
      ...compare(data.driverDetail(data.drivers[0]), 'DriverDetailDto', 'driverDetail'),
    ];
    expect(problems).toEqual([]);
  });

  it('notices an invented field, a missing field and a value outside the allowed list', () => {
    const school = { ...data.schools[0] };
    delete school.address;
    expect(compare({ ...school, invented: true }, 'SchoolDto', 'school')).toEqual([
      'school: SchoolDto has no field "invented"',
      'school: SchoolDto.address is missing from the fixture',
    ]);
    expect(compare({ ...data.liveTrip, status: 'FLYING' }, 'TripSummaryDto', 'trip')).toEqual([
      'trip.status: "FLYING" is not one of SCHEDULED, IN_PROGRESS, COMPLETED, CANCELLED',
    ]);
  });
});

describe('the road paths of the sample routes and trips', () => {
  const data = buildFixtures();
  const near = (point, place) => Math.abs(point[0] - place.latitude) < 1e-5 && Math.abs(point[1] - place.longitude) < 1e-5;

  /** What is wrong with the paths of a stop list whose first leg begins at `start`. */
  function pathProblems(stops, start, name) {
    const problems = [];
    let previous = start;
    for (const stop of stops) {
      const points = decodePolyline(stop.path);
      if (previous && (points.length < 3 || !near(points[0], previous) || !near(points.at(-1), stop))) {
        problems.push(`${name}: the path to "${stop.name}" does not lead from the stop before it to this stop along a road`);
      }
      previous = stop;
    }
    return problems;
  }

  it('lead from each stop to the next, the way the backend sends them', () => {
    const start = { latitude: 6.8649, longitude: 79.8997 };
    const problems = [
      // A stored route begins with its START stop, which has no path of its own.
      ...data.routes.flatMap((route) => [
        ...(route.stops[0].stopType === 'START' && route.stops[0].path === null ? [] : [`${route.name}: the first stop is not a START stop without a path`]),
        ...pathProblems(route.stops.slice(1), route.stops[0], route.name),
      ]),
      // A trip has no START stop: its first path begins at the trip's start position.
      ...[data.liveTrip, data.scheduledTrip, data.completedTrip].flatMap((trip) => {
        const detail = data.tripDetail(trip);
        expect(detail.stops.some((stop) => stop.stopType === 'START')).toBe(false);
        expect({ latitude: detail.startLatitude, longitude: detail.startLongitude }).toEqual(start);
        return pathProblems(detail.stops, start, `trip ${trip.id}`);
      }),
    ];
    expect(problems).toEqual([]);
  });

  it('are written by an encoder that agrees with the published example', () => {
    expect(encodePolyline([[38.5, -120.2], [40.7, -120.95], [43.252, -126.453]])).toBe('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
  });
});
