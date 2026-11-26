import { afterEach, beforeEach, describe, expect, it } from 'vitest';

import { session } from '../../src/core/session.js';
import { AssignmentModel, describeAssignment, filterAssignments, filterAudits, reassignmentCandidates } from '../../src/models/AssignmentModel.js';
import { ParentModel, filterParents } from '../../src/models/ParentModel.js';
import { StudentModel, describeStudent, filterStudents, hasHealthNotes, schoolsOf } from '../../src/models/StudentModel.js';
import { ADMIN_USER, errorResponse, mockBackend } from '../helpers.js';

const royal = { id: 1, name: 'Royal College' };
const visakha = { id: 2, name: 'Visakha Vidyalaya' };

const sanuli = {
  id: 10,
  fullName: 'Sanuli Perera',
  grade: 'Grade 4',
  school: visakha,
  parentName: 'Kamal Perera',
  parentPhone: '0712000001',
  allergies: 'Peanuts',
  assignment: { id: 100, driverId: 1, driverName: 'Ruwan Jayasinghe', vehicleRegistrationNo: 'WP NB-4521', plan: 'MORNING' },
};
// The server leaves empty fields out: a student without a driver has no "assignment" field at all.
const kavin = { id: 11, fullName: 'Kavin Perera', grade: 'Grade 7', school: royal, parentName: 'Kamal Perera', parentPhone: '0712000001', allergies: ' ', medicalNotes: '' };

function driver(id, fullName, overrides = {}) {
  return {
    id,
    fullName,
    accountStatus: 'ACTIVE',
    verificationStatus: 'APPROVED',
    suspended: false,
    standby: false,
    morningSeatsUsed: 0,
    afternoonSeatsUsed: 0,
    vehicle: { registrationNo: `WP-${id}`, capacity: 10, status: 'ACTIVE' },
    ...overrides,
  };
}

beforeEach(() => {
  session.start({ token: 'jwt-admin', user: ADMIN_USER });
});

afterEach(() => {
  session.end();
});

describe('students', () => {
  it('lists the schools of the students once each, by name', () => {
    expect(schoolsOf([sanuli, kavin, { ...kavin, id: 12 }, { id: 13, school: null }])).toEqual([royal, visakha]);
  });

  it('filters by text, school and assignment', () => {
    const students = [sanuli, kavin];
    expect(filterStudents(students, { search: 'nb-4521' })).toEqual([sanuli]);
    expect(filterStudents(students, { search: 'kamal' })).toHaveLength(2);
    expect(filterStudents(students, { schoolId: '1' })).toEqual([kavin]);
    expect(filterStudents(students, { assignment: 'ASSIGNED' })).toEqual([sanuli]);
    expect(filterStudents(students, { assignment: 'UNASSIGNED' })).toEqual([kavin]);
  });

  it('flags health notes and names the plan', () => {
    expect(hasHealthNotes(sanuli)).toBe(true);
    expect(hasHealthNotes(kavin)).toBe(false);
    expect(describeStudent(sanuli)).toMatchObject({ hasHealthNotes: true, planLabel: 'Morning only' });
    expect(describeStudent(kavin).planLabel).toBeNull();
  });

  it('loads the list and one student', async () => {
    const backend = mockBackend({ 'GET /api/admin/students': [sanuli, kavin], 'GET /api/admin/students/10': sanuli });
    await expect(StudentModel.list()).resolves.toHaveLength(2);
    await expect(StudentModel.get(10)).resolves.toEqual(sanuli);
    expect(backend.calls.map((call) => call.path)).toEqual(['/api/admin/students', '/api/admin/students/10']);
  });
});

