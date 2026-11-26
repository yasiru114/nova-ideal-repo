import { afterEach, beforeEach, describe, expect, it } from 'vitest';

import { session } from '../../src/core/session.js';
import { ActivityModel, actionsOf, filterActivity, recentBroadcasts } from '../../src/models/ActivityModel.js';
import { BillingModel, canRemind, collectionPercent, filterPayments, invoiceStudents, isValidMonth, paymentMethod } from '../../src/models/BillingModel.js';
import { DashboardModel, shapeDashboard } from '../../src/models/DashboardModel.js';
import { NotificationModel, addNotification, audienceSizes, unreadCountOf, validateBroadcast } from '../../src/models/NotificationModel.js';
import { ReportModel, defaultReportRange, reportRangeProblem } from '../../src/models/ReportModel.js';
import { MINUTES_PER_STOP, SettingsModel, shapeSettings } from '../../src/models/SettingsModel.js';
import { SupportModel, filterTickets, kindOfTicketRef, ratingsByDriver, responseRequired, ticketRef } from '../../src/models/SupportModel.js';
import { ADMIN_USER, errorResponse, mockBackend } from '../helpers.js';

beforeEach(() => {
  session.start({ token: 'jwt-admin', user: ADMIN_USER });
});

afterEach(() => {
  session.end();
});

describe('dashboard', () => {
  it('shapes the server figures for the overview page and the sidebar badges', async () => {
    mockBackend({
      'GET /api/admin/dashboard': {
        parents: 4,
        students: 6,
        drivers: 5,
        driversApproved: 3,
        tripsToday: 4,
        tripsInProgress: 1,
        collectedThisMonth: 39600,
        outstanding: '7920.00',
        activeSos: 1,
        pendingVerifications: 2,
        openTickets: 3,
        tripsLast7Days: [{ date: '2026-11-24', completed: 3, total: 4 }],
        attention: [
          { kind: 'SOS', title: 'Emergency alert open', detail: 'Breakdown', link: 'live' },
          { kind: 'INFO', title: 'Something new', link: 'unknown-page' },
        ],
      },
    });

    const dashboard = await DashboardModel.load();

    expect(dashboard.people).toMatchObject({ parents: 4, students: 6, drivers: 5, driversApproved: 3, suspendedDrivers: 0 });
    expect(dashboard.trips).toMatchObject({ today: 4, inProgress: 1, completedToday: 0 });
    expect(dashboard.money).toEqual({ collectedThisMonth: 39600, outstanding: 7920, overdueInvoices: 0 });
    expect(dashboard.badges).toEqual({ activeSos: 1, pendingVerifications: 2, openTickets: 3 });
    expect(dashboard.week).toEqual([{ date: '2026-11-24', completed: 3, total: 4 }]);
    expect(dashboard.attention).toEqual([
      { kind: 'SOS', title: 'Emergency alert open', detail: 'Breakdown', path: '/live' },
      { kind: 'INFO', title: 'Something new', detail: '', path: null },
    ]);
  });

  it('survives an empty answer', () => {
    const dashboard = shapeDashboard(null);
    expect(dashboard.badges).toEqual({ activeSos: 0, pendingVerifications: 0, openTickets: 0 });
    expect(dashboard.week).toEqual([]);
    expect(dashboard.attention).toEqual([]);
  });
});

