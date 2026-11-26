// The request the README walks through: an administrator approves a driver.
// View (button) -> Controller (approveDriver) -> Model (DriverModel.approve) -> HTTP -> back to the view.

import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { VerificationController } from '../../src/controllers/VerificationController.js';
import { session } from '../../src/core/session.js';
import { createToaster } from '../../src/views/components/toast.js';
import { ADMIN_USER, buttonByText, errorResponse, flush, mockBackend, submit, topDialog, type } from '../helpers.js';

const ATTACK = '<img src=x onerror="alert(1)">';

const sunil = {
  id: 2,
  fullName: 'Sunil Bandara',
  phone: '0771000002',
  email: 'sunil@novasys.lk',
  createdAt: '2026-11-20T04:00:00Z',
  accountStatus: 'ACTIVE',
  verificationStatus: 'UNDER_REVIEW',
  suspended: false,
  licenseNo: 'B1234567',
  nicNo: '881234567V',
  homeAddress: ATTACK,
  vehicle: { registrationNo: 'WP CAB-1188', model: 'Nissan Caravan', capacity: 10, status: 'ACTIVE' },
};

const licence = { id: 9, type: 'DRIVING_LICENSE', fileName: 'licence.png', contentType: 'image/png', sizeBytes: 20480, status: 'PENDING', uploadedAt: '2026-11-21T04:00:00Z', reviewNote: null };

function detailOf(driver, documentStatus = 'PENDING') {
  return {
    driver,
    documents: [
      { type: 'DRIVING_LICENSE', label: 'Driving licence', required: true, document: { ...licence, status: documentStatus } },
      { type: 'INSURANCE', label: 'Insurance certificate', required: true, document: null },
    ],
    assignments: [],
    reviews: [],
  };
}