describe('reassignment', () => {
  it('offers only drivers who may operate, never the current one, most free seats first', () => {
    const drivers = [
      driver(1, 'Ruwan Jayasinghe'),
      driver(2, 'Sunil Bandara', { morningSeatsUsed: 9 }),
      driver(3, 'Nimal Silva', { suspended: true }),
      driver(4, 'Chamara Dias', { verificationStatus: 'UNDER_REVIEW' }),
      driver(5, 'Asanka Fernando', { standby: true, morningSeatsUsed: 2 }),
      driver(6, 'Bandula Herath', { morningSeatsUsed: 2 }),
    ];

    expect(reassignmentCandidates(drivers, sanuli)).toEqual([
      { id: 5, fullName: 'Asanka Fernando', vehicle: 'WP-5', freeSeats: 8, standby: true },
      { id: 6, fullName: 'Bandula Herath', vehicle: 'WP-6', freeSeats: 8, standby: false },
      { id: 2, fullName: 'Sunil Bandara', vehicle: 'WP-2', freeSeats: 1, standby: false },
    ]);
  });

  it('counts seats for both trips when the student has no plan yet', () => {
    const drivers = [driver(2, 'Sunil Bandara', { morningSeatsUsed: 9, afternoonSeatsUsed: 4 })];
    expect(reassignmentCandidates(drivers, kavin)[0].freeSeats).toBe(1);
  });

  it('sends ids as numbers and the trimmed reason', async () => {
    const backend = mockBackend({ 'POST /api/admin/assignments/reassign': { id: 101, studentId: 10, driverId: 2 } });

    await AssignmentModel.reassign({ studentId: '10', newDriverId: '2', reason: '  Vehicle breakdown ' });

    expect(backend.calls[0].body).toEqual({ studentId: 10, newDriverId: 2, reason: 'Vehicle breakdown' });
  });

  it('passes on the server message when the new driver has no free seat', async () => {
    mockBackend({ 'POST /api/admin/assignments/reassign': () => errorResponse(409, 'The vehicle has no free seat on the morning trip.') });
    await expect(AssignmentModel.reassign({ studentId: 10, newDriverId: 2, reason: 'x' })).rejects.toMatchObject({
      kind: 'conflict',
      message: 'The vehicle has no free seat on the morning trip.',
    });
  });

  it('ends an assignment with a reason', async () => {
    const backend = mockBackend({ 'POST /api/admin/assignments/100/end': { id: 100, status: 'ENDED' } });
    await AssignmentModel.end(100, ' Family moved ');
    expect(backend.calls[0].body).toEqual({ reason: 'Family moved' });
  });

  it('shows field errors of a refused request', async () => {
    mockBackend({ 'POST /api/admin/assignments/100/end': () => errorResponse(400, 'Validation failed', { reason: 'must not be blank' }) });
    await expect(AssignmentModel.end(100, '')).rejects.toMatchObject({ kind: 'invalid', fieldErrors: { reason: 'must not be blank' } });
  });

  it('lists assignments by status and the audit trail', async () => {
    const backend = mockBackend({ 'GET /api/admin/assignments': [], 'GET /api/admin/assignments/audits': [] });
    await AssignmentModel.list('ACTIVE');
    await AssignmentModel.audits();
    expect(backend.calls[0].query).toEqual({ status: 'ACTIVE' });
    expect(backend.calls[1].path).toBe('/api/admin/assignments/audits');
  });

  it('describes and searches assignments and audits', () => {
    const assignment = { id: 100, plan: 'BOTH', studentName: 'Sanuli Perera', driverName: 'Ruwan Jayasinghe', vehicleRegistrationNo: 'WP NB-4521' };
    expect(describeAssignment(assignment).planLabel).toBe('Both trips');
    expect(filterAssignments([assignment], 'ruwan')).toEqual([assignment]);
    expect(filterAssignments([assignment], 'nobody')).toEqual([]);
    const audit = { studentName: 'Sanuli Perera', fromDriverName: 'Ruwan Jayasinghe', toDriverName: 'Sunil Bandara', reason: 'Vehicle breakdown' };
    expect(filterAudits([audit], 'breakdown')).toEqual([audit]);
    expect(filterAudits([audit], '')).toEqual([audit]);
  });
});

describe('parents', () => {
  const kamal = { id: 5, fullName: 'Kamal Perera', phone: '0712000001', email: 'kamal@example.lk', status: 'ACTIVE' };
  const dilani = { id: 6, fullName: 'Dilani Fernando', phone: '0712000002', email: 'dilani@example.lk', status: 'DISABLED' };

  it('filters by text and status', () => {
    expect(filterParents([kamal, dilani], { search: 'dilani@' })).toEqual([dilani]);
    expect(filterParents([kamal, dilani], { status: 'ACTIVE' })).toEqual([kamal]);
  });

  it('disables and enables an account', async () => {
    const backend = mockBackend({ 'PUT /api/admin/parents/5/status': { ...kamal, status: 'DISABLED' } });
    const updated = await ParentModel.setStatus(5, 'DISABLED');
    expect(updated.status).toBe('DISABLED');
    expect(backend.calls[0].body).toEqual({ status: 'DISABLED' });
  });

  it('loads a parent with children and invoices', async () => {
    mockBackend({ 'GET /api/admin/parents/5': { parent: kamal, students: [sanuli], invoices: [] } });
    await expect(ParentModel.get(5)).resolves.toMatchObject({ parent: kamal, students: [sanuli] });
  });
});