describe('billing', () => {
  const invoice = {
    id: 1,
    status: 'OVERDUE',
    billingMonth: '2026-10',
    lines: [
      { studentName: 'Sanuli Perera', driverName: 'Ruwan Jayasinghe' },
      { studentName: 'Kavin Perera', driverName: 'Ruwan Jayasinghe' },
    ],
  };

  it('knows which invoices can receive a reminder', () => {
    expect(canRemind(invoice)).toBe(true);
    expect(canRemind({ status: 'UNPAID' })).toBe(true);
    expect(canRemind({ status: 'PAID' })).toBe(false);
    expect(canRemind({ status: 'CANCELLED' })).toBe(false);
  });

  it('names the students of an invoice once each', () => {
    expect(invoiceStudents(invoice)).toBe('Sanuli Perera, Kavin Perera');
    expect(invoiceStudents({})).toBe('');
  });

  it('works out the share collected', () => {
    expect(collectionPercent({ billed: 47520, collected: 39600 })).toBe(83);
    expect(collectionPercent({ billed: 0, collected: 0 })).toBe(0);
    expect(collectionPercent({ billed: 100, collected: 250 })).toBe(100);
    expect(collectionPercent(null)).toBe(0);
  });

  it('checks that a month is written as YYYY-MM', () => {
    expect(isValidMonth('2026-11')).toBe(true);
    expect(isValidMonth('2026-13')).toBe(false);
    expect(isValidMonth('Nov 2026')).toBe(false);
    expect(isValidMonth('')).toBe(false);
  });

  it('searches transactions', () => {
    const payments = [{ parentName: 'Kamal Perera', invoiceNo: 'INV-202611-0001', receiptNo: 'RCP-1' }, { parentName: 'Dilani Fernando', invoiceNo: 'INV-202611-0002' }];
    expect(filterPayments(payments, 'rcp-1')).toEqual([payments[0]]);
    expect(filterPayments(payments, ' ')).toBe(payments);
  });

  it('says how a payment was made: the method and what the parent chose within it', () => {
    expect(paymentMethod({ method: 'CARD', methodDetail: 'Card ending 4242' })).toEqual({ label: 'Card', detail: 'Card ending 4242' });
    expect(paymentMethod({ method: 'ONLINE_BANKING', methodDetail: 'Commercial Bank' })).toEqual({ label: 'Online banking', detail: 'Commercial Bank' });
    expect(paymentMethod({ method: 'MOBILE_WALLET', methodDetail: 'eZ Cash' })).toEqual({ label: 'Mobile wallet', detail: 'eZ Cash' });
    // A payment made before the detail existed, and a method this console does not know yet.
    expect(paymentMethod({ method: 'CARD', methodDetail: null })).toEqual({ label: 'Card', detail: null });
    expect(paymentMethod({ method: 'CARD' })).toEqual({ label: 'Card', detail: null });
    expect(paymentMethod({ method: 'VOUCHER' })).toEqual({ label: 'VOUCHER', detail: null });
    expect(paymentMethod({})).toEqual({ label: null, detail: null });
  });

  it('finds transactions by the way they were paid', () => {
    const payments = [
      { parentName: 'Kamal Perera', invoiceNo: 'INV-202611-0001', method: 'CARD', methodDetail: 'Card ending 4242' },
      { parentName: 'Dilani Fernando', invoiceNo: 'INV-202611-0002', method: 'MOBILE_WALLET', methodDetail: 'eZ Cash' },
      { parentName: 'Nimal Silva', invoiceNo: 'INV-202611-0003', method: 'ONLINE_BANKING', methodDetail: null },
    ];
    expect(filterPayments(payments, '4242')).toEqual([payments[0]]);
    expect(filterPayments(payments, 'ez cash')).toEqual([payments[1]]);
    expect(filterPayments(payments, 'wallet')).toEqual([payments[1]]);
    expect(filterPayments(payments, 'online banking')).toEqual([payments[2]]);
    expect(filterPayments(payments, 'cheque')).toEqual([]);
  });

  it('sends the invoice filters and the month of each action', async () => {
    const backend = mockBackend({
      'GET /api/admin/invoices': [invoice],
      'GET /api/admin/billing/summary': { month: '2026-11', billed: 47520, collected: 39600 },
      'POST /api/admin/invoices/generate': { count: 6 },
      'POST /api/admin/payouts/generate': { count: 3 },
      'POST /api/admin/invoices/remind-overdue': { count: 2 },
      'POST /api/admin/invoices/1/remind': { message: 'Reminder sent' },
      'POST /api/admin/payouts/4/pay': { id: 4, status: 'PAID' },
      'GET /api/admin/payments': [],
      'GET /api/admin/payouts': [],
    });

    await BillingModel.invoices({ status: 'OVERDUE', month: '' });
    await BillingModel.summary('2026-11');
    await expect(BillingModel.generateInvoices('2026-12')).resolves.toEqual({ count: 6 });
    await BillingModel.generatePayouts('2026-11');
    await expect(BillingModel.remindOverdue()).resolves.toEqual({ count: 2 });
    await BillingModel.remind(1);
    await BillingModel.markPayoutPaid(4);
    await BillingModel.payments();
    await BillingModel.payouts();

    expect(backend.calls[0].query).toEqual({ status: 'OVERDUE' });
    expect(backend.calls[1].query).toEqual({ month: '2026-11' });
    expect(backend.calls[2].query).toEqual({ month: '2026-12' });
    expect(backend.calls[2].body).toBeUndefined();
    expect(backend.calls[3].query).toEqual({ month: '2026-11' });
    expect(backend.calls.slice(4).map((call) => `${call.method} ${call.path}`)).toEqual([
      'POST /api/admin/invoices/remind-overdue',
      'POST /api/admin/invoices/1/remind',
      'POST /api/admin/payouts/4/pay',
      'GET /api/admin/payments',
      'GET /api/admin/payouts',
    ]);
  });

  it('passes on the reason a settlement cannot be paid twice', async () => {
    mockBackend({ 'POST /api/admin/payouts/4/pay': () => errorResponse(409, 'This settlement has already been paid.') });
    await expect(BillingModel.markPayoutPaid(4)).rejects.toMatchObject({ kind: 'conflict', message: 'This settlement has already been paid.' });
  });
});

