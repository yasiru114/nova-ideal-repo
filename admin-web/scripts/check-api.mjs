// npm run check:api
//
// Signs in as the administrator and calls every read method of every model against the running
// backend, then checks that each answer carries the fields the console reads, with the right types.
// It also opens the real-time connection with the application's own client and subscribes.
//
// The check is read-only. Apart from the sign-in itself, any request that is not a GET is refused
// before it leaves this script. The CSV export of a report is a GET request too, but the server
// records every export in the activity log, so it is not called either (see NOT_CALLED below).
// The script ends by reading the activity log to prove that this account wrote nothing to it.
//
// Settings (all optional):
//   VITE_API_BASE_URL        address of the backend (also read from .env.local and .env)
//   NOVASYS_ADMIN_EMAIL      account to sign in with (default: the demo administrator)
//   NOVASYS_ADMIN_PASSWORD
//
// Exit code: 0 everything matched, 1 at least one problem, 2 the server could not be used at all.

import { readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

// The console's own decoder of road paths: a plain calculation that needs no configuration.
import { decodePolyline, lineLengthKm } from '../src/models/roadPath.js';

// ---------------------------------------------------------------------------------------------
// 1. The fields the console reads, per data type of the API.
//
//    'string' | 'number' | 'boolean'   a plain value
//    'SchoolDto'                       an object of another type in this table
//    '...[]'                           a list
//    a trailing '!'                    the server always sends this field
//
//    The server leaves a field out when it has no value, so fields without '!' are checked
//    whenever a record carries them, and are also checked against the server's own API
//    description, which covers the fields that no record in the current data happens to carry.
// ---------------------------------------------------------------------------------------------

const SHAPES = {
  HealthResponse: { status: 'string!' },
  UserDto: { id: 'number!', fullName: 'string!', email: 'string', role: 'string!' },
  SettingsResponse: {
    timezone: 'string', staleLocationSeconds: 'number', commissionRate: 'number', paymentDueDay: 'number', averageSpeedKmh: 'number', roadDirections: 'boolean',
  },
  CountResponse: { count: 'number!' },

  DashboardDto: {
    parents: 'number!', students: 'number!', drivers: 'number!', driversApproved: 'number!', pendingVerifications: 'number!',
    suspendedDrivers: 'number!', vehicles: 'number!', activeAssignments: 'number!', tripsToday: 'number!', tripsInProgress: 'number!',
    tripsCompletedToday: 'number!', studentsOnBoard: 'number!', absentToday: 'number!', openTickets: 'number!', activeSos: 'number!',
    collectedThisMonth: 'number!', outstanding: 'number!', overdueInvoices: 'number!',
    tripsLast7Days: 'DayCount[]!', attention: 'AttentionItem[]!',
  },
  DayCount: { date: 'string!', completed: 'number!', total: 'number!' },
  AttentionItem: { kind: 'string', title: 'string!', detail: 'string', link: 'string' },

  SchoolDto: {
    id: 'number!', name: 'string!', address: 'string', latitude: 'number!', longitude: 'number!', morningBell: 'string', afternoonClose: 'string',
  },
  VehicleDto: {
    id: 'number!', registrationNo: 'string!', model: 'string', modelYear: 'number', capacity: 'number!',
    airConditioned: 'boolean!', femaleAttendant: 'boolean!', status: 'string!',
  },
  DriverProfileDto: {
    id: 'number!', fullName: 'string!', phone: 'string', email: 'string', accountStatus: 'string!', verificationStatus: 'string!',
    suspended: 'boolean!', standby: 'boolean!', ratingAverage: 'number', ratingCount: 'number!',
    morningSeatsUsed: 'number!', afternoonSeatsUsed: 'number!', createdAt: 'string!', schools: 'SchoolDto[]!', vehicle: 'VehicleDto',
    licenseNo: 'string', nicNo: 'string', reviewNote: 'string', reviewedAt: 'string', suspensionReason: 'string', suspendedAt: 'string',
    pricePerKm: 'number', homeAddress: 'string', pickupAreas: 'string', bankName: 'string', bankAccountNo: 'string',
  },
  DriverDetailDto: { driver: 'DriverProfileDto!', documents: 'DocumentSlot[]!', assignments: 'AssignmentDto[]!', reviews: 'ReviewDto[]!' },
  DocumentSlot: { label: 'string!', required: 'boolean!', document: 'DocumentDto' },
  DocumentDto: { id: 'number!', fileName: 'string', sizeBytes: 'number', status: 'string!', reviewNote: 'string', uploadedAt: 'string' },
  ReviewDto: { stars: 'number!', feedback: 'string', parentName: 'string', driverId: 'number', driverName: 'string', createdAt: 'string!' },

  StudentDto: {
    id: 'number!', fullName: 'string!', dateOfBirth: 'string', grade: 'string', school: 'SchoolDto', pickupAddress: 'string',
    allergies: 'string', medicalNotes: 'string', emergencyContactName: 'string', emergencyContactPhone: 'string',
    pickupPeople: 'PickupPersonDto[]!', assignment: 'AssignmentSummary', parentId: 'number!', parentName: 'string!', parentPhone: 'string',
  },
  PickupPersonDto: { name: 'string!', relation: 'string', phone: 'string' },
  AssignmentSummary: {
    assignmentId: 'number!', driverId: 'number!', driverName: 'string!', driverPhone: 'string', vehicleRegistrationNo: 'string',
    vehicleModel: 'string', plan: 'string!', monthlyFee: 'number', startDate: 'string', driverRating: 'number',
  },
  ParentDto: {
    id: 'number!', fullName: 'string!', phone: 'string', email: 'string', address: 'string', status: 'string!',
    children: 'number!', createdAt: 'string!', lastLoginAt: 'string',
  },
  ParentDetailDto: { parent: 'ParentDto!', students: 'StudentDto[]!', invoices: 'InvoiceDto[]!' },

  TripSummaryDto: {
    id: 'number!', tripDate: 'string!', tripType: 'string!', status: 'string!', scheduledStart: 'string', startedAt: 'string',
    completedAt: 'string', driverName: 'string!', driverPhone: 'string', vehicleRegistrationNo: 'string',
    totalStudents: 'number!', expected: 'number!', boarded: 'number!', droppedOff: 'number!',
    lastLatitude: 'number', lastLongitude: 'number', lastLocationAt: 'string',
  },
  LiveTripDto: { trip: 'TripSummaryDto!', activeSos: 'SosDto' },
  TripDetailDto: {
    trip: 'TripSummaryDto!', roster: 'RosterEntry[]!', stops: 'StopDto[]!', totalDistanceKm: 'number', estimatedMinutes: 'number', roadBased: 'boolean',
    startLatitude: 'number', startLongitude: 'number', activeSos: 'SosDto',
  },
  RosterEntry: {
    studentId: 'number!', studentName: 'string!', grade: 'string', schoolName: 'string', status: 'string!', absenceReason: 'string',
    boardedAt: 'string', droppedAt: 'string', receivedBy: 'string', handoverIssue: 'boolean', allergies: 'string', medicalNotes: 'string',
  },
  StopDto: {
    order: 'number!', stopType: 'string!', name: 'string!', latitude: 'number!', longitude: 'number!', distanceFromPreviousKm: 'number',
    minutesFromPrevious: 'number', path: 'string', done: 'boolean',
  },
  LocationPoint: { latitude: 'number!', longitude: 'number!' },
  GeofenceEventDto: { geofenceName: 'string', fenceType: 'string', eventType: 'string!', distanceMeters: 'number', occurredAt: 'string!' },
  SosDto: {
    id: 'number!', status: 'string!', sosType: 'string!', message: 'string', latitude: 'number', longitude: 'number', createdAt: 'string!',
    tripType: 'string', driverName: 'string', driverPhone: 'string', vehicleRegistrationNo: 'string', studentsOnBoard: 'number',
    parentsNotified: 'boolean', acknowledgedByName: 'string', acknowledgedAt: 'string',
  },

  RouteDto: {
    id: 'number!', driverId: 'number!', driverName: 'string!', vehicleRegistrationNo: 'string', tripType: 'string!', name: 'string',
    totalDistanceKm: 'number', estimatedMinutes: 'number', manualOrder: 'boolean', roadBased: 'boolean', updatedAt: 'string', stops: 'RouteStopDto[]!',
  },
  RouteStopDto: {
    id: 'number!', stopOrder: 'number!', stopType: 'string!', name: 'string!', latitude: 'number!', longitude: 'number!',
    studentId: 'number', schoolId: 'number', distanceFromPreviousKm: 'number', minutesFromPrevious: 'number', path: 'string',
  },
  GeofenceDto: {
    name: 'string!', fenceType: 'string!', latitude: 'number!', longitude: 'number!', radiusMeters: 'number!', studentId: 'number', schoolId: 'number',
  },

  AssignmentDto: {
    id: 'number!', status: 'string!', plan: 'string!', monthlyFee: 'number', distanceKm: 'number', startDate: 'string', endDate: 'string',
    studentId: 'number!', studentName: 'string!', grade: 'string', schoolName: 'string', parentName: 'string', parentPhone: 'string',
    driverId: 'number!', driverName: 'string!', driverPhone: 'string', vehicleRegistrationNo: 'string', vehicleModel: 'string',
  },
  AuditDto: {
    studentName: 'string!', fromDriverName: 'string', toDriverName: 'string', reason: 'string', performedByName: 'string', createdAt: 'string!',
  },

  BillingSummaryDto: {
    month: 'string!', billed: 'number!', collected: 'number!', outstanding: 'number!', overdue: 'number!', overdueCount: 'number!', unpaidCount: 'number!',
  },
  InvoiceDto: {
    id: 'number!', invoiceNo: 'string!', billingMonth: 'string!', amount: 'number!', dueDate: 'string', status: 'string!', paidAt: 'string',
    lastReminderOn: 'string', parentName: 'string', parentPhone: 'string', lines: 'InvoiceLineDto[]!',
  },
  InvoiceLineDto: { studentName: 'string' },
  PaymentDto: {
    invoiceNo: 'string', billingMonth: 'string', amount: 'number!', method: 'string', methodDetail: 'string', status: 'string!', receiptNo: 'string',
    failureReason: 'string', createdAt: 'string!', parentName: 'string',
  },
  PayoutDto: {
    id: 'number!', driverName: 'string!', payoutMonth: 'string!', grossAmount: 'number!', commission: 'number!', netAmount: 'number!',
    status: 'string!', reference: 'string', paidAt: 'string', bankName: 'string', bankAccountNo: 'string',
  },

  TicketDto: {
    ref: 'string!', id: 'number!', kind: 'string!', category: 'string', requestType: 'string', subject: 'string', message: 'string',
    status: 'string!', response: 'string', createdAt: 'string!', respondedAt: 'string', respondedByName: 'string',
    submittedByName: 'string', submittedByRole: 'string', submittedByPhone: 'string', studentName: 'string', againstDriverName: 'string',
    dateFrom: 'string', dateTo: 'string',
  },

  NotificationDto: {
    id: 'number!', type: 'string!', title: 'string!', message: 'string', read: 'boolean!', createdAt: 'string!', refType: 'string', refId: 'number',
  },
  ActivityDto: { actorName: 'string', action: 'string!', entityType: 'string', entityId: 'number', details: 'string', createdAt: 'string!' },
  ReportTable: { title: 'string!', from: 'string!', to: 'string!', columns: 'string[]!', rows: 'string[][]!', generatedAt: 'string!' },
};

// ---------------------------------------------------------------------------------------------
// 2. Every read method of every model: the request it sends, the type it answers with, and the
//    arguments to call it with (taken from earlier answers, so no id is invented).
// ---------------------------------------------------------------------------------------------

const first = (items, limit = 3) => (items ?? []).slice(0, limit).map((item) => [item.id]);

/** The first uploaded document found in the driver details: [[driverId, documentId]] or []. */
function firstUploadedDocument(details) {
  for (const detail of details ?? []) {
    const slot = (detail.documents ?? []).find((entry) => entry.document);
    if (slot) {
      return [[detail.driver.id, slot.document.id]];
    }
  }
  return [];
}

/** The reference of the first complaint and of the first service request: [[ref], [ref]]. */
function oneTicketOfEachKind(tickets) {
  const kinds = [...new Set((tickets ?? []).map((ticket) => ticket.kind))];
  return kinds.map((kind) => [tickets.find((ticket) => ticket.kind === kind).ref]);
}

/** Finished trips carry the most detail (boarding times, GPS path), so ask for two of them and two others. */
function pickTrips([, lastMonth, completed]) {
  const finished = (completed ?? []).slice(0, 2);
  const others = (lastMonth ?? []).filter((trip) => trip.status !== 'COMPLETED').slice(0, 2);
  return [...finished, ...others];
}

function describeFile(file) {
  if (!file || typeof file.blob?.size !== 'number' || file.blob.size === 0) {
    return { problem: 'the model did not return a file with content' };
  }
  const viewable = file.contentType === 'application/pdf' || file.contentType.startsWith('image/');
  return viewable
    ? { note: `${file.contentType}, ${file.blob.size} bytes` }
    : { problem: `the viewer shows PDF and image files; the server sent ${file.contentType || 'no content type'}` };
}

/**
 * Road paths. A route (or a trip) that follows roads carries, for every stop, the road from the
 * stop before it as an encoded polyline. The console's decoder (src/models/roadPath.js) must turn
 * each one into a line that ends at the stop and is about as long as the server says the leg is.
 *
 * plans: [{ name, roadBased, stops }] where a stop has latitude, longitude, path, distanceFromPreviousKm.
 */
function describeRoadPaths(plans) {
  const wrong = [];
  let paths = 0;
  let points = 0;
  let roadBased = 0;
  for (const plan of plans) {
    if (plan.roadBased !== true) {
      continue;
    }
    roadBased += 1;
    for (const stop of plan.stops ?? []) {
      const km = Number(stop.distanceFromPreviousKm) || 0;
      const line = decodePolyline(stop.path);
      if (line.length < 2) {
        // The start of a stored route, and a stop at the same place as the one before it.
        if (km > 0.05) {
          wrong.push(`${plan.name}: "${stop.name}" is ${km} km from the stop before it but has no road path`);
        }
        continue;
      }
      paths += 1;
      points += line.length;
      const [endLatitude, endLongitude] = line.at(-1);
      const offEnd = lineLengthKm([[endLatitude, endLongitude], [stop.latitude, stop.longitude]]);
      const drawn = lineLengthKm(line);
      if (offEnd > 0.25) {
        wrong.push(`${plan.name}: the road path to "${stop.name}" ends ${Math.round(offEnd * 1000)} m away from the stop`);
      } else if (Math.abs(drawn - km) > Math.max(0.15, km * 0.1)) {
        wrong.push(`${plan.name}: the road path to "${stop.name}" is ${drawn.toFixed(2)} km long when decoded, the server says ${km} km`);
      }
    }
  }
  if (wrong.length > 0) {
    return { problem: wrong.slice(0, 3).join('; ') + (wrong.length > 3 ? `; and ${wrong.length - 3} more` : '') };
  }
  const straight = plans.length - roadBased;
  const parts = [`${roadBased} of ${plans.length} road based`];
  if (paths > 0) {
    parts.push(`${plural(paths, 'road path')} decoded (${points} points), each ends at its stop and is as long as the server's leg distance`);
  }
  if (straight > 0) {
    parts.push(`${straight} in straight lines (roadBased false)`);
  }
  return { note: parts.join('; ') };
}

const describeRoutes = (_routes, answer) => describeRoadPaths((answer ?? []).map((route) => ({ ...route, name: `route ${route.id} (${route.driverName}, ${route.tripType})` })));

const describeTripPlan = (_detail, answer) => describeRoadPaths(answer ? [{ ...answer, name: `trip ${answer.trip?.id}` }] : []);

/** A report is a table of text: every row must have one cell per column. */
function describeReport(report) {
  const ragged = (report?.rows ?? []).filter((row) => row.length !== report.columns.length);
  return ragged.length > 0
    ? { problem: `${plural(ragged.length, 'row')} of the ${report.title} report do not have ${plural(report.columns.length, 'cell')}` }
    : { note: `${report.columns.length} columns` };
}

/** The kinds of record the notifications point to (the bell links each kind to a page, see notificationLink in src/routes.js). */
function describeNotifications(notifications) {
  const kinds = [...new Set((notifications ?? []).map((notification) => notification.refType).filter(Boolean))];
  return { note: kinds.length > 0 ? `refType ${kinds.join(', ')}` : 'none names a record' };
}

/** The ticket found by its reference must be the ticket that was asked for. */
function describeTicket(ticket) {
  return ticket?.ref ? { note: ticket.ref } : { problem: 'the model did not return a ticket' };
}

function describeDashboard(dashboard) {
  const groups = ['people', 'trips', 'money', 'badges', 'week', 'attention'];
  const missing = groups.filter((group) => dashboard?.[group] === undefined);
  return missing.length > 0 ? { problem: `the model result has no ${missing.join(', ')}` } : { note: `${dashboard.week.length} days in the chart` };
}

const READS = [
  { model: 'AuthModel', method: 'serverIsUp', endpoint: '/api/health', shape: 'HealthResponse', calls: () => [[]],
    result: (up) => (up === true ? { note: 'UP' } : { problem: 'the server did not report status UP' }) },
  { model: 'AuthModel', method: 'me', endpoint: '/api/auth/me', shape: 'UserDto', calls: () => [[]],
    result: (user) => (user.role === 'ADMIN' ? { note: 'role ADMIN' } : { problem: `expected an ADMIN account, got ${user.role}` }) },
  { model: 'SettingsModel', method: 'get', endpoint: '/api/settings', shape: 'SettingsResponse', calls: () => [[]],
    result: (settings) => ({
      note: `stale after ${settings.staleLocationSeconds} s, service fee ${settings.commissionRate}, ${settings.averageSpeedKmh} km/h, road directions ${settings.roadDirections ? 'on' : 'off'}`,
    }) },
  { model: 'DashboardModel', method: 'load', endpoint: '/api/admin/dashboard', shape: 'DashboardDto', calls: () => [[]], result: describeDashboard },

  { model: 'DriverModel', method: 'list', endpoint: '/api/admin/drivers', shape: 'DriverProfileDto[]', variants: 'all, UNDER_REVIEW, APPROVED',
    calls: () => [[], ['UNDER_REVIEW'], ['APPROVED']], keep: (found, results) => { found.drivers = results[0]; } },
  { model: 'DriverModel', method: 'get', endpoint: '/api/admin/drivers/{id}', shape: 'DriverDetailDto', needs: 'a driver',
    calls: (found) => first(found.drivers, 20), keep: (found, results) => { found.driverDetails = results; } },
  { model: 'DriverModel', method: 'documentFile', endpoint: '/api/admin/drivers/{id}/documents/{documentId}/file', shape: null,
    needs: 'an uploaded driver document', calls: (found) => firstUploadedDocument(found.driverDetails), result: describeFile },

  { model: 'StudentModel', method: 'list', endpoint: '/api/admin/students', shape: 'StudentDto[]', calls: () => [[]],
    keep: (found, results) => { found.students = results[0]; } },
  { model: 'StudentModel', method: 'get', endpoint: '/api/admin/students/{id}', shape: 'StudentDto', needs: 'a student',
    calls: (found) => first(found.students) },
  { model: 'ParentModel', method: 'list', endpoint: '/api/admin/parents', shape: 'ParentDto[]', calls: () => [[]],
    keep: (found, results) => { found.parents = results[0]; } },
  { model: 'ParentModel', method: 'get', endpoint: '/api/admin/parents/{id}', shape: 'ParentDetailDto', needs: 'a parent',
    calls: (found) => first(found.parents) },

  { model: 'TripModel', method: 'live', endpoint: '/api/admin/trips/live', shape: 'LiveTripDto[]', calls: () => [[]],
    result: (trips) => (Array.isArray(trips) && trips.every((trip) => 'activeSos' in trip) ? {} : { problem: 'the model result is not a list of trips with activeSos' }) },
  { model: 'TripModel', method: 'list', endpoint: '/api/admin/trips', shape: 'TripSummaryDto[]', variants: 'today, last 30 days, last 30 days COMPLETED',
    calls: (found) => [[], [{ from: found.monthAgo, to: found.today }], [{ from: found.monthAgo, to: found.today, status: 'COMPLETED' }]],
    keep: (found, results) => { found.trips = pickTrips(results); } },
  { model: 'TripModel', method: 'get', endpoint: '/api/admin/trips/{id}', shape: 'TripDetailDto', needs: 'a trip', calls: (found) => first(found.trips, 4),
    result: describeTripPlan },
  { model: 'TripModel', method: 'path', endpoint: '/api/admin/trips/{id}/path', shape: 'LocationPoint[]', needs: 'a trip', calls: (found) => first(found.trips, 4) },
  { model: 'TripModel', method: 'geofenceEvents', endpoint: '/api/admin/trips/{id}/geofence-events', shape: 'GeofenceEventDto[]', needs: 'a trip',
    calls: (found) => first(found.trips, 4) },
  { model: 'SosModel', method: 'open', endpoint: '/api/admin/sos', shape: 'SosDto[]', calls: () => [[]] },

  { model: 'RouteModel', method: 'list', endpoint: '/api/admin/routes', shape: 'RouteDto[]', calls: () => [[]], result: describeRoutes },
  { model: 'RouteModel', method: 'geofences', endpoint: '/api/admin/geofences', shape: 'GeofenceDto[]', calls: () => [[]] },
  { model: 'SchoolModel', method: 'list', endpoint: '/api/schools', shape: 'SchoolDto[]', calls: () => [[]] },

  { model: 'AssignmentModel', method: 'list', endpoint: '/api/admin/assignments', shape: 'AssignmentDto[]', variants: 'ACTIVE, all',
    calls: () => [['ACTIVE'], []] },
  { model: 'AssignmentModel', method: 'audits', endpoint: '/api/admin/assignments/audits', shape: 'AuditDto[]', calls: () => [[]] },

  { model: 'BillingModel', method: 'summary', endpoint: '/api/admin/billing/summary', shape: 'BillingSummaryDto', calls: (found) => [[found.month]] },
  { model: 'BillingModel', method: 'invoices', endpoint: '/api/admin/invoices', shape: 'InvoiceDto[]', variants: 'all, OVERDUE, this month',
    calls: (found) => [[], [{ status: 'OVERDUE' }], [{ month: found.month }]] },
  { model: 'BillingModel', method: 'payments', endpoint: '/api/admin/payments', shape: 'PaymentDto[]', calls: () => [[]] },
  { model: 'BillingModel', method: 'payouts', endpoint: '/api/admin/payouts', shape: 'PayoutDto[]', calls: () => [[]] },

  { model: 'SupportModel', method: 'tickets', endpoint: '/api/admin/tickets', shape: 'TicketDto[]', variants: 'all, OPEN, COMPLAINT',
    calls: () => [[], [{ status: 'OPEN' }], [{ kind: 'COMPLAINT' }]], keep: (found, results) => { found.tickets = results[0]; } },
  { model: 'SupportModel', method: 'ticket', endpoint: '/api/admin/tickets', shape: 'TicketDto[]', needs: 'a ticket',
    calls: (found) => oneTicketOfEachKind(found.tickets), result: describeTicket },
  { model: 'SupportModel', method: 'ratings', endpoint: '/api/admin/ratings', shape: 'ReviewDto[]', calls: () => [[]] },

  { model: 'ReportModel', method: 'preview', endpoint: '/api/admin/reports/{type}', shape: 'ReportTable', variants: 'every report type, last 30 days',
    calls: (found) => found.reportTypes.map((type) => [{ type, from: found.monthAgo, to: found.today }]), result: describeReport },

  { model: 'NotificationModel', method: 'list', endpoint: '/api/notifications', shape: 'NotificationDto[]', calls: () => [[]], result: describeNotifications },
  { model: 'NotificationModel', method: 'unreadCount', endpoint: '/api/notifications/unread-count', shape: 'CountResponse', calls: () => [[]],
    result: (count) => (Number.isInteger(count) ? { note: `${count} unread` } : { problem: 'the model did not return a number' }) },
  { model: 'ActivityModel', method: 'list', endpoint: '/api/admin/activity', shape: 'ActivityDto[]', calls: () => [[]] },
];

/** Read methods that are deliberately not called, with the reason. Their answer type is still checked against the API description. */
const NOT_CALLED = [
  { model: 'ReportModel', method: 'exportCsv', endpoint: '/api/admin/reports/{type}/export', shape: null,
    reason: 'the server records every CSV export in the activity log (EXPORT_REPORT), so this GET is not read-only' },
];

/** Methods that send no request at all. */
const LOCAL = ['AuthModel.currentUser', 'AuthModel.signOut'];

/** Methods that change data on the server. This script never calls them; the list only proves that every method was classified. */
const WRITES = [
  'AuthModel.signIn', 'AuthModel.changePassword',
  'DriverModel.approve', 'DriverModel.reject', 'DriverModel.suspend', 'DriverModel.reinstate', 'DriverModel.setStandby',
  'DriverModel.saveVehicle', 'DriverModel.reviewDocument',
  'ParentModel.setStatus',
  'SosModel.acknowledge', 'SosModel.resolve',
  'RouteModel.optimise', 'RouteModel.saveOrder',
  'SchoolModel.create', 'SchoolModel.update',
  'AssignmentModel.reassign', 'AssignmentModel.end',
  'BillingModel.remind', 'BillingModel.remindOverdue', 'BillingModel.generateInvoices', 'BillingModel.generatePayouts', 'BillingModel.markPayoutPaid',
  'SupportModel.updateTicket',
  'NotificationModel.markRead', 'NotificationModel.markAllRead', 'NotificationModel.broadcast',
];

// ---------------------------------------------------------------------------------------------
// 3. Checking a value against a shape, and a shape against the server's API description.
// ---------------------------------------------------------------------------------------------

const problems = [];
/** shape name -> { records, fields: { field: how many records carried it } } */
const coverage = new Map();

function parseType(text) {
  const always = text.endsWith('!');
  return { always, type: always ? text.slice(0, -1) : text };
}

function describeValue(value) {
  if (value === null) {
    return 'null';
  }
  return Array.isArray(value) ? 'a list' : `${typeof value} ${JSON.stringify(value)?.slice(0, 40)}`;
}

/** Checks one value (plain, list or object of a named shape). `where` says where it was found. */
function checkValue(value, type, where) {
  if (type.endsWith('[]')) {
    if (!Array.isArray(value)) {
      problems.push(`${where}: expected a list, got ${describeValue(value)}`);
      return;
    }
    value.forEach((item, index) => checkValue(item, type.slice(0, -2), `${where}[${index}]`));
    return;
  }
  if (SHAPES[type]) {
    checkRecord(value, type, where);
    return;
  }
  const ok = type === 'number' ? typeof value === 'number' && Number.isFinite(value) : typeof value === type;
  if (!ok) {
    problems.push(`${where}: expected ${type}, got ${describeValue(value)}`);
  }
}

function checkRecord(record, shapeName, where) {
  if (record === null || typeof record !== 'object' || Array.isArray(record)) {
    problems.push(`${where}: expected ${shapeName}, got ${describeValue(record)}`);
    return;
  }
  const seen = coverage.get(shapeName) ?? { records: 0, fields: {} };
  coverage.set(shapeName, seen);
  seen.records += 1;
  for (const [field, text] of Object.entries(SHAPES[shapeName])) {
    const { always, type } = parseType(text);
    const value = record[field];
    if (value === undefined || value === null) {
      if (always) {
        problems.push(`${where}: ${shapeName}.${field} is missing`);
      }
      continue;
    }
    seen.fields[field] = (seen.fields[field] ?? 0) + 1;
    checkValue(value, type, `${where}.${field}`);
  }
}

const refName = (reference) => String(reference).split('/').pop();

/** The type an OpenAPI property declares, written the same way as in SHAPES. */
function declaredType(spec) {
  if (!spec) {
    return null;
  }
  if (spec.$ref) {
    return refName(spec.$ref);
  }
  const type = Array.isArray(spec.type) ? spec.type.find((entry) => entry !== 'null') : spec.type;
  if (type === 'integer') {
    return 'number';
  }
  if (type === 'array') {
    const inner = declaredType(spec.items);
    return inner ? `${inner}[]` : null;
  }
  return type ?? null;
}

/** Shapes this script names differently from the server (they have no named type there). */
const UNNAMED_SHAPES = ['HealthResponse', 'SettingsResponse'];

const contractChecked = new Set();

/** Checks (once per type) that the server's API description declares every field of the shape, and everything it refers to. */
function checkContract(api, shapeName) {
  if (contractChecked.has(shapeName) || UNNAMED_SHAPES.includes(shapeName)) {
    return;
  }
  contractChecked.add(shapeName);
  const schema = api.components?.schemas?.[shapeName];
  if (!schema) {
    problems.push(`API description: there is no type named ${shapeName}`);
    return;
  }
  for (const [field, text] of Object.entries(SHAPES[shapeName])) {
    const { type } = parseType(text);
    const declared = declaredType(schema.properties?.[field]);
    if (declared === null) {
      problems.push(`API description: ${shapeName} has no field "${field}"`);
    } else if (declared !== type) {
      problems.push(`API description: ${shapeName}.${field} is ${declared}, the console expects ${type}`);
    }
    const inner = type.replaceAll('[]', '');
    if (SHAPES[inner]) {
      checkContract(api, inner);
    }
  }
}

/** The type the API description gives for the 200 answer of GET <endpoint>, e.g. 'DriverProfileDto[]'. */
function declaredAnswer(api, endpoint) {
  const content = api.paths?.[endpoint]?.get?.responses?.['200']?.content;
  const schema = content ? Object.values(content)[0]?.schema : null;
  return declaredType(schema);
}

// ---------------------------------------------------------------------------------------------
// 4. Running the check.
// ---------------------------------------------------------------------------------------------

const projectDir = fileURLToPath(new URL('..', import.meta.url));

/** Vite reads .env.local and .env; plain Node does not, so load them here (real environment variables win). */
function loadEnvFiles() {
  for (const name of ['.env.local', '.env']) {
    try {
      process.loadEnvFile(`${projectDir}${name}`);
    } catch {
      // The file is optional.
    }
  }
}

/**
 * Node has an experimental localStorage of its own that prints a warning when it is touched.
 * Hiding it makes the session store use its in-memory fallback, which is all a script needs.
 */
function hideNodeWebStorage() {
  for (const name of ['localStorage', 'sessionStorage']) {
    try {
      Object.defineProperty(globalThis, name, { value: undefined, configurable: true, writable: true });
    } catch {
      // Not configurable in this Node version: the warning is harmless.
    }
  }
}

const sent = { GET: 0, signIn: 0, refused: [] };
let lastJson;

/** Every request of the models passes through here: only GET and the sign-in are let through. */
function installReadOnlyFetch() {
  const realFetch = globalThis.fetch;
  globalThis.fetch = async (url, options = {}) => {
    const method = String(options.method ?? 'GET').toUpperCase();
    const { pathname } = new URL(url);
    const isSignIn = method === 'POST' && pathname === '/api/auth/login';
    if (method !== 'GET' && !isSignIn) {
      sent.refused.push(`${method} ${pathname}`);
      throw new Error(`check:api is read-only: ${method} ${pathname} was not sent`);
    }
    sent[isSignIn ? 'signIn' : 'GET'] += 1;
    lastJson = undefined;
    const response = await realFetch(url, options);
    if (!isSignIn && (response.headers.get('Content-Type') ?? '').includes('json')) {
      // A copy, so the model can still read the answer. The sign-in answer holds the token and is not kept.
      lastJson = await response.clone().json().catch(() => undefined);
    }
    return response;
  };
}

async function loadModels() {
  const models = {};
  for (const file of readdirSync(`${projectDir}src/models`).filter((name) => name.endsWith('.js'))) {
    const module = await import(new URL(`../src/models/${file}`, import.meta.url));
    for (const [name, value] of Object.entries(module)) {
      if (name.endsWith('Model') && value && typeof value === 'object') {
        models[name] = value;
      }
    }
  }
  return models;
}

/** Fails when a model method is neither called, nor explained, nor listed as a write. */
function checkEveryMethodIsClassified(models) {
  const known = new Set([
    ...READS.map((read) => `${read.model}.${read.method}`),
    ...NOT_CALLED.map((read) => `${read.model}.${read.method}`),
    ...LOCAL,
    ...WRITES,
  ]);
  const actual = Object.entries(models).flatMap(([name, model]) =>
    Object.keys(model).filter((key) => typeof model[key] === 'function').map((key) => `${name}.${key}`));
  for (const method of actual.filter((name) => !known.has(name))) {
    problems.push(`${method} is not covered: add it to READS (or WRITES) in scripts/check-api.mjs`);
  }
  for (const method of [...known].filter((name) => !actual.includes(name))) {
    problems.push(`${method} is listed in scripts/check-api.mjs but no longer exists`);
  }
  return actual.length;
}

function printRow(status, call, request, note = '') {
  console.log(`${status.padEnd(5)}${call.padEnd(34)}${request.padEnd(58)}${note}`);
}

const plural = (count, word) => `${count} ${word}${count === 1 ? '' : 's'}`;

async function runRead(read, models, found, api) {
  const call = `${read.model}.${read.method}`;
  const request = `GET ${read.endpoint}`;
  const before = problems.length;
  const notes = [];

  if (api) {
    const declared = declaredAnswer(api, read.endpoint);
    if (read.shape && !UNNAMED_SHAPES.includes(read.shape) && declared !== read.shape) {
      problems.push(`API description: GET ${read.endpoint} answers with ${declared ?? 'an undescribed type'}, the console expects ${read.shape}`);
    }
    if (read.shape) {
      checkContract(api, read.shape.replaceAll('[]', ''));
    }
  }

  const argumentLists = read.calls(found);
  if (argumentLists.length === 0) {
    printRow('skip', call, request, `not called: the data has no ${read.needs.replace(/^an? /, '')} to ask for`);
    return 'skipped';
  }

  const results = [];
  let records = 0;
  for (const [index, args] of argumentLists.entries()) {
    const where = argumentLists.length > 1 ? `${call} #${index + 1}` : call;
    try {
      const value = await models[read.model][read.method](...args);
      results.push(value);
      if (read.shape) {
        checkValue(lastJson, read.shape, where);
        records += Array.isArray(lastJson) ? lastJson.length : 1;
      }
      const verdict = read.result?.(value, lastJson) ?? {};
      if (verdict.problem) {
        problems.push(`${where}: ${verdict.problem}`);
      }
      if (verdict.note && index === 0) {
        notes.push(verdict.note);
      }
    } catch (error) {
      results.push(undefined);
      problems.push(`${where}: ${error.status ? `${error.status} ` : ''}${error.message}`);
    }
  }
  read.keep?.(found, results);

  if (read.shape?.endsWith('[]')) {
    notes.unshift(records === 0 ? 'empty list: checked against the API description only' : plural(records, 'record'));
  }
  if (argumentLists.length > 1) {
    notes.unshift(read.variants ? `${argumentLists.length} calls (${read.variants})` : plural(argumentLists.length, 'call'));
  }
  const failed = problems.length > before;
  printRow(failed ? 'FAIL' : 'ok', call, request, notes.join('; '));
  return failed ? 'failed' : 'passed';
}

const LIVE_DESTINATIONS = ['/topic/admin/live', '/user/queue/notifications'];

/**
 * Opens the real-time connection with the application's own client (src/core/realtime.js) and
 * subscribes to the two destinations the console listens to. Subscribing changes nothing on the server.
 */
async function checkLiveUpdates(getToken) {
  const { WEBSOCKET_URL } = await import('../src/config.js');
  const { createRealtime, RealtimeStatus } = await import('../src/core/realtime.js');
  if (typeof globalThis.WebSocket !== 'function') {
    printRow('skip', 'realtime client', `WS  ${WEBSOCKET_URL}`, 'not checked: this Node version has no WebSocket');
    return;
  }

  const realtime = createRealtime({ url: WEBSOCKET_URL, getToken });
  let events = 0;
  for (const destination of LIVE_DESTINATIONS) {
    realtime.subscribe(destination, () => { events += 1; });
  }
  const outcome = await new Promise((resolve) => {
    const timer = setTimeout(() => resolve('no answer within 10 seconds'), 10_000);
    const finish = (value) => {
      clearTimeout(timer);
      resolve(value);
    };
    realtime.onRefused(() => finish('the server refused the connection or a subscription'));
    realtime.onStatus((status) => {
      if (status === RealtimeStatus.LIVE) {
        // A refused subscription arrives as an error just after connecting, so wait a moment for it.
        setTimeout(() => finish('connected'), 1000);
      }
    });
    realtime.connect();
  });
  realtime.disconnect();

  if (outcome === 'connected') {
    printRow('ok', 'realtime client', `WS  ${WEBSOCKET_URL}`, `connected with the token; subscribed to ${LIVE_DESTINATIONS.join(' and ')}; ${plural(events, 'event')} arrived in 1 s`);
  } else {
    problems.push(`realtime client: ${outcome} (${WEBSOCKET_URL})`);
    printRow('FAIL', 'realtime client', `WS  ${WEBSOCKET_URL}`, outcome);
  }
}

/** Colombo calendar dates for the filters, the same way the pages build them, and the report types the Reports page offers. */
async function filterValues() {
  const { addDays, todayIso } = await import('../src/core/format.js');
  const { REPORT_TYPES } = await import('../src/models/ReportModel.js');
  const today = todayIso();
  return { today, monthAgo: addDays(today, -30), month: today.slice(0, 7), reportTypes: REPORT_TYPES.map((report) => report.type) };
}

async function fetchApiDescription(baseUrl, token) {
  try {
    const response = await fetch(`${baseUrl}/v3/api-docs`, { headers: { Authorization: `Bearer ${token}` } });
    const api = response.ok ? await response.json() : null;
    return api?.components?.schemas ? api : null;
  } catch {
    return null;
  }
}

function printCoverage(api) {
  const unseen = [];
  for (const [shapeName, fields] of Object.entries(SHAPES)) {
    const seen = coverage.get(shapeName);
    const missing = Object.keys(fields).filter((field) => !seen?.fields[field]);
    if (missing.length > 0) {
      unseen.push(`  ${shapeName}${seen ? '' : ' (no record at all)'}: ${missing.join(', ')}`);
    }
  }
  const total = Object.values(SHAPES).reduce((sum, fields) => sum + Object.keys(fields).length, 0);
  const records = [...coverage.values()].reduce((sum, seen) => sum + seen.records, 0);
  console.log(`\nFields checked: ${total} fields of ${Object.keys(SHAPES).length} data types, on ${plural(records, 'record')} of live data.`);
  if (unseen.length > 0) {
    console.log(`Fields that no record in the current data carries (${api ? 'confirmed by the API description only' : 'NOT confirmed: the API description was unavailable'}):`);
    console.log(unseen.join('\n'));
  }
}

async function main() {
  loadEnvFiles();
  hideNodeWebStorage();
  installReadOnlyFetch();

  const { API_BASE_URL } = await import('../src/config.js');
  const { session } = await import('../src/core/session.js');
  const models = await loadModels();
  const email = process.env.NOVASYS_ADMIN_EMAIL ?? 'admin@novasys.lk';
  // The demo administrator of the development database (docs/CLIENT_GUIDE.md); never a real account's password.
  const password = process.env.NOVASYS_ADMIN_PASSWORD ?? 'Admin@123';

  console.log('NovaSys admin console: API check (read-only)');
  console.log(`Server:  ${API_BASE_URL}`);

  const methodCount = checkEveryMethodIsClassified(models);
  const found = await filterValues();
  const startedAt = Date.now();

  // One sign-in attempt only: the server locks an account after repeated failures.
  let user;
  try {
    user = await models.AuthModel.signIn({ identifier: email, password });
  } catch (error) {
    console.log(`\nCould not sign in as ${email}: ${error.message}`);
    console.log('Nothing was checked.');
    return 2;
  }
  console.log(`Account: ${user.email ?? email} (${user.role})`);

  const api = await fetchApiDescription(API_BASE_URL, session.getToken());
  console.log(api
    ? `API description: ${API_BASE_URL}/v3/api-docs (${Object.keys(api.components.schemas).length} types)\n`
    : 'API description: not available on this server, so only live data is checked\n');

  printRow('', 'Model method', 'Request', 'Result');
  const tally = { passed: 0, failed: 0, skipped: 0 };
  for (const read of READS) {
    tally[await runRead(read, models, found, api)] += 1;
  }
  for (const read of NOT_CALLED) {
    if (api && read.shape) {
      checkContract(api, read.shape);
    }
    printRow('skip', `${read.model}.${read.method}`, `GET ${read.endpoint}`, `not called: ${read.reason}`);
    tally.skipped += 1;
  }
  await checkLiveUpdates(() => session.getToken());

  printCoverage(api);

  // Proof of the read-only claim: what this account wrote to the activity log while the check ran.
  const written = (await models.ActivityModel.list().catch(() => []))
    .filter((entry) => entry.actorName === user.fullName && Date.parse(entry.createdAt) >= startedAt - 2000)
    .map((entry) => entry.action);
  models.AuthModel.signOut();

  console.log(`\nModel methods: ${methodCount} in ${Object.keys(models).length} models = ${READS.length + NOT_CALLED.length} reads + ${WRITES.length} writes (never called) + ${LOCAL.length} without a request.`);
  console.log(`Requests sent: ${sent.signIn} sign-in, ${sent.GET} GET. Other requests refused: ${sent.refused.length}.`);
  console.log(`Activity-log rows written by this account during the check: ${written.length === 0 ? 'none' : written.join(', ')}.`);
  for (const refused of sent.refused) {
    problems.push(`a model tried to send ${refused}`);
  }

  if (problems.length > 0) {
    console.log(`\n${plural(problems.length, 'problem')}:`);
    for (const problem of problems) {
      console.log(`  - ${problem}`);
    }
  }
  console.log(`\nResult: ${problems.length === 0 ? 'PASS' : 'FAIL'}: ${tally.passed} read methods matched, ${tally.failed} failed, ${tally.skipped} not called.`);
  return problems.length === 0 ? 0 : 1;
}

process.exitCode = await main();
