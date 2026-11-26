// Permanent assignments (which student rides with which driver) and their audit trail.

import { apiPath, http } from '../core/http.js';
import { canOperate, freeSeatsForPlan } from './DriverModel.js';

export const PLAN_LABELS = {
  BOTH: 'Both trips',
  MORNING: 'Morning only',
  AFTERNOON: 'Afternoon only',
};

/**
 * Drivers a student could be moved to, for the reassign dialog.
 * Only drivers who may operate are listed; the student's current driver is left out.
 * A new assignment keeps the student's plan, or BOTH when the student has none (server rule).
 */
export function reassignmentCandidates(drivers, student) {
  const plan = student.assignment?.plan ?? 'BOTH';
  const currentDriverId = student.assignment?.driverId ?? null;
  return drivers
    .filter((driver) => canOperate(driver) && driver.id !== currentDriverId)
    .map((driver) => ({
      id: driver.id,
      fullName: driver.fullName,
      vehicle: driver.vehicle?.registrationNo ?? '',
      freeSeats: freeSeatsForPlan(driver, plan),
      standby: Boolean(driver.standby),
    }))
    .sort((a, b) => b.freeSeats - a.freeSeats || a.fullName.localeCompare(b.fullName));
}

/** Adds `planLabel` ("Both trips") to an assignment for the views. */
export function describeAssignment(assignment) {
  return { ...assignment, planLabel: PLAN_LABELS[assignment.plan] ?? assignment.plan };
}

export function filterAssignments(assignments, search = '') {
  const needle = search.trim().toLowerCase();
  if (!needle) {
    return assignments;
  }
  return assignments.filter((assignment) =>
    [assignment.studentName, assignment.parentName, assignment.driverName, assignment.vehicleRegistrationNo, assignment.schoolName]
      .filter(Boolean)
      .join(' ')
      .toLowerCase()
      .includes(needle),
  );
}

/** Free-text search over the audit trail. */
export function filterAudits(audits, search = '') {
  const needle = search.trim().toLowerCase();
  if (!needle) {
    return audits;
  }
  return audits.filter((audit) =>
    [audit.studentName, audit.fromDriverName, audit.toDriverName, audit.reason, audit.performedByName]
      .filter(Boolean)
      .join(' ')
      .toLowerCase()
      .includes(needle),
  );
}

export const AssignmentModel = {
  /** status: 'ACTIVE', 'ENDED' or empty for all. */
  list(status) {
    return http.get('/api/admin/assignments', { query: { status } });
  },

  /** Every reassignment made by an administrator, newest first. */
  audits() {
    return http.get('/api/admin/assignments/audits');
  },

  /**
   * Moves a student to another driver. This is an exceptional, audited action:
   * the reason is stored with the administrator's name.
   */
  reassign({ studentId, newDriverId, reason }) {
    return http.post('/api/admin/assignments/reassign', {
      studentId: Number(studentId),
      newDriverId: Number(newDriverId),
      reason: reason.trim(),
    });
  },

  end(assignmentId, reason) {
    return http.post(apiPath`/api/admin/assignments/${assignmentId}/end`, { reason: reason.trim() });
  },
};
