// Tabular reports and their CSV export.

import { apiPath, http } from '../core/http.js';
import { addDays, todayIso } from '../core/format.js';

export const REPORT_TYPES = [
  { type: 'TRIPS', title: 'Trips', description: 'Every trip with its status, driver, students and times.' },
  { type: 'ATTENDANCE', title: 'Attendance', description: 'Boarded, dropped-off and absent records per student.' },
  { type: 'PAYMENTS', title: 'Payments', description: 'Invoices by due date with their status and payment time.' },
  { type: 'DRIVERS', title: 'Drivers', description: 'Verification, vehicle, seats used and ratings per driver.' },
  { type: 'STUDENTS', title: 'Students', description: 'Which student rides with which driver and vehicle.' },
  { type: 'INCIDENTS', title: 'Incidents', description: 'Emergency alerts with who responded and how they ended.' },
];

/** The last 30 days up to today (Colombo time): the same default the server uses. */
export function defaultReportRange(now = new Date()) {
  const to = todayIso(now);
  return { from: addDays(to, -29), to };
}

/** Checks a date range before asking the server. Returns a message, or null when it is valid. */
export function reportRangeProblem(from, to) {
  if (!from || !to) {
    return 'Choose both a start date and an end date.';
  }
  if (from > to) {
    return 'The start date must be on or before the end date.';
  }
  if (from < addDays(to, -366)) {
    return 'A report can cover at most one year.';
  }
  return null;
}

export const ReportModel = {
  /** { type, title, from, to, columns, rows, generatedAt } - rows are arrays of text cells. */
  preview({ type, from, to }) {
    return http.get(apiPath`/api/admin/reports/${type}`, { query: { from, to } });
  },

  /** Downloads the report as CSV. Returns { blob, fileName }. */
  async exportCsv({ type, from, to }) {
    const file = await http.getBlob(apiPath`/api/admin/reports/${type}/export`, { query: { from, to } });
    const fallback = `novasys-${String(type).toLowerCase()}-${from}-to-${to}.csv`;
    return { blob: file.blob, fileName: file.fileName === 'download' ? fallback : file.fileName };
  },
};