describe('VerificationController', () => {
  let outlet;
  let toast;
  let controller;
  let refreshBadges;
  let router;

  function start(params = { id: '2' }) {
    controller = new VerificationController({ router, outlet, toast, realtime: {}, params, query: {}, refreshBadges });
    controller.start();
    return controller;
  }

  beforeEach(() => {
    session.start({ token: 'jwt-admin', user: ADMIN_USER });
    outlet = document.createElement('div');
    outlet.id = 'app';
    document.body.appendChild(outlet);
    toast = createToaster();
    document.body.appendChild(toast.el);
    refreshBadges = vi.fn();
    router = { navigate: vi.fn() };
  });

  afterEach(() => {
    controller?.dispose();
    session.end();
  });

  it('loads the queue of drivers under review and the documents of the driver in the address', async () => {
    const backend = mockBackend({ 'GET /api/admin/drivers': [sunil], 'GET /api/admin/drivers/2': detailOf(sunil) });
    start();
    expect(outlet.querySelectorAll('[aria-busy="true"]')).toHaveLength(2);
    await flush();

    expect(backend.calls[0].query).toEqual({ status: 'UNDER_REVIEW' });
    const queueLink = outlet.querySelector('.queue__item');
    expect(queueLink.getAttribute('href')).toBe('#/verification/2');
    expect(queueLink.getAttribute('aria-current')).toBe('true');
    expect(outlet.textContent).toContain('0 of 2 documents approved, 1 awaiting review. Not uploaded yet: Insurance certificate.');
    expect(outlet.textContent).toContain('The driver has not uploaded this document.');
  });

  it('renders text typed by a driver as text, never as markup', async () => {
    mockBackend({ 'GET /api/admin/drivers': [{ ...sunil, fullName: ATTACK }], 'GET /api/admin/drivers/2': detailOf({ ...sunil, fullName: ATTACK }) });
    start();
    await flush();

    expect(outlet.querySelector('img')).toBeNull();
    expect(outlet.textContent).toContain(ATTACK);
  });

  it('approves a driver: confirmation, request, toast, refreshed queue and badge', async () => {
    let approved = false;
    const backend = mockBackend({
      'GET /api/admin/drivers': () => (approved ? [] : [sunil]),
      'GET /api/admin/drivers/2': () => detailOf(approved ? { ...sunil, verificationStatus: 'APPROVED' } : sunil, approved ? 'APPROVED' : 'PENDING'),
      'POST /api/admin/drivers/2/approve': () => {
        approved = true;
        return { ...sunil, verificationStatus: 'APPROVED' };
      },
    });
    start();
    await flush();

    // 1. View: the button calls the controller through the onApproveDriver event.
    buttonByText(outlet, 'Approve driver').click();
    const dialog = topDialog();
    expect(dialog.textContent).toContain('Approve Sunil Bandara?');
    expect(dialog.textContent).toContain('0 of 2 documents approved');
    expect(backend.calls.some((call) => call.method === 'POST')).toBe(false);

    // 2. Controller -> Model -> HTTP: only after the administrator confirms.
    submit(dialog.querySelector('form'));
    expect(buttonByText(dialog, 'Approve driver').disabled).toBe(true);
    await flush();

    const post = backend.calls.find((call) => call.method === 'POST');
    expect(post.path).toBe('/api/admin/drivers/2/approve');
    expect(post.headers.Authorization).toBe('Bearer jwt-admin');

    // 3. Back in the view: dialog closed, success announced, data reloaded, sidebar badge refreshed.
    expect(topDialog()).toBeUndefined();
    expect(toast.el.querySelector('[role="status"]').textContent).toContain('Sunil Bandara is approved.');
    expect(refreshBadges).toHaveBeenCalledTimes(1);
    expect(outlet.textContent).toContain('No drivers are waiting for review');
    expect(buttonByText(outlet, 'Approve driver')).toBeUndefined();
    expect(outlet.textContent).toContain('To stop this driver from working, suspend them on the Drivers page.');
  });

  it('keeps the dialog open with the server message when the approval is refused', async () => {
    mockBackend({
      'GET /api/admin/drivers': [sunil],
      'GET /api/admin/drivers/2': detailOf(sunil),
      'POST /api/admin/drivers/2/approve': () => errorResponse(409, 'Upload the missing documents first: Insurance certificate.'),
    });
    start();
    await flush();

    buttonByText(outlet, 'Approve driver').click();
    submit(topDialog().querySelector('form'));
    await flush();

    const dialog = topDialog();
    expect(dialog.querySelector('[role="alert"]').textContent).toBe('Upload the missing documents first: Insurance certificate.');
    expect(buttonByText(dialog, 'Approve driver').disabled).toBe(false);
    expect(toast.el.textContent).toBe('');
  });

  it('requires a reason before rejecting a driver', async () => {
    const backend = mockBackend({
      'GET /api/admin/drivers': [sunil],
      'GET /api/admin/drivers/2': detailOf(sunil),
      'POST /api/admin/drivers/2/reject': { ...sunil, verificationStatus: 'REJECTED' },
    });
    start();
    await flush();

    buttonByText(outlet, 'Reject driver').click();
    const dialog = topDialog();
    submit(dialog.querySelector('form'));
    expect(dialog.textContent).toContain('Enter a reason');
    expect(backend.calls.some((call) => call.method === 'POST')).toBe(false);

    type(dialog.querySelector('textarea'), '  The licence has expired. ');
    submit(dialog.querySelector('form'));
    await flush();

    expect(backend.calls.find((call) => call.method === 'POST').body).toEqual({ reason: 'The licence has expired.' });
    expect(toast.el.textContent).toContain('Sunil Bandara is rejected and has been sent the reason.');
  });

  it('rejects one document with a required note', async () => {
    const backend = mockBackend({
      'GET /api/admin/drivers': [sunil],
      'GET /api/admin/drivers/2': detailOf(sunil),
      'PUT /api/admin/drivers/2/documents/9': [],
    });
    start();
    await flush();

    buttonByText(outlet, 'Reject Driving licence').click();
    const dialog = topDialog();
    submit(dialog.querySelector('form'));
    expect(dialog.textContent).toContain('Say why the document is rejected so the driver can fix it');

    type(dialog.querySelector('textarea'), 'The photo is blurred.');
    submit(dialog.querySelector('form'));
    await flush();

    expect(backend.calls.find((call) => call.method === 'PUT').body).toEqual({ status: 'REJECTED', note: 'The photo is blurred.' });
    expect(toast.el.textContent).toContain('Driving licence rejected.');
  });

  it('shows a document from a temporary object URL and releases it when the viewer closes', async () => {
    const backend = mockBackend({
      'GET /api/admin/drivers': [sunil],
      'GET /api/admin/drivers/2': detailOf(sunil),
      'GET /api/admin/drivers/2/documents/9/file': () => new Response('PNG-BYTES', { status: 200, headers: { 'Content-Type': 'image/png' } }),
    });
    start();
    await flush();

    buttonByText(outlet, 'View Driving licence').click();
    await flush();

    const fileRequest = backend.calls.at(-1);
    expect(fileRequest.headers.Authorization).toBe('Bearer jwt-admin');
    expect(fileRequest.url).not.toContain('jwt-admin');
    const image = topDialog().querySelector('img');
    expect(image.getAttribute('src')).toMatch(/^blob:/);
    expect(image.getAttribute('alt')).toContain('licence.png');
    expect(URL.revokeObjectURL).not.toHaveBeenCalled();

    buttonByText(topDialog(), 'Close').click();
    expect(URL.revokeObjectURL).toHaveBeenCalledWith(image.getAttribute('src'));
  });

  it('never renders a file that claims to be a web page', async () => {
    mockBackend({
      'GET /api/admin/drivers': [sunil],
      'GET /api/admin/drivers/2': detailOf(sunil),
      'GET /api/admin/drivers/2/documents/9/file': () => new Response('<script>alert(1)</script>', { status: 200, headers: { 'Content-Type': 'text/html' } }),
    });
    start();
    await flush();

    buttonByText(outlet, 'View Driving licence').click();
    await flush();

    const dialog = topDialog();
    expect(dialog.querySelector('iframe, img, script')).toBeNull();
    expect(dialog.textContent).toContain('This file type cannot be shown here');
    expect(buttonByText(dialog, 'Download').hidden).toBe(false);
  });

  it('shows an error state with Retry when the queue cannot be loaded', async () => {
    let fail = true;
    mockBackend({
      'GET /api/admin/drivers': () => (fail ? errorResponse(500, 'Database is restarting') : [sunil]),
    });
    start({});
    await flush();

    expect(outlet.textContent).toContain('Database is restarting');
    expect(outlet.textContent).toContain('Select a driver');

    fail = false;
    buttonByText(outlet, 'Retry').click();
    await flush();
    expect(outlet.querySelector('.queue__item').textContent).toContain('Sunil Bandara');
  });

  it('follows the address to another driver without being rebuilt', async () => {
    const backend = mockBackend({ 'GET /api/admin/drivers': [sunil], 'GET /api/admin/drivers/2': detailOf(sunil) });
    start({});
    await flush();
    expect(outlet.querySelector('.queue__item').hasAttribute('aria-current')).toBe(false);

    controller.onRouteChange({ params: { id: '2' } });
    await flush();

    expect(backend.calls.map((call) => call.path)).toEqual(['/api/admin/drivers', '/api/admin/drivers/2']);
    expect(outlet.querySelector('.queue__item').getAttribute('aria-current')).toBe('true');
    expect(buttonByText(outlet, 'Approve driver')).toBeDefined();
  });
});
