// Students page: searchable table, detail drawer, and the two assignment actions.

import { h } from '../../core/dom.js';
import { formatDate, formatMoney, plural } from '../../core/format.js';
import { routeHref } from '../../core/router.js';
import { button } from '../components/button.js';
import { confirmDialog } from '../components/confirmDialog.js';
import { createListPanel } from '../components/listPanel.js';
import { openModal } from '../components/modal.js';
import { createRegion, emptyState } from '../components/states.js';
import { chip } from '../components/statusChip.js';
import { banner, detailList, nameCell, oneLine, pageHeader, searchInput, sectionTitle, selectFilter, setFilterOptions, simpleList } from '../components/ui.js';

const REASON_FIELD = { name: 'reason', label: 'Reason', type: 'textarea', required: true, requiredMessage: 'Enter a reason', maxLength: 500, rows: 3, counter: true };

function assignmentCell(student) {
  if (!student.assignment) {
    return chip('Unassigned', 'warning');
  }
  return nameCell(student.assignment.driverName, oneLine(student.assignment.vehicleRegistrationNo));
}

/**
 * @param events  { onFilter({ search, schoolId, assignment }), onOpen(student) }
 */
export function createStudentsView({ events }) {
  let filters = { search: '', schoolId: '', assignment: '' };
  const change = (patch) => {
    filters = { ...filters, ...patch };
    events.onFilter(filters);
  };

  const schoolFilter = selectFilter({ label: 'School', options: [{ value: '', label: 'All schools' }], onChange: (value) => change({ schoolId: value }) });
  const list = createListPanel({
    noun: 'student',
    filters: [
      searchInput({ label: 'Search students', placeholder: 'Search by student, parent, driver or number plate', onInput: (value) => change({ search: value }) }),
      schoolFilter,
      selectFilter({
        label: 'Assignment',
        options: [
          { value: '', label: 'All students' },
          { value: 'ASSIGNED', label: 'Assigned to a driver' },
          { value: 'UNASSIGNED', label: 'Unassigned' },
        ],
        onChange: (value) => change({ assignment: value }),
      }),
    ],
    emptyAll: { title: 'No students yet', message: 'Children appear here when parents add them in the mobile app.', iconName: 'students' },
    table: {
      caption: 'Students',
      onRowClick: (student) => events.onOpen(student),
      rowLabel: (student) => `Open ${student.fullName}`,
      columns: [
        { key: 'fullName', label: 'Student', sortValue: (student) => student.fullName, render: (student) => nameCell(student.fullName, student.grade, { withAvatar: true }) },
        { key: 'school', label: 'School', sortValue: (student) => student.school?.name, render: (student) => student.school?.name ?? '—' },
        { key: 'parentName', label: 'Parent', sortValue: (student) => student.parentName, render: (student) => nameCell(student.parentName, student.parentPhone) },
        { key: 'driver', label: 'Driver', sortValue: (student) => student.assignment?.driverName, render: assignmentCell },
        { key: 'plan', label: 'Plan', render: (student) => student.planLabel ?? '—' },
        { key: 'fee', label: 'Monthly fee', align: 'right', sortValue: (student) => student.assignment?.monthlyFee, render: (student) => (student.assignment ? formatMoney(student.assignment.monthlyFee) : '—') },
        { key: 'health', label: 'Health', render: (student) => (student.hasHealthNotes ? chip('Health note', 'warning') : 'None recorded') },
      ],
    },
  });

  return {
    el: h('div', { class: 'page__content' }, pageHeader({ title: 'Students', subtitle: 'Every child registered by a parent, and the driver who transports them' }), list.el),
    region: list.region,

    /** schools: [{ id, name }] for the school filter. */
    setSchools(schools) {
      setFilterOptions(schoolFilter, [{ value: '', label: 'All schools' }, ...schools.map((school) => ({ value: String(school.id), label: school.name }))], filters.schoolId);
    },

    /** rows: students after filtering, each with `hasHealthNotes` and `planLabel`. */
    showStudents(rows, total) {
      list.showRows(rows, total);
    },

    setSelected(id) {
      list.setSelected(id);
    },
  };
}

/**
 * Opens the student drawer in its loading state.
 * @param events  { onReassign(student), onEnd(student) }
 */
