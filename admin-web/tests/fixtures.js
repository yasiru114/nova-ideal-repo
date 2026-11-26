// Sample backend data for the page tests. Every object follows the schema of the same name in
// docs/openapi.json. It deliberately includes what the demo database does not have: a trip in
// progress, an open SOS alert, an audit entry, notifications and a recorded GPS path.
//
// HOSTILE is placed in fields that parents and drivers type themselves. The page tests check
// that it always arrives on screen as text.

import { encodePolyline, errorResponse, mockBackend } from './helpers.js';

export const HOSTILE = '<img src=x onerror="alert(1)">';

// Places of the sample routes. A road between two of them bends through the points in between,
// so a leg drawn along the road has more points than the two stops it joins.
const DRIVER_HOME = [6.8649, 79.8997];
const TEMPLE_ROAD = [6.872, 79.889];
const LAKE_VIEW = [6.876, 79.885];
const VISAKHA = [6.8892, 79.8571];
const ROYAL = [6.9049, 79.8612];
export const ROADS = {
  homeToTemple: [DRIVER_HOME, [6.8668, 79.8975], [6.8695, 79.8931], TEMPLE_ROAD],
  templeToLake: [TEMPLE_ROAD, [6.8741, 79.8872], LAKE_VIEW],
  lakeToVisakha: [LAKE_VIEW, [6.8801, 79.8779], [6.8846, 79.8655], VISAKHA],
  visakhaToRoyal: [VISAKHA, [6.8961, 79.8583], ROYAL],
  homeToRoyal: [DRIVER_HOME, [6.88, 79.885], [6.895, 79.868], ROYAL],
  royalToLake: [ROYAL, [6.89, 79.875], LAKE_VIEW],
};

const minutesAgo = (minutes, now) => new Date(now - minutes * 60_000).toISOString();
// Dates are the server's dates: the calendar day in Colombo (UTC+5:30, no daylight saving time).
const COLOMBO_OFFSET_MS = 5.5 * 3_600_000;
const dayOffset = (days, now) => new Date(now + COLOMBO_OFFSET_MS + days * 86_400_000).toISOString().slice(0, 10);

