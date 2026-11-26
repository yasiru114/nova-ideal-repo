// Assignments page: active permanent assignments and the audit trail of reassignments.

import { h } from '../../core/dom.js';
import { formatDate, formatDateTime, formatKm, formatMoney } from '../../core/format.js';
import { createListPanel } from '../components/listPanel.js';
import { createTabs } from '../components/tabs.js';
import { longText, nameCell, oneLine, pageHeader, searchInput } from '../components/ui.js';

/**
 * @param tab     'active' | 'audit'
 * @param events  { onTabChange(tab), onSearchAssignments(text), onSearchAudits(text), onOpenStudent(studentId) }
 */
export function createAssignmentsView({ tab, events }) {
  const active = createListPanel({
    noun: 'assignment',
    subtitle: 'Which student rides with which driver. Select a row to open the student and change the assignment.',
    filters: [searchInput({ label: 'Search assignments', placeholder: 'Search by student, parent, driver, school or number plate', onInput: (value) => events.onSearchAssignments(value) })],
    emptyAll: { title: 'No active assignments', message: 'An assignment is created when a driver accepts a parent\'s transport request. It then appears here.', iconName: 'assignments' },
    table: {
      caption: 'Active assignments',
      onRowClick: (assignment) => events.onOpenStudent(assignment.studentId),
      rowLabel: (assignment) => `Open ${assignment.studentName}`,
      columns: [
        { key: 'studentName', label: 'Student', sortValue: (assignment) => assignment.studentName, render: (assignment) => nameCell(assignment.studentName, assignment.grade) },
        { key: 'schoolName', label: 'School', sortValue: (assignment) => assignment.schoolName, render: (assignment) => assignment.schoolName ?? '—' },
        { key: 'parentName', label: 'Parent', sortValue: (assignment) => assignment.parentName, render: (assignment) => nameCell(assignment.parentName, assignment.parentPhone) },
        { key: 'driverName', label: 'Driver', sortValue: (assignment) => assignment.driverName, render: (assignment) => nameCell(assignment.driverName, oneLine(assignment.vehicleRegistrationNo)) },
        { key: 'plan', label: 'Plan', render: (assignment) => assignment.planLabel },
        { key: 'distanceKm', label: 'Distance', align: 'right', sortValue: (assignment) => assignment.distanceKm, render: (assignment) => formatKm(assignment.distanceKm) },
        { key: 'monthlyFee', label: 'Monthly fee', align: 'right', sortValue: (assignment) => assignment.monthlyFee, render: (assignment) => formatMoney(assignment.monthlyFee) },
        { key: 'startDate', label: 'Since', nowrap: true, sortValue: (assignment) => assignment.startDate, render: (assignment) => formatDate(assignment.startDate) },
      ],
    },
  });

  const audits = createListPanel({
    noun: 'entry',
    pluralNoun: 'entries',
    subtitle: 'Every time an administrator moved a student to another driver, with the reason given.',
    filters: [searchInput({ label: 'Search the audit trail', placeholder: 'Search by student, driver, reason or administrator', onInput: (value) => events.onSearchAudits(value) })],
    emptyAll: { title: 'No reassignments yet', message: 'When an administrator reassigns a student from the Students page, the change is recorded here with their name and reason.', iconName: 'activity' },
    table: {
      caption: 'Reassignment audit trail',
      columns: [
        { key: 'createdAt', label: 'When', nowrap: true, sortValue: (audit) => audit.createdAt, render: (audit) => formatDateTime(audit.createdAt) },
        { key: 'studentName', label: 'Student', sortValue: (audit) => audit.studentName, render: (audit) => audit.studentName },
        { key: 'fromDriverName', label: 'From', render: (audit) => audit.fromDriverName ?? 'Unassigned' },
        { key: 'toDriverName', label: 'To', render: (audit) => audit.toDriverName ?? '—' },
        { key: 'reason', label: 'Reason', render: (audit) => longText(audit.reason) },
        { key: 'performedByName', label: 'By', sortValue: (audit) => audit.performedByName, render: (audit) => audit.performedByName ?? '—' },
      ],
    },
  });

  const tabs = createTabs({
    label: 'Assignments',
    selected: tab,
    onSelect: (id) => events.onTabChange(id),
    tabs: [
      { id: 'active', label: 'Active assignments', panel: active.el },
      { id: 'audit', label: 'Audit trail', panel: audits.el },
    ],
  });

  return {
    el: h('div', { class: 'page__content' }, pageHeader({ title: 'Assignments', subtitle: 'Permanent student-to-driver assignments and the record of administrator changes' }), tabs.el),
    regions: { active: active.region, audits: audits.region },
    showTab: (id) => tabs.show(id),
    showAssignments: (rows, total) => active.showRows(rows, total),
    showAudits: (rows, total) => audits.showRows(rows, total),
  };
}