describe('support desk', () => {
  const complaint = { id: 3, kind: 'COMPLAINT', ref: 'C-3', status: 'OPEN', subject: 'Late pickup', submittedByName: 'Kamal Perera' };
  const request = { id: 3, kind: 'SERVICE_REQUEST', ref: 'S-3', status: 'RESOLVED', subject: 'Change of address', submittedByName: 'Dilani Fernando' };

  it('requires a response only when resolving or declining', () => {
    expect(responseRequired('RESOLVED')).toBe(true);
    expect(responseRequired('REJECTED')).toBe(true);
    expect(responseRequired('IN_PROGRESS')).toBe(false);
  });

  it('searches tickets', () => {
    expect(filterTickets([complaint, request], 'address')).toEqual([request]);
    expect(filterTickets([complaint, request], 'c-3')).toEqual([complaint]);
    expect(filterTickets([complaint, request], '')).toHaveLength(2);
  });

  it('addresses a ticket by kind and id, because the two kinds share id numbers', async () => {
    const backend = mockBackend({
      'PUT /api/admin/tickets/COMPLAINT/3': { ...complaint, status: 'IN_PROGRESS' },
      'PUT /api/admin/tickets/SERVICE_REQUEST/3': { ...request, status: 'CLOSED' },
    });

    await SupportModel.updateTicket(complaint, { status: 'IN_PROGRESS', response: '  ' });
    await SupportModel.updateTicket(request, { status: 'CLOSED', response: ' Address updated. ' });

    expect(backend.calls[0].body).toEqual({ status: 'IN_PROGRESS', response: null });
    expect(backend.calls[1].path).toBe('/api/admin/tickets/SERVICE_REQUEST/3');
    expect(backend.calls[1].body).toEqual({ status: 'CLOSED', response: 'Address updated.' });
  });

  it('names a ticket by kind and id, the way the server writes its references', () => {
    expect(ticketRef('COMPLAINT', 12)).toBe('C-12');
    expect(ticketRef('SERVICE_REQUEST', 12)).toBe('S-12');
    expect(kindOfTicketRef('C-12')).toBe('COMPLAINT');
    expect(kindOfTicketRef('S-7')).toBe('SERVICE_REQUEST');
    for (const text of ['R-3', 'C-', 'C-1x', '12', '', null, undefined]) {
      expect(kindOfTicketRef(text)).toBeNull();
    }
  });

  it('finds one ticket by its reference among the tickets of its kind', async () => {
    const backend = mockBackend({
      'GET /api/admin/tickets': ({ query }) => [complaint, request].filter((ticket) => ticket.kind === query.kind),
    });

    await expect(SupportModel.ticket('S-3')).resolves.toEqual(request);
    expect(backend.calls[0].query).toEqual({ kind: 'SERVICE_REQUEST' });
    await expect(SupportModel.ticket('C-3')).resolves.toEqual(complaint);
  });

  it('reports a reference that matches no ticket as not found', async () => {
    const backend = mockBackend({ 'GET /api/admin/tickets': [complaint] });

    await expect(SupportModel.ticket('C-999')).rejects.toMatchObject({ kind: 'notFound', status: 404, message: 'Ticket C-999 could not be found. It may have been removed.' });
    // Text that is not a reference is not even sent.
    await expect(SupportModel.ticket('<b>x</b>')).rejects.toMatchObject({ kind: 'notFound' });
    expect(backend.calls).toHaveLength(1);
  });

  it('passes on the rule that resolving needs a response', async () => {
    mockBackend({ 'PUT /api/admin/tickets/COMPLAINT/3': () => errorResponse(400, 'Write a response so the user knows the outcome.') });
    await expect(SupportModel.updateTicket(complaint, { status: 'RESOLVED', response: '' })).rejects.toMatchObject({
      kind: 'invalid',
      message: 'Write a response so the user knows the outcome.',
    });
  });

  it('filters tickets on the server and averages ratings per driver', async () => {
    const backend = mockBackend({ 'GET /api/admin/tickets': [complaint], 'GET /api/admin/ratings': [] });
    await SupportModel.tickets({ status: 'OPEN', kind: '' });
    await SupportModel.ratings();
    expect(backend.calls[0].query).toEqual({ status: 'OPEN' });

    const ratings = [
      { driverId: 1, driverName: 'Ruwan Jayasinghe', stars: 5 },
      { driverId: 1, driverName: 'Ruwan Jayasinghe', stars: 4 },
      { driverId: 2, driverName: 'Sunil Bandara', stars: 5 },
    ];
    expect(ratingsByDriver(ratings)).toEqual([
      { driverId: 2, driverName: 'Sunil Bandara', count: 1, total: 5, average: 5 },
      { driverId: 1, driverName: 'Ruwan Jayasinghe', count: 2, total: 9, average: 4.5 },
    ]);
  });
});