export function openStudentDrawer({ onClose, events }) {
  const region = createRegion({ loading: 'detail', label: 'Loading the student' });
  region.showLoading();
  const modal = openModal({ title: 'Student', variant: 'drawer', size: 'lg', content: region.el, onClose });

  function assignmentSection(student) {
    const { assignment } = student;
    if (!assignment) {
      return [
        emptyState({ title: 'Not assigned to a driver', message: 'Parents normally request a driver in the mobile app. An administrator can assign one here as an exceptional action.', iconName: 'drivers' }),
        h('div', { class: 'drawer__actions' }, button({ label: 'Assign a driver', variant: 'primary', iconName: 'plus', onClick: () => events.onReassign(student) })),
      ];
    }
    return [
      detailList([
        { label: 'Driver', value: h('a', { href: routeHref(`/drivers/${assignment.driverId}`) }, assignment.driverName) },
        { label: 'Driver phone', value: assignment.driverPhone ? h('a', { href: `tel:${assignment.driverPhone}` }, assignment.driverPhone) : null },
        { label: 'Vehicle', value: [assignment.vehicleRegistrationNo, assignment.vehicleModel].filter(Boolean).join(' · ') },
        { label: 'Driver rating', value: assignment.driverRating ? `${Number(assignment.driverRating).toFixed(1)} out of 5` : 'No ratings yet' },
        { label: 'Plan', value: student.planLabel },
        { label: 'Monthly fee', value: formatMoney(assignment.monthlyFee) },
        { label: 'Since', value: formatDate(assignment.startDate) },
      ]),
      h(
        'div',
        { class: 'drawer__actions' },
        button({ label: 'Reassign to another driver', iconName: 'refresh', onClick: () => events.onReassign(student) }),
        button({ label: 'End assignment', variant: 'danger-outline', iconName: 'ban', onClick: () => events.onEnd(student) }),
      ),
    ];
  }

  return {
    region,
    close: () => modal.close({ force: true }),

    /** student: StudentDto with `hasHealthNotes` and `planLabel`. */
    showStudent(student) {
      const pickupPeople = student.pickupPeople ?? [];
      region.show(
        h(
          'div',
          { class: 'drawer__head' },
          nameCell(student.fullName, [student.grade, student.school?.name].filter(Boolean).join(' · '), { withAvatar: true }),
          student.assignment ? chip('Assigned', 'success') : chip('Unassigned', 'warning'),
        ),

        sectionTitle('Profile'),
        detailList([
          { label: 'Date of birth', value: student.dateOfBirth ? formatDate(student.dateOfBirth) : null },
          { label: 'Grade', value: student.grade },
          { label: 'School', value: student.school?.name },
          { label: 'School address', value: student.school?.address },
          { label: 'Pickup and drop-off address', value: student.pickupAddress, wide: true },
          { label: 'Parent', value: student.parentId ? h('a', { href: routeHref(`/parents/${student.parentId}`) }, student.parentName) : student.parentName },
          { label: 'Parent phone', value: student.parentPhone ? h('a', { href: `tel:${student.parentPhone}` }, student.parentPhone) : null },
          { label: 'Emergency contact', value: student.emergencyContactName },
          { label: 'Emergency phone', value: student.emergencyContactPhone ? h('a', { href: `tel:${student.emergencyContactPhone}` }, student.emergencyContactPhone) : null },
        ]),

        sectionTitle('Health notes'),
        student.hasHealthNotes
          ? banner({
              tone: 'warning',
              iconName: 'alert',
              message: detailList(
                [
                  { label: 'Allergies', value: student.allergies },
                  { label: 'Medical notes', value: student.medicalNotes },
                ],
                { columns: 1 },
              ),
            })
          : h('p', { class: 'muted' }, 'No allergies or medical notes were recorded by the parent.'),

        sectionTitle('People allowed to receive the child', pickupPeople.length),
        pickupPeople.length > 0
          ? simpleList(
              pickupPeople.map((person) => h('div', { class: 'person' }, h('span', { class: 'person__name' }, person.name), h('span', { class: 'person__meta' }, [person.relation, person.phone].filter(Boolean).join(' · ') || 'No details given'))),
              { label: 'People allowed to receive the child' },
            )
          : h('p', { class: 'muted' }, 'Only the parent is registered. Other people the parent authorises to receive the child at drop-off are listed here.'),

        sectionTitle('Current assignment'),
        assignmentSection(student),
      );
    },
  };
}

/**
 * Dialog that moves a student to another driver.
 * candidates: [{ id, fullName, vehicle, freeSeats, standby }] - approved drivers able to operate.
 */
export function openReassignDialog({ student, candidates, onConfirm }) {
  const hasDriver = Boolean(student.assignment);
  if (candidates.length === 0) {
    const modal = openModal({
      title: 'No driver available',
      size: 'sm',
      content: h('p', null, 'There is no other approved driver with an active vehicle and account. Approve or reinstate a driver first.'),
      footer: button({ label: 'Close', variant: 'primary', onClick: () => modal.close() }),
    });
    return modal;
  }
  return confirmDialog({
    title: hasDriver ? `Reassign ${student.fullName}?` : `Assign a driver to ${student.fullName}?`,
    size: 'md',
    tone: 'danger',
    confirmLabel: hasDriver ? 'Reassign student' : 'Assign driver',
    message: [
      banner({
        tone: 'warning',
        iconName: 'alert',
        title: 'Exceptional, audited action',
        message: 'Parents normally choose their driver in the app. This change takes effect at once, is recorded in the audit trail with your name and reason, and the parent and the drivers involved are notified.',
      }),
      hasDriver
        ? h('p', null, `${student.fullName} currently rides with ${student.assignment.driverName} (${student.planLabel}). The plan is kept and the monthly fee is recalculated for the new driver.`)
        : h('p', null, `${student.fullName} has no driver. The new assignment covers both trips (morning and afternoon).`),
    ],
    fields: [
      {
        name: 'newDriverId',
        label: 'New driver',
        type: 'select',
        required: true,
        requiredMessage: 'Choose the new driver',
        placeholder: 'Choose a driver',
        options: candidates.map((driver) => ({
          value: String(driver.id),
          label: `${driver.fullName} · ${driver.vehicle || 'no number plate'} · ${driver.freeSeats > 0 ? plural(driver.freeSeats, 'free seat') : 'no free seats'}${driver.standby ? ' · standby' : ''}`,
        })),
        hint: 'Only approved drivers with an active account and vehicle are listed.',
      },
      { ...REASON_FIELD, hint: 'Stored in the audit trail.' },
    ],
    onConfirm,
  });
}

/** Dialog that ends a student's assignment. */
export function openEndAssignmentDialog({ student, onConfirm }) {
  return confirmDialog({
    title: `End ${student.fullName}'s assignment?`,
    tone: 'danger',
    confirmLabel: 'End assignment',
    message: `${student.fullName} will no longer be on the trips of ${student.assignment.driverName}, and the seat becomes free. The parent and the driver are notified, and the parent sees your reason.`,
    fields: [REASON_FIELD],
    onConfirm,
  });
}
