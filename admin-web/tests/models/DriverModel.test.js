import { afterEach, beforeEach, describe, expect, it } from 'vitest';

import { session } from '../../src/core/session.js';
import {
  DriverModel,
  canOperate,
  describeDriver,
  documentProgress,
  documentSummary,
  filterDrivers,
  freeSeatsForPlan,
  seatUsage,
  toVehicleRequest,
} from '../../src/models/DriverModel.js';
import { ADMIN_USER, errorResponse, mockBackend } from '../helpers.js';

const ruwan = {
  id: 1,
  fullName: 'Ruwan Jayasinghe',
  phone: '0771000001',
  email: 'ruwan@novasys.lk',
  accountStatus: 'ACTIVE',
  verificationStatus: 'APPROVED',
  suspended: false,
  standby: false,
  morningSeatsUsed: 3,
  afternoonSeatsUsed: 5,
  vehicle: { registrationNo: 'WP NB-4521', model: 'Toyota HiAce', capacity: 12, status: 'ACTIVE' },
};
const sunil = { ...ruwan, id: 2, fullName: 'Sunil Bandara', verificationStatus: 'UNDER_REVIEW', vehicle: { registrationNo: 'WP CAB-1188', capacity: 8, status: 'ACTIVE' } };
const nimal = { ...ruwan, id: 3, fullName: 'Nimal Silva', suspended: true, standby: true, vehicle: null };

beforeEach(() => {
  session.start({ token: 'jwt-admin', user: ADMIN_USER });
});

afterEach(() => {
  session.end();
});

describe('driver rules', () => {
  it('works out the seats used and free on each trip', () => {
    expect(seatUsage(ruwan)).toEqual({ capacity: 12, morningUsed: 3, afternoonUsed: 5, morningFree: 9, afternoonFree: 7 });
    expect(seatUsage(nimal)).toMatchObject({ capacity: 0, morningFree: 0, afternoonFree: 0 });
    expect(describeDriver(ruwan).seats.morningFree).toBe(9);
  });

  it('needs a free seat on both trips for the BOTH plan', () => {
    expect(freeSeatsForPlan(ruwan, 'MORNING')).toBe(9);
    expect(freeSeatsForPlan(ruwan, 'AFTERNOON')).toBe(7);
    expect(freeSeatsForPlan(ruwan, 'BOTH')).toBe(7);
  });

  it('lets only approved, active, unsuspended drivers with an active vehicle operate', () => {
    expect(canOperate(ruwan)).toBe(true);
    expect(canOperate(sunil)).toBe(false);
    expect(canOperate(nimal)).toBe(false);
    expect(canOperate({ ...ruwan, accountStatus: 'DISABLED' })).toBe(false);
    expect(canOperate({ ...ruwan, vehicle: { ...ruwan.vehicle, status: 'MAINTENANCE' } })).toBe(false);
  });

  it('filters by text and by state', () => {
    const drivers = [ruwan, sunil, nimal];
    expect(filterDrivers(drivers, { search: 'nb-4521' })).toEqual([ruwan]);
    expect(filterDrivers(drivers, { search: '  SUNIL ' })).toEqual([sunil]);
    expect(filterDrivers(drivers, { state: 'UNDER_REVIEW' })).toEqual([sunil]);
    expect(filterDrivers(drivers, { state: 'SUSPENDED' })).toEqual([nimal]);
    expect(filterDrivers(drivers, { state: 'STANDBY' })).toEqual([nimal]);
    expect(filterDrivers(drivers)).toHaveLength(3);
  });

  it('summarises a document set', () => {
    const slots = [
      { type: 'LICENCE', label: 'Driving licence', required: true, document: { id: 1, status: 'APPROVED' } },
      { type: 'INSURANCE', label: 'Insurance', required: true, document: { id: 2, status: 'REJECTED' } },
      { type: 'NIC', label: 'National identity card', required: true, document: { id: 3, status: 'PENDING' } },
      { type: 'POLICE', label: 'Police clearance', required: true, document: null },
    ];
    expect(documentProgress(slots)).toEqual({ total: 4, uploaded: 3, approved: 1, rejected: 1, missingRequired: ['Police clearance'] });
    expect(documentSummary(slots)).toBe('1 of 4 documents approved, 1 rejected, 1 awaiting review. Not uploaded yet: Police clearance.');
    expect(documentSummary([])).toBe('No documents are required.');
  });

  it('converts the vehicle form into the request the server expects', () => {
    expect(toVehicleRequest({ registrationNo: ' WP NB-4521 ', model: '', modelYear: '2019', capacity: '12', airConditioned: true, femaleAttendant: false, status: 'MAINTENANCE' })).toEqual({
      registrationNo: 'WP NB-4521',
      model: null,
      modelYear: 2019,
      capacity: 12,
      airConditioned: true,
      femaleAttendant: false,
      status: 'MAINTENANCE',
    });
    expect(toVehicleRequest({ registrationNo: 'X', capacity: '4' })).toMatchObject({ modelYear: null, status: 'ACTIVE' });
  });
});