export function buildFixtures(now = Date.now()) {
  const today = dayOffset(0, now);
  const month = today.slice(0, 7);

  const schools = [
    { id: 1, name: 'Royal College', address: 'Rajakeeya Mawatha, Colombo 07', latitude: 6.9049, longitude: 79.8612, morningBell: '07:30:00', afternoonClose: '13:30:00' },
    { id: 2, name: 'Visakha Vidyalaya', address: 'Vajira Road, Colombo 05', latitude: 6.8892, longitude: 79.8571, morningBell: '07:30:00', afternoonClose: '13:30:00' },
  ];

  const vehicle = { id: 1, registrationNo: 'WP NB-4521', model: 'Toyota HiAce', modelYear: 2019, capacity: 12, airConditioned: true, femaleAttendant: true, status: 'ACTIVE' };

  const drivers = [
    {
      id: 1, userId: 11, fullName: 'Ruwan Jayasinghe', phone: '0771000001', email: 'ruwan@novasys.lk', accountStatus: 'ACTIVE',
      licenseNo: 'B1234567', nicNo: '851234567V', verificationStatus: 'APPROVED', reviewNote: null, reviewedAt: minutesAgo(60 * 24 * 20, now),
      suspended: false, suspensionReason: null, suspendedAt: null, pricePerKm: 45, homeAddress: 'Nugegoda', homeLatitude: 6.8649, homeLongitude: 79.8997,
      pickupAreas: 'Nugegoda, Kirulapone', bankName: 'Bank of Ceylon', bankAccountNo: '001234567', ratingAverage: 4.5, ratingCount: 2, standby: false,
      schools, vehicle, morningSeatsUsed: 2, afternoonSeatsUsed: 2, profileComplete: true, createdAt: minutesAgo(60 * 24 * 40, now),
    },
    {
      id: 2, userId: 12, fullName: 'Sunil Bandara', phone: '0771000002', email: 'sunil@novasys.lk', accountStatus: 'ACTIVE',
      licenseNo: 'B7654321', nicNo: '881234567V', verificationStatus: 'UNDER_REVIEW', reviewNote: null, reviewedAt: null,
      suspended: false, suspensionReason: null, suspendedAt: null, pricePerKm: 40, homeAddress: HOSTILE, homeLatitude: 6.87, homeLongitude: 79.89,
      pickupAreas: 'Dehiwala', bankName: null, bankAccountNo: null, ratingAverage: null, ratingCount: 0, standby: false,
      schools: [schools[0]], vehicle: { id: 2, registrationNo: 'WP CAB-1188', model: 'Nissan Caravan', modelYear: 2017, capacity: 10, airConditioned: false, femaleAttendant: false, status: 'ACTIVE' },
      morningSeatsUsed: 0, afternoonSeatsUsed: 0, profileComplete: true, createdAt: minutesAgo(60 * 24 * 4, now),
    },
    {
      id: 3, userId: 13, fullName: 'Nimal Silva', phone: '0771000003', email: 'nimal@novasys.lk', accountStatus: 'ACTIVE',
      licenseNo: 'B1112223', nicNo: '791234567V', verificationStatus: 'APPROVED', reviewNote: null, reviewedAt: minutesAgo(60 * 24 * 30, now),
      suspended: true, suspensionReason: HOSTILE, suspendedAt: minutesAgo(60 * 24 * 2, now), pricePerKm: 42, homeAddress: 'Maharagama', homeLatitude: 6.848, homeLongitude: 79.926,
      pickupAreas: 'Maharagama', bankName: 'Sampath Bank', bankAccountNo: '009876543', ratingAverage: 3, ratingCount: 1, standby: true,
      schools: [schools[1]], vehicle: { id: 3, registrationNo: 'WP PH-7790', model: 'Toyota Coaster', modelYear: 2015, capacity: 25, airConditioned: false, femaleAttendant: true, status: 'MAINTENANCE' },
      morningSeatsUsed: 0, afternoonSeatsUsed: 0, profileComplete: true, createdAt: minutesAgo(60 * 24 * 50, now),
    },
    {
      id: 4, userId: 14, fullName: 'Asanka Fernando', phone: '0771000004', email: 'asanka@novasys.lk', accountStatus: 'ACTIVE',
      licenseNo: 'B5556667', nicNo: '901234567V', verificationStatus: 'APPROVED', reviewNote: null, reviewedAt: minutesAgo(60 * 24 * 10, now),
      suspended: false, suspensionReason: null, suspendedAt: null, pricePerKm: 44, homeAddress: 'Kotte', homeLatitude: 6.89, homeLongitude: 79.9,
      pickupAreas: 'Kotte, Rajagiriya', bankName: 'Commercial Bank', bankAccountNo: '005554443', ratingAverage: 5, ratingCount: 1, standby: true,
      schools, vehicle: { id: 4, registrationNo: 'WP KX-3310', model: 'Toyota HiAce', modelYear: 2021, capacity: 14, airConditioned: true, femaleAttendant: false, status: 'ACTIVE' },
      morningSeatsUsed: 1, afternoonSeatsUsed: 0, profileComplete: true, createdAt: minutesAgo(60 * 24 * 25, now),
    },
  ];

  const assignmentSummary = { assignmentId: 100, driverId: 1, driverName: 'Ruwan Jayasinghe', driverPhone: '0771000001', vehicleRegistrationNo: 'WP NB-4521', vehicleModel: 'Toyota HiAce', plan: 'BOTH', monthlyFee: 7920, startDate: dayOffset(-30, now), driverRating: 4.5 };

  const students = [
    {
      id: 10, fullName: 'Sanuli Perera', dateOfBirth: '2016-03-14', grade: 'Grade 4', school: schools[1], pickupAddress: '12 Temple Road, Nugegoda', pickupLatitude: 6.872, pickupLongitude: 79.889,
      allergies: 'Peanuts', medicalNotes: HOSTILE, emergencyContactName: 'Nirmala Perera', emergencyContactPhone: '0712000009',
      pickupPeople: [{ id: 1, name: HOSTILE, relation: 'Grandmother', phone: '0712000008' }], assignment: assignmentSummary, parentId: 5, parentName: 'Kamal Perera', parentPhone: '0712000001',
    },
    {
      id: 11, fullName: 'Kavin Perera', dateOfBirth: '2013-08-02', grade: 'Grade 7', school: schools[0], pickupAddress: '8 Lake View, Kirulapone', pickupLatitude: 6.876, pickupLongitude: 79.885,
      allergies: null, medicalNotes: null, emergencyContactName: 'Nirmala Perera', emergencyContactPhone: '0712000009',
      pickupPeople: [], assignment: { ...assignmentSummary, assignmentId: 101 }, parentId: 5, parentName: 'Kamal Perera', parentPhone: '0712000001',
    },
    {
      id: 12, fullName: HOSTILE, dateOfBirth: '2015-01-20', grade: 'Grade 5', school: schools[0], pickupAddress: '4 Lake Drive, Rajagiriya', pickupLatitude: 6.906, pickupLongitude: 79.895,
      allergies: null, medicalNotes: null, emergencyContactName: null, emergencyContactPhone: null,
      pickupPeople: [], assignment: null, parentId: 6, parentName: 'Dilani Fernando', parentPhone: '0712000002',
    },
  ];

  const parents = [
    { id: 5, userId: 21, fullName: 'Kamal Perera', phone: '0712000001', email: 'kamal@example.lk', address: '12 Temple Road, Nugegoda', status: 'ACTIVE', children: 2, createdAt: minutesAgo(60 * 24 * 35, now), lastLoginAt: minutesAgo(90, now) },
    { id: 6, userId: 22, fullName: 'Dilani Fernando', phone: '0712000002', email: 'dilani@example.lk', address: HOSTILE, status: 'DISABLED', children: 1, createdAt: minutesAgo(60 * 24 * 12, now), lastLoginAt: null },
  ];

  const tripBase = { tripDate: today, driverId: 1, driverName: 'Ruwan Jayasinghe', driverPhone: '0771000001', vehicleRegistrationNo: 'WP NB-4521', totalStudents: 2, absent: 0, noShow: 0, schools: 2 };
  const liveTrip = { ...tripBase, id: 7, tripType: 'MORNING', status: 'IN_PROGRESS', scheduledStart: minutesAgo(40, now), startedAt: minutesAgo(35, now), completedAt: null, expected: 1, boarded: 1, droppedOff: 0, lastLatitude: 6.878, lastLongitude: 79.88, lastSpeed: 32, lastHeading: 310, lastLocationAt: minutesAgo(0.2, now), locationStale: false };
  const staleTrip = { ...tripBase, id: 9, driverId: 4, driverName: 'Asanka Fernando', driverPhone: '0771000004', vehicleRegistrationNo: 'WP KX-3310', tripType: 'MORNING', status: 'IN_PROGRESS', scheduledStart: minutesAgo(50, now), startedAt: minutesAgo(45, now), completedAt: null, totalStudents: 1, expected: 0, boarded: 1, droppedOff: 0, lastLatitude: 6.895, lastLongitude: 79.89, lastSpeed: 0, lastHeading: 0, lastLocationAt: minutesAgo(7, now), locationStale: true };
  const scheduledTrip = { ...tripBase, id: 8, tripType: 'AFTERNOON', status: 'SCHEDULED', scheduledStart: minutesAgo(-300, now), startedAt: null, completedAt: null, expected: 2, boarded: 0, droppedOff: 0, lastLatitude: null, lastLongitude: null, lastSpeed: null, lastHeading: null, lastLocationAt: null, locationStale: false };
  const completedTrip = { ...tripBase, id: 6, tripDate: dayOffset(-1, now), tripType: 'MORNING', status: 'COMPLETED', scheduledStart: minutesAgo(60 * 25, now), startedAt: minutesAgo(60 * 25, now), completedAt: minutesAgo(60 * 24, now), expected: 0, boarded: 0, droppedOff: 2, lastLatitude: 6.9049, lastLongitude: 79.8612, lastSpeed: 0, lastHeading: 0, lastLocationAt: minutesAgo(60 * 24, now), locationStale: true };

  const sos = {
    id: 3, status: 'ACTIVE', sosType: 'BREAKDOWN', message: HOSTILE, latitude: 6.878, longitude: 79.88, createdAt: minutesAgo(4, now), tripId: 7, tripType: 'MORNING',
    driverId: 1, driverName: 'Ruwan Jayasinghe', driverPhone: '0771000001', vehicleRegistrationNo: 'WP NB-4521', studentsOnBoard: 1, parentsNotified: false,
    acknowledgedByName: null, acknowledgedAt: null, resolvedAt: null, resolution: null,
  };

  const roster = [
    { attendanceId: 1, studentId: 10, studentName: 'Sanuli Perera', grade: 'Grade 4', schoolId: 2, schoolName: 'Visakha Vidyalaya', status: 'BOARDED', absenceReason: null, boardedAt: minutesAgo(20, now), droppedAt: null, receivedBy: null, handoverIssue: false, pickupAddress: '12 Temple Road, Nugegoda', pickupLatitude: 6.872, pickupLongitude: 79.889, allergies: 'Peanuts', medicalNotes: HOSTILE, parentName: 'Kamal Perera', parentPhone: '0712000001', pickupPeople: [] },
    { attendanceId: 2, studentId: 11, studentName: 'Kavin Perera', grade: 'Grade 7', schoolId: 1, schoolName: 'Royal College', status: 'EXPECTED', absenceReason: null, boardedAt: null, droppedAt: null, receivedBy: null, handoverIssue: false, pickupAddress: '8 Lake View, Kirulapone', pickupLatitude: 6.876, pickupLongitude: 79.885, allergies: null, medicalNotes: null, parentName: 'Kamal Perera', parentPhone: '0712000001', pickupPeople: [] },
  ];
  // The stops of a morning trip in the order the driver follows: the homes, then the schools.
  // A trip has no START stop: its first leg begins at startLatitude/startLongitude. Each stop
  // carries the road from the stop before it. Sanuli has boarded, so the first stop is done.
  const stops = [
    { key: 'P:6.872,79.889', order: 1, stopType: 'PICKUP', name: '12 Temple Road, Nugegoda', latitude: 6.872, longitude: 79.889, studentIds: [10], distanceFromPreviousKm: 1.62, minutesFromPrevious: 4, path: encodePolyline(ROADS.homeToTemple), done: true },
    { key: 'P:6.876,79.885', order: 2, stopType: 'PICKUP', name: '8 Lake View, Kirulapone', latitude: 6.876, longitude: 79.885, studentIds: [11], distanceFromPreviousKm: 0.71, minutesFromPrevious: 2, path: encodePolyline(ROADS.templeToLake), done: false },
    { key: 'S:2', order: 3, stopType: 'SCHOOL', name: 'Visakha Vidyalaya', latitude: 6.8892, longitude: 79.8571, studentIds: [10], distanceFromPreviousKm: 3.9, minutesFromPrevious: 9, path: encodePolyline(ROADS.lakeToVisakha), done: false },
    { key: 'S:1', order: 4, stopType: 'SCHOOL', name: 'Royal College', latitude: 6.9049, longitude: 79.8612, studentIds: [11], distanceFromPreviousKm: 2.1, minutesFromPrevious: 5, path: encodePolyline(ROADS.visakhaToRoyal), done: false },
  ];
  // The afternoon goes the other way round: the school first, then the home.
  const afternoonStops = [
    { key: 'S:1', order: 1, stopType: 'SCHOOL', name: 'Royal College', latitude: 6.9049, longitude: 79.8612, studentIds: [11], distanceFromPreviousKm: 5.4, minutesFromPrevious: 13, path: encodePolyline(ROADS.homeToRoyal), done: false },
    { key: 'P:6.876,79.885', order: 2, stopType: 'DROPOFF', name: '8 Lake View, Kirulapone', latitude: 6.876, longitude: 79.885, studentIds: [11], distanceFromPreviousKm: 4.6, minutesFromPrevious: 11, path: encodePolyline(ROADS.royalToLake), done: false },
  ];
  const stopsOf = (trip) => {
    if (trip.tripType === 'AFTERNOON') {
      return afternoonStops;
    }
    return trip.status === 'COMPLETED' ? stops.map((stop) => ({ ...stop, done: true })) : stops;
  };
  const tripDetail = (trip, activeSos = null) => {
    const afternoon = trip.tripType === 'AFTERNOON';
    return { trip, roster, stops: stopsOf(trip), totalDistanceKm: afternoon ? 10 : 8.33, estimatedMinutes: 28, roadBased: true, startLatitude: DRIVER_HOME[0], startLongitude: DRIVER_HOME[1], activeSos };
  };

  const path = [
    { latitude: 6.8649, longitude: 79.8997, speed: 0, heading: 0, recordedAt: minutesAgo(35, now) },
    { latitude: 6.872, longitude: 79.889, speed: 28, heading: 300, recordedAt: minutesAgo(22, now) },
    { latitude: 6.878, longitude: 79.88, speed: 32, heading: 310, recordedAt: minutesAgo(1, now) },
  ];
  const geofenceEvents = [
    { id: 1, geofenceName: 'Pickup: Sanuli Perera', fenceType: 'PICKUP', eventType: 'APPROACHING', distanceMeters: 420, occurredAt: minutesAgo(24, now) },
    { id: 2, geofenceName: 'Pickup: Sanuli Perera', fenceType: 'PICKUP', eventType: 'ENTER', distanceMeters: 60, occurredAt: minutesAgo(22, now) },
  ];

  // A stored route begins with a START stop (the driver's home point), to which no road leads.
  // Every other stop carries the road from the stop before it, its length and its driving time.
  const routeStops = [
    { id: 1, stopOrder: 0, stopType: 'START', name: 'Driver start point', latitude: 6.8649, longitude: 79.8997, studentId: null, schoolId: null, distanceFromPreviousKm: 0, minutesFromPrevious: 0, path: null },
    { id: 2, stopOrder: 1, stopType: 'PICKUP', name: 'Sanuli Perera', latitude: 6.872, longitude: 79.889, studentId: 10, schoolId: null, distanceFromPreviousKm: 1.62, minutesFromPrevious: 4, path: encodePolyline(ROADS.homeToTemple) },
    { id: 3, stopOrder: 2, stopType: 'PICKUP', name: HOSTILE, latitude: 6.876, longitude: 79.885, studentId: 11, schoolId: null, distanceFromPreviousKm: 0.71, minutesFromPrevious: 2, path: encodePolyline(ROADS.templeToLake) },
    { id: 4, stopOrder: 3, stopType: 'SCHOOL', name: 'Visakha Vidyalaya', latitude: 6.8892, longitude: 79.8571, studentId: null, schoolId: 2, distanceFromPreviousKm: 3.9, minutesFromPrevious: 9, path: encodePolyline(ROADS.lakeToVisakha) },
    { id: 5, stopOrder: 4, stopType: 'SCHOOL', name: 'Royal College', latitude: 6.9049, longitude: 79.8612, studentId: null, schoolId: 1, distanceFromPreviousKm: 2.1, minutesFromPrevious: 5, path: encodePolyline(ROADS.visakhaToRoyal) },
  ];
  const routes = [
    { id: 1, driverId: 1, driverName: 'Ruwan Jayasinghe', vehicleRegistrationNo: 'WP NB-4521', tripType: 'MORNING', name: 'Morning route', totalDistanceKm: 8.33, estimatedMinutes: 28, manualOrder: false, roadBased: true, updatedAt: minutesAgo(600, now), stops: routeStops },
    {
      id: 2, driverId: 1, driverName: 'Ruwan Jayasinghe', vehicleRegistrationNo: 'WP NB-4521', tripType: 'AFTERNOON', name: 'Afternoon route', totalDistanceKm: 10, estimatedMinutes: 28, manualOrder: true, roadBased: true, updatedAt: minutesAgo(600, now),
      stops: [
        { id: 6, stopOrder: 0, stopType: 'START', name: 'Driver start point', latitude: 6.8649, longitude: 79.8997, studentId: null, schoolId: null, distanceFromPreviousKm: 0, minutesFromPrevious: 0, path: null },
        { id: 7, stopOrder: 1, stopType: 'SCHOOL', name: 'Royal College', latitude: 6.9049, longitude: 79.8612, studentId: null, schoolId: 1, distanceFromPreviousKm: 5.4, minutesFromPrevious: 13, path: encodePolyline(ROADS.homeToRoyal) },
        { id: 8, stopOrder: 2, stopType: 'DROPOFF', name: 'Kavin Perera', latitude: 6.876, longitude: 79.885, studentId: 11, schoolId: null, distanceFromPreviousKm: 4.6, minutesFromPrevious: 11, path: encodePolyline(ROADS.royalToLake) },
      ],
    },
  ];
  const geofences = [
    { id: 1, name: 'Pickup: Sanuli Perera', fenceType: 'PICKUP', latitude: 6.872, longitude: 79.889, radiusMeters: 150, studentId: 10, schoolId: null },
    { id: 2, name: 'School: Royal College', fenceType: 'SCHOOL', latitude: 6.9049, longitude: 79.8612, radiusMeters: 200, studentId: null, schoolId: 1 },
    { id: 3, name: 'School: Visakha Vidyalaya', fenceType: 'SCHOOL', latitude: 6.8892, longitude: 79.8571, radiusMeters: 200, studentId: null, schoolId: 2 },
  ];

  const assignments = [
    { id: 100, status: 'ACTIVE', plan: 'BOTH', monthlyFee: 7920, distanceKm: 4, startDate: dayOffset(-30, now), endDate: null, studentId: 10, studentName: 'Sanuli Perera', grade: 'Grade 4', schoolName: 'Visakha Vidyalaya', pickupAddress: '12 Temple Road, Nugegoda', parentId: 5, parentName: 'Kamal Perera', parentPhone: '0712000001', driverId: 1, driverName: 'Ruwan Jayasinghe', driverPhone: '0771000001', vehicleRegistrationNo: 'WP NB-4521', vehicleModel: 'Toyota HiAce' },
    { id: 101, status: 'ACTIVE', plan: 'MORNING', monthlyFee: 3960, distanceKm: 4, startDate: dayOffset(-30, now), endDate: null, studentId: 11, studentName: 'Kavin Perera', grade: 'Grade 7', schoolName: 'Royal College', pickupAddress: '8 Lake View, Kirulapone', parentId: 5, parentName: 'Kamal Perera', parentPhone: '0712000001', driverId: 1, driverName: 'Ruwan Jayasinghe', driverPhone: '0771000001', vehicleRegistrationNo: 'WP NB-4521', vehicleModel: 'Toyota HiAce' },
  ];
  const audits = [{ id: 1, studentId: 11, studentName: 'Kavin Perera', fromDriverName: 'Nimal Silva', toDriverName: 'Ruwan Jayasinghe', reason: HOSTILE, performedByName: 'Nadeesha Admin', createdAt: minutesAgo(60 * 24 * 2, now) }];

  const invoices = [
    { id: 1, invoiceNo: `INV-${month.replace('-', '')}-0001`, billingMonth: month, amount: 11880, dueDate: dayOffset(5, now), status: 'UNPAID', paidAt: null, lastReminderOn: null, parentId: 5, parentName: 'Kamal Perera', parentPhone: '0712000001', lines: [{ studentId: 10, studentName: 'Sanuli Perera', driverId: 1, driverName: 'Ruwan Jayasinghe', description: 'Both trips', amount: 7920 }, { studentId: 11, studentName: 'Kavin Perera', driverId: 1, driverName: 'Ruwan Jayasinghe', description: 'Morning only', amount: 3960 }] },
    { id: 2, invoiceNo: 'INV-202610-0002', billingMonth: '2026-10', amount: 7920, dueDate: dayOffset(-20, now), status: 'OVERDUE', paidAt: null, lastReminderOn: dayOffset(-3, now), parentId: 6, parentName: 'Dilani Fernando', parentPhone: '0712000002', lines: [{ studentId: 12, studentName: HOSTILE, driverId: 1, driverName: 'Ruwan Jayasinghe', description: 'Both trips', amount: 7920 }] },
    { id: 3, invoiceNo: 'INV-202610-0001', billingMonth: '2026-10', amount: 11880, dueDate: dayOffset(-20, now), status: 'PAID', paidAt: minutesAgo(60 * 24 * 22, now), lastReminderOn: null, parentId: 5, parentName: 'Kamal Perera', parentPhone: '0712000001', lines: [{ studentId: 10, studentName: 'Sanuli Perera', driverId: 1, driverName: 'Ruwan Jayasinghe', description: 'Both trips', amount: 7920 }] },
  ];
  const payments = [
    { id: 1, invoiceId: 3, invoiceNo: 'INV-202610-0001', billingMonth: '2026-10', amount: 11880, method: 'CARD', methodDetail: 'Card ending 4242', status: 'SUCCESS', receiptNo: 'RCP-000001', failureReason: null, createdAt: minutesAgo(60 * 24 * 22, now), parentName: 'Kamal Perera' },
    { id: 2, invoiceId: 2, invoiceNo: 'INV-202610-0002', billingMonth: '2026-10', amount: 7920, method: 'MOBILE_WALLET', methodDetail: 'eZ Cash', status: 'FAILED', receiptNo: null, failureReason: 'The simulated bank declined the payment.', createdAt: minutesAgo(60 * 24 * 21, now), parentName: 'Dilani Fernando' },
  ];
  const payouts = [
    { id: 4, driverId: 1, driverName: 'Ruwan Jayasinghe', payoutMonth: '2026-10', grossAmount: 11880, commission: 594, netAmount: 11286, status: 'SCHEDULED', reference: null, paidAt: null, bankName: 'Bank of Ceylon', bankAccountNo: '001234567' },
    { id: 5, driverId: 4, driverName: 'Asanka Fernando', payoutMonth: '2026-09', grossAmount: 7920, commission: 396, netAmount: 7524, status: 'PAID', reference: 'PO-202609-0001', paidAt: minutesAgo(60 * 24 * 40, now), bankName: 'Commercial Bank', bankAccountNo: '005554443' },
  ];
  const billingSummary = { month, billed: 19800, collected: 11880, outstanding: 7920, overdue: 7920, overdueCount: 1, unpaidCount: 1 };

  const tickets = [
    { ref: 'C-3', id: 3, kind: 'COMPLAINT', category: 'Driver behaviour', requestType: null, subject: 'Late pickup', message: HOSTILE, status: 'OPEN', response: null, createdAt: minutesAgo(180, now), respondedAt: null, respondedByName: null, submittedById: 21, submittedByName: 'Kamal Perera', submittedByRole: 'PARENT', submittedByPhone: '0712000001', studentName: 'Sanuli Perera', againstDriverName: 'Ruwan Jayasinghe', dateFrom: null, dateTo: null },
    { ref: 'S-3', id: 3, kind: 'SERVICE_REQUEST', category: null, requestType: 'DRIVER_LEAVE', subject: 'Leave on Friday', message: 'I need a day off for a family event.', status: 'RESOLVED', response: 'Approved. A standby driver will cover the trips.', createdAt: minutesAgo(60 * 30, now), respondedAt: minutesAgo(60 * 26, now), respondedByName: 'Nadeesha Admin', submittedById: 11, submittedByName: 'Ruwan Jayasinghe', submittedByRole: 'DRIVER', submittedByPhone: '0771000001', studentName: null, againstDriverName: null, dateFrom: dayOffset(3, now), dateTo: dayOffset(3, now) },
  ];
  const ratings = [
    { id: 1, stars: 5, feedback: 'Always on time.', parentName: 'Kamal Perera', driverId: 1, driverName: 'Ruwan Jayasinghe', ratingPeriod: '2026-10', createdAt: minutesAgo(60 * 24 * 9, now) },
    { id: 2, stars: 4, feedback: HOSTILE, parentName: 'Dilani Fernando', driverId: 1, driverName: 'Ruwan Jayasinghe', ratingPeriod: '2026-10', createdAt: minutesAgo(60 * 24 * 8, now) },
    { id: 3, stars: 3, feedback: null, parentName: 'Kamal Perera', driverId: 3, driverName: 'Nimal Silva', ratingPeriod: '2026-09', createdAt: minutesAgo(60 * 24 * 38, now) },
  ];

  const report = { type: 'TRIPS', title: 'Trip report', from: dayOffset(-29, now), to: today, columns: ['Date', 'Trip', 'Driver', 'Students', 'On time'], rows: [[dayOffset(-1, now), 'MORNING', 'Ruwan Jayasinghe', 2, true], [today, 'MORNING', HOSTILE, 2, false]], generatedAt: minutesAgo(0, now) };

  // refType and refId as the server sets them (docs/CLIENT_GUIDE.md, "Notification links").
  const notifications = [
    { id: 31, type: 'EMERGENCY', title: 'SOS raised', message: 'Ruwan Jayasinghe reported a vehicle breakdown.', read: false, refType: 'Sos', refId: 3, createdAt: minutesAgo(4, now) },
    { id: 30, type: 'VERIFICATION', title: 'Documents submitted', message: HOSTILE, read: true, refType: 'Driver', refId: 2, createdAt: minutesAgo(600, now) },
    { id: 29, type: 'SUPPORT', title: 'New complaint C-3', message: 'Kamal Perera (parent): Late pickup', read: true, refType: 'COMPLAINT', refId: 3, createdAt: minutesAgo(900, now) },
    { id: 28, type: 'SYSTEM', title: 'Welcome to NovaSys', message: 'Your administrator account is ready.', read: true, refType: null, refId: null, createdAt: minutesAgo(60 * 24 * 40, now) },
  ];
  const activity = [
    { id: 9, actorId: 1, actorName: 'Nadeesha Admin', action: 'BROADCAST_NOTIFICATION', entityType: 'Notification', entityId: null, details: 'Sent "Holiday notice" to 3 parents', createdAt: minutesAgo(120, now) },
    { id: 8, actorId: 1, actorName: 'Nadeesha Admin', action: 'SUSPEND_DRIVER', entityType: 'Driver', entityId: 3, details: HOSTILE, createdAt: minutesAgo(60 * 24 * 2, now) },
    { id: 7, actorId: 11, actorName: 'Ruwan Jayasinghe', action: 'START_TRIP', entityType: 'Trip', entityId: 7, details: null, createdAt: minutesAgo(35, now) },
  ];
  const dashboard = {
    parents: 2, students: 3, drivers: 4, driversApproved: 3, pendingVerifications: 1, suspendedDrivers: 1, vehicles: 4, activeAssignments: 2,
    tripsToday: 3, tripsInProgress: 2, tripsCompletedToday: 0, studentsOnBoard: 2, absentToday: 0, openTickets: 1, activeSos: 1,
    collectedThisMonth: 11880, outstanding: 7920, overdueInvoices: 1,
    tripsLast7Days: Array.from({ length: 7 }, (unused, index) => ({ date: dayOffset(index - 6, now), completed: index === 6 ? 0 : 2, total: index === 6 ? 3 : 2 })),
    attention: [
      { kind: 'SOS', title: 'Open SOS alert', detail: 'Ruwan Jayasinghe: vehicle breakdown', link: 'live' },
      { kind: 'VERIFICATION', title: '1 driver is waiting for verification', detail: 'Sunil Bandara', link: 'verification' },
      { kind: 'PAYMENT', title: '1 invoice is overdue', detail: HOSTILE, link: 'payments' },
    ],
  };
  const settings = { timezone: 'Asia/Colombo', staleLocationSeconds: 60, commissionRate: 0.05, paymentDueDay: 10, averageSpeedKmh: 25, roadDirections: true };

  const slot = (docType, label, document) => ({ docType, label, required: true, document });
  const document = (id, docType, label, status, extra = {}) => ({ id, docType, label, required: true, fileName: `${docType.toLowerCase()}.png`, contentType: 'image/png', sizeBytes: 20480, status, reviewNote: null, uploadedAt: minutesAgo(60 * 24 * 3, now), ...extra });
  const documents = [
    slot('DRIVING_LICENCE', 'Driving licence', document(9, 'DRIVING_LICENCE', 'Driving licence', 'PENDING')),
    slot('NATIONAL_ID', 'National identity card', document(10, 'NATIONAL_ID', 'National identity card', 'APPROVED')),
    slot('POLICE_CLEARANCE', 'Police clearance', document(11, 'POLICE_CLEARANCE', 'Police clearance', 'REJECTED', { reviewNote: HOSTILE })),
    slot('VEHICLE_REGISTRATION', 'Vehicle registration', null),
    slot('VEHICLE_INSURANCE', 'Vehicle insurance', document(12, 'VEHICLE_INSURANCE', 'Vehicle insurance', 'PENDING', { fileName: 'insurance.pdf', contentType: 'application/pdf' })),
  ];
  const driverDetail = (driver) => ({ driver, documents, assignments: driver.id === 1 ? assignments : [], reviews: ratings.filter((rating) => rating.driverId === driver.id) });

  return {
    schools, drivers, students, parents, liveTrip, staleTrip, scheduledTrip, completedTrip, sos, roster, stops, path, geofenceEvents, routes, geofences,
    assignments, audits, invoices, payments, payouts, billingSummary, tickets, ratings, report, notifications, activity, dashboard, settings, documents,
    tripDetail, driverDetail,
  };
}