describe('reports', () => {
  it('defaults to the last 30 days in Colombo', () => {
    expect(defaultReportRange(new Date('2026-11-25T08:00:00Z'))).toEqual({ from: '2026-10-27', to: '2026-11-25' });
  });

  it('checks the date range', () => {
    expect(reportRangeProblem('', '2026-11-25')).toMatch(/both/);
    expect(reportRangeProblem('2026-11-26', '2026-11-25')).toMatch(/on or before/);
    expect(reportRangeProblem('2025-01-01', '2026-11-25')).toMatch(/one year/);
    expect(reportRangeProblem('2026-10-27', '2026-11-25')).toBeNull();
  });

  it('asks for a preview of one type and range', async () => {
    const backend = mockBackend({ 'GET /api/admin/reports/TRIPS': { type: 'TRIPS', columns: ['Date'], rows: [['2026-11-24']] } });
    const report = await ReportModel.preview({ type: 'TRIPS', from: '2026-11-01', to: '2026-11-25' });
    expect(report.rows).toEqual([['2026-11-24']]);
    expect(backend.calls[0].query).toEqual({ from: '2026-11-01', to: '2026-11-25' });
  });

  it('downloads the CSV with the token in the header and keeps the server file name', async () => {
    const backend = mockBackend({
      'GET /api/admin/reports/TRIPS/export': () =>
        new Response('Date\n2026-11-24\n', { status: 200, headers: { 'Content-Type': 'text/csv', 'Content-Disposition': 'attachment; filename="trips-report.csv"' } }),
    });

    const file = await ReportModel.exportCsv({ type: 'TRIPS', from: '2026-11-01', to: '2026-11-25' });

    expect(file.fileName).toBe('trips-report.csv');
    expect(await file.blob.text()).toBe('Date\n2026-11-24\n');
    expect(backend.calls[0].headers.Authorization).toBe('Bearer jwt-admin');
  });

  it('names the file itself when the server sends no name', async () => {
    mockBackend({ 'GET /api/admin/reports/DRIVERS/export': () => new Response('x', { status: 200, headers: { 'Content-Type': 'text/csv' } }) });
    const file = await ReportModel.exportCsv({ type: 'DRIVERS', from: '2026-11-01', to: '2026-11-25' });
    expect(file.fileName).toBe('novasys-drivers-2026-11-01-to-2026-11-25.csv');
  });
});

