// Students as the administrator sees them: profile, health notes, pickup people, current assignment.

import { apiPath, http } from '../core/http.js';
import { PLAN_LABELS } from './AssignmentModel.js';

/** Distinct schools of a student list, sorted by name, for the school filter. */
export function schoolsOf(students) {
  const byId = new Map();
  for (const student of students) {
    if (student.school?.id !== undefined && student.school?.id !== null) {
      byId.set(student.school.id, student.school);
    }
  }
  return [...byId.values()].sort((a, b) => String(a.name).localeCompare(String(b.name)));
}

/**
 * @param search     free text matched against student, parent, phone, driver and number plate
 * @param schoolId   '' for every school
 * @param assignment '' | 'ASSIGNED' | 'UNASSIGNED'
 */
export function filterStudents(students, { search = '', schoolId = '', assignment = '' } = {}) {
  const needle = search.trim().toLowerCase();
  return students.filter((student) => {
    if (schoolId !== '' && String(student.school?.id) !== String(schoolId)) {
      return false;
    }
    if (assignment === 'ASSIGNED' && !student.assignment) {
      return false;
    }
    if (assignment === 'UNASSIGNED' && student.assignment) {
      return false;
    }
    if (!needle) {
      return true;
    }
    const haystack = [
      student.fullName,
      student.grade,
      student.parentName,
      student.parentPhone,
      student.assignment?.driverName,
      student.assignment?.vehicleRegistrationNo,
    ]
      .filter(Boolean)
      .join(' ')
      .toLowerCase();
    return haystack.includes(needle);
  });
}

/** True when the student has an allergy or a medical note the driver must know about. */
export function hasHealthNotes(student) {
  return Boolean(String(student.allergies ?? '').trim() || String(student.medicalNotes ?? '').trim());
}

/** Adds the derived fields the views show: `hasHealthNotes` and `planLabel` ("Both trips"). */
export function describeStudent(student) {
  return {
    ...student,
    hasHealthNotes: hasHealthNotes(student),
    planLabel: student.assignment ? PLAN_LABELS[student.assignment.plan] ?? student.assignment.plan : null,
  };
}

export const StudentModel = {
  list() {
    return http.get('/api/admin/students');
  },

  get(id) {
    return http.get(apiPath`/api/admin/students/${id}`);
  },
};