/** Empty answers for every list, zero for every figure: a system nobody has used yet. */
function emptyAnswer(path) {
  if (path === '/api/admin/dashboard') {
    return { parents: 0, students: 0, drivers: 0, driversApproved: 0, pendingVerifications: 0, suspendedDrivers: 0, vehicles: 0, activeAssignments: 0, tripsToday: 0, tripsInProgress: 0, tripsCompletedToday: 0, studentsOnBoard: 0, absentToday: 0, openTickets: 0, activeSos: 0, collectedThisMonth: 0, outstanding: 0, overdueInvoices: 0, tripsLast7Days: [], attention: [] };
  }
  if (path === '/api/admin/billing/summary') {
    return { month: '2026-11', billed: 0, collected: 0, outstanding: 0, overdue: 0, overdueCount: 0, unpaidCount: 0 };
  }
  if (path === '/api/notifications/unread-count') {
    return { count: 0 };
  }
  if (path === '/api/settings') {
    return { timezone: 'Asia/Colombo', staleLocationSeconds: 60, commissionRate: 0.05, paymentDueDay: 10, averageSpeedKmh: 25, roadDirections: true };
  }
  if (path.startsWith('/api/admin/reports/')) {
    return { type: 'TRIPS', title: 'Trip report', from: '2026-10-27', to: '2026-11-25', columns: ['Date', 'Trip'], rows: [], generatedAt: '2026-11-25T02:00:00Z' };
  }
  return [];
}