describe('notifications', () => {
  it('counts the people each audience reaches: active accounts only', () => {
    const parents = [{ status: 'ACTIVE' }, { status: 'ACTIVE' }, { status: 'DISABLED' }];
    const drivers = [{ accountStatus: 'ACTIVE' }, { accountStatus: 'DISABLED' }];
    expect(audienceSizes(parents, drivers)).toEqual({ ALL: 3, PARENTS: 2, DRIVERS: 1 });
  });

  it('checks a broadcast before it is sent', () => {
    expect(validateBroadcast({ audience: 'ALL', title: 'Holiday', message: 'No service on Friday.' })).toEqual({});
    expect(validateBroadcast({ audience: 'ADMINS', title: ' ', message: '' })).toEqual({
      audience: 'Choose who receives this',
      title: 'Enter a title',
      message: 'Enter a message',
    });
    expect(validateBroadcast({ audience: 'ALL', title: 'x'.repeat(151), message: 'y'.repeat(1001) })).toEqual({
      title: 'The title can be at most 150 characters',
      message: 'The message can be at most 1000 characters',
    });
  });

  it('sends a trimmed broadcast and returns the number of recipients', async () => {
    const backend = mockBackend({ 'POST /api/admin/notifications/broadcast': { count: 7 } });
    await expect(NotificationModel.broadcast({ audience: 'PARENTS', title: ' Holiday ', message: ' No service on Friday. ' })).resolves.toEqual({ count: 7 });
    expect(backend.calls[0].body).toEqual({ audience: 'PARENTS', title: 'Holiday', message: 'No service on Friday.' });
  });

  it('adds a live notification once, newest first, and counts unread ones', () => {
    const existing = [{ id: 1, read: true }, { id: 2, read: false }];
    const added = addNotification(existing, { id: 3, read: false });
    expect(added.map((item) => item.id)).toEqual([3, 1, 2]);
    expect(addNotification(added, { id: 3, read: false })).toBe(added);
    expect(addNotification(existing, null)).toBe(existing);
    expect(unreadCountOf(added)).toBe(2);
  });

  it('reads the unread count and marks notifications read', async () => {
    const backend = mockBackend({
      'GET /api/notifications': [],
      'GET /api/notifications/unread-count': { count: 4 },
      'PUT /api/notifications/8/read': { id: 8, read: true },
      'PUT /api/notifications/read-all': { count: 4 },
    });
    await NotificationModel.list();
    await expect(NotificationModel.unreadCount()).resolves.toBe(4);
    await NotificationModel.markRead(8);
    await NotificationModel.markAllRead();
    expect(backend.calls.map((call) => `${call.method} ${call.path}`)).toEqual([
      'GET /api/notifications',
      'GET /api/notifications/unread-count',
      'PUT /api/notifications/8/read',
      'PUT /api/notifications/read-all',
    ]);
  });
});

describe('activity log and settings', () => {
  const entries = [
    { id: 3, actorName: 'Nadeesha Admin', action: 'BROADCAST_NOTIFICATION', details: 'Sent "Holiday" to 7 parents' },
    { id: 2, actorName: 'Nadeesha Admin', action: 'APPROVE_DRIVER', entityType: 'Driver', details: 'Approved Sunil Bandara' },
    { id: 1, actorName: 'Ruwan Jayasinghe', action: 'START_TRIP', details: null },
  ];

  it('lists the actions for the filter and searches the log', () => {
    expect(actionsOf(entries)).toEqual(['APPROVE_DRIVER', 'BROADCAST_NOTIFICATION', 'START_TRIP']);
    expect(filterActivity(entries, { action: 'START_TRIP' })).toEqual([entries[2]]);
    expect(filterActivity(entries, { search: 'approve driver' })).toEqual([entries[1]]);
    expect(filterActivity(entries, { search: 'sunil' })).toEqual([entries[1]]);
    expect(filterActivity(entries)).toHaveLength(3);
  });

  it('finds earlier broadcasts in the log', () => {
    expect(recentBroadcasts(entries)).toEqual([entries[0]]);
  });

  it('loads the log', async () => {
    mockBackend({ 'GET /api/admin/activity': entries });
    await expect(ActivityModel.list()).resolves.toHaveLength(3);
  });

  it('fills in defaults for settings the server does not send', async () => {
    expect(shapeSettings(null)).toMatchObject({ timezone: 'Asia/Colombo', staleLocationSeconds: 60, commissionRate: 0.05 });
    mockBackend({ 'GET /api/settings': { staleLocationSeconds: 90, commissionRate: 0.08 } });
    await expect(SettingsModel.get()).resolves.toMatchObject({ staleLocationSeconds: 90, commissionRate: 0.08 });
  });

  it('reads the average speed and whether the server has road directions', () => {
    expect(shapeSettings({ averageSpeedKmh: 25, roadDirections: true })).toMatchObject({ averageSpeedKmh: 25, roadDirections: true });
    expect(shapeSettings({ averageSpeedKmh: '30', roadDirections: false })).toMatchObject({ averageSpeedKmh: 30, roadDirections: false });
    // An older server says nothing: no speed to quote, and road directions are assumed.
    expect(shapeSettings({})).toMatchObject({ averageSpeedKmh: null, roadDirections: true });
    expect(shapeSettings({ averageSpeedKmh: 0 }).averageSpeedKmh).toBeNull();
    expect(MINUTES_PER_STOP).toBe(2);
  });
});