describe('DriverModel requests', () => {
  it('lists drivers, optionally by verification status', async () => {
    const backend = mockBackend({ 'GET /api/admin/drivers': [ruwan] });

    await expect(DriverModel.list('UNDER_REVIEW')).resolves.toEqual([ruwan]);
    await DriverModel.list();

    expect(backend.calls[0].query).toEqual({ status: 'UNDER_REVIEW' });
    expect(backend.calls[0].headers.Authorization).toBe('Bearer jwt-admin');
    expect(backend.calls[1].url).toBe('http://localhost:8085/api/admin/drivers');
  });

  it('approves a driver with an empty POST', async () => {
    const backend = mockBackend({ 'POST /api/admin/drivers/2/approve': { ...sunil, verificationStatus: 'APPROVED' } });

    const driver = await DriverModel.approve(2);

    expect(driver.verificationStatus).toBe('APPROVED');
    expect(backend.calls[0].body).toBeUndefined();
  });

  it('passes on the reason when the server refuses an approval', async () => {
    mockBackend({ 'POST /api/admin/drivers/2/approve': () => errorResponse(409, 'All required documents must be approved first.') });
    await expect(DriverModel.approve(2)).rejects.toMatchObject({ kind: 'conflict', message: 'All required documents must be approved first.' });
  });

  it('sends trimmed reasons for reject and suspend', async () => {
    const backend = mockBackend({ 'POST /api/admin/drivers/2/reject': sunil, 'POST /api/admin/drivers/1/suspend': ruwan });

    await DriverModel.reject(2, '  Licence expired ');
    await DriverModel.suspend(1, ' Repeated lateness ');

    expect(backend.calls[0].body).toEqual({ reason: 'Licence expired' });
    expect(backend.calls[1].body).toEqual({ reason: 'Repeated lateness' });
  });

  it('sets standby through the query string', async () => {
    const backend = mockBackend({ 'PUT /api/admin/drivers/3/standby': nimal });
    await DriverModel.setStandby(3, false);
    expect(backend.calls[0].query).toEqual({ value: 'false' });
    expect(backend.calls[0].body).toBeUndefined();
  });

  it('reviews one document with a status and an optional note', async () => {
    const backend = mockBackend({ 'PUT /api/admin/drivers/2/documents/9': [] });

    await DriverModel.reviewDocument(2, 9, { status: 'REJECTED', note: ' Photo is blurred ' });
    await DriverModel.reviewDocument(2, 9, { status: 'APPROVED', note: '   ' });

    expect(backend.calls[0].body).toEqual({ status: 'REJECTED', note: 'Photo is blurred' });
    expect(backend.calls[1].body).toEqual({ status: 'APPROVED', note: null });
  });

  it('downloads a document as a blob, sending the token in the header', async () => {
    const backend = mockBackend({
      'GET /api/admin/drivers/2/documents/9/file': () =>
        new Response('%PDF-1.7', { status: 200, headers: { 'Content-Type': 'application/pdf', 'Content-Disposition': 'inline; filename="licence.pdf"' } }),
    });

    const file = await DriverModel.documentFile(2, 9);

    expect(file.contentType).toBe('application/pdf');
    expect(file.fileName).toBe('licence.pdf');
    expect(await file.blob.text()).toBe('%PDF-1.7');
    expect(backend.calls[0].headers.Authorization).toBe('Bearer jwt-admin');
    expect(backend.calls[0].url).not.toContain('jwt-admin');
  });
});