/**
 * A fake NovaSys backend for the page tests.
 *   mode 'data'    answers with the fixtures above
 *   mode 'empty'   every list is empty
 *   mode 'failing' every data request answers 500 with a server message
 *   mode 'down'    the server cannot be reached at all
 * `routes` adds or replaces single endpoints ({ 'POST /api/...': body | handler }).
 */
export function fakeApi({ mode = 'data', routes = {}, now = Date.now() } = {}) {
  const data = buildFixtures(now);
  const always = {
    'GET /api/health': { status: 'UP' },
    'GET /api/auth/me': { id: 1, fullName: 'Nadeesha Admin', email: 'admin@novasys.lk', role: 'ADMIN', status: 'ACTIVE' },
  };
  const withData = {
    'GET /api/settings': data.settings,
    'GET /api/notifications': data.notifications,
    'GET /api/notifications/unread-count': { count: 1 },
    'GET /api/admin/dashboard': data.dashboard,
    'GET /api/admin/drivers': ({ query }) => (query.status ? data.drivers.filter((driver) => driver.verificationStatus === query.status) : data.drivers),
    ...Object.fromEntries(data.drivers.map((driver) => [`GET /api/admin/drivers/${driver.id}`, data.driverDetail(driver)])),
    'GET /api/admin/students': data.students,
    ...Object.fromEntries(data.students.map((student) => [`GET /api/admin/students/${student.id}`, student])),
    'GET /api/admin/parents': data.parents,
    'GET /api/admin/parents/5': { parent: data.parents[0], students: data.students.slice(0, 2), invoices: [data.invoices[0], data.invoices[2]] },
    'GET /api/admin/parents/6': { parent: data.parents[1], students: [data.students[2]], invoices: [data.invoices[1]] },
    'GET /api/admin/trips/live': [{ trip: data.liveTrip, activeSos: data.sos }, { trip: data.staleTrip, activeSos: null }],
    'GET /api/admin/trips': ({ query }) => {
      const all = [data.liveTrip, data.staleTrip, data.scheduledTrip, data.completedTrip];
      return query.status ? all.filter((trip) => trip.status === query.status) : all;
    },
    'GET /api/admin/trips/7': data.tripDetail(data.liveTrip, data.sos),
    'GET /api/admin/trips/9': data.tripDetail(data.staleTrip),
    'GET /api/admin/trips/8': data.tripDetail(data.scheduledTrip),
    'GET /api/admin/trips/6': data.tripDetail(data.completedTrip),
    ...Object.fromEntries([6, 7, 8, 9].flatMap((id) => [[`GET /api/admin/trips/${id}/path`, id === 8 ? [] : data.path], [`GET /api/admin/trips/${id}/geofence-events`, id === 8 ? [] : data.geofenceEvents]])),
    'GET /api/admin/sos': data.sos ? [data.sos] : [],
    'GET /api/admin/routes': data.routes,
    'GET /api/admin/geofences': data.geofences,
    'GET /api/schools': data.schools,
    'GET /api/admin/assignments': data.assignments,
    'GET /api/admin/assignments/audits': data.audits,
    'GET /api/admin/billing/summary': data.billingSummary,
    'GET /api/admin/invoices': ({ query }) => data.invoices.filter((invoice) => (!query.status || invoice.status === query.status) && (!query.month || invoice.billingMonth === query.month)),
    'GET /api/admin/payments': data.payments,
    'GET /api/admin/payouts': data.payouts,
    'GET /api/admin/tickets': ({ query }) => data.tickets.filter((ticket) => (!query.status || ticket.status === query.status) && (!query.kind || ticket.kind === query.kind)),
    'GET /api/admin/ratings': data.ratings,
    'GET /api/admin/reports/TRIPS': data.report,
    'GET /api/admin/activity': data.activity,
  };

  const fallbacks = {
    data: null,
    empty: (request) => (request.method === 'GET' ? emptyAnswer(request.path) : null),
    failing: () => errorResponse(500, 'The database is restarting'),
    down: () => {
      throw new TypeError('Failed to fetch');
    },
  };

  const answering = mode === 'down' ? {} : always;
  const backend = mockBackend({ ...answering, ...(mode === 'data' ? withData : {}), ...routes }, { fallback: fallbacks[mode] });
  return { ...backend, data };
}
