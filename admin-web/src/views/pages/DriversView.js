// Drivers and vehicles page: table, detail drawer, suspend/reinstate, standby, vehicle editing.

import { h } from '../../core/dom.js';
import { formatDate, formatDateTime, formatMoney, formatRating, humanize } from '../../core/format.js';
import { routeHref } from '../../core/router.js';
import { button, linkButton } from '../components/button.js';
import { confirmDialog } from '../components/confirmDialog.js';
import { openFormDialog } from '../components/formDialog.js';
import { createListPanel } from '../components/listPanel.js';
import { openModal } from '../components/modal.js';
import { reviewRow } from '../components/review.js';
import { createRegion, emptyState } from '../components/states.js';
import { chip, statusChip } from '../components/statusChip.js';
import { createTable } from '../components/table.js';
import { banner, detailList, emailText, nameCell, pageHeader, searchInput, sectionTitle, selectFilter, simpleList } from '../components/ui.js';

/** "3 of 8" with a small bar; the text carries the meaning, the bar only illustrates it. */
function seatMeter(label, used, capacity) {
  const percent = capacity > 0 ? Math.min(100, Math.round((used / capacity) * 100)) : 0;
  return h(
    'div',
    { class: 'seat-meter' },
    h('span', { class: 'seat-meter__text' }, `${label}: ${used} of ${capacity}`),
    h('span', { class: 'seat-meter__track', 'aria-hidden': 'true' }, h('span', { class: ['seat-meter__fill', used >= capacity && capacity > 0 && 'is-full'], style: { width: `${percent}%` } })),
  );
}

function seatsCell(driver) {
  if (!driver.vehicle) {
    return 'No vehicle';
  }
  return h('div', { class: 'seat-meters' }, seatMeter('Morning', driver.seats.morningUsed, driver.seats.capacity), seatMeter('Afternoon', driver.seats.afternoonUsed, driver.seats.capacity));
}

function stateChips(driver) {
  return h(
    'div',
    { class: 'chips' },
    statusChip('verification', driver.verificationStatus),
    driver.suspended ? chip('Suspended', 'danger') : null,
    driver.standby ? chip('Standby', 'info') : null,
    driver.accountStatus === 'DISABLED' ? chip('Account disabled', 'danger') : null,
  );
}

function vehicleCell(driver) {
  if (!driver.vehicle) {
    return '—';
  }
  return h('div', { class: 'name-cell__text' }, h('span', { class: 'name-cell__name nowrap' }, driver.vehicle.registrationNo), h('span', { class: 'name-cell__secondary' }, driver.vehicle.model ?? 'Model not given'), driver.vehicle.status === 'ACTIVE' ? null : statusChip('vehicle', driver.vehicle.status));
}

/**
 * @param stateOptions  [{ value, label }] for the state filter
 * @param events        { onFilter({ search, state }), onOpen(driver) }
 */
export function createDriversView({ stateOptions, events }) {
  let filters = { search: '', state: '' };
  const change = (patch) => {
    filters = { ...filters, ...patch };
    events.onFilter(filters);
  };

  const list = createListPanel({
    noun: 'driver',
    filters: [
      searchInput({ label: 'Search drivers', placeholder: 'Search by name, phone, number plate or model', onInput: (value) => change({ search: value }) }),
      selectFilter({ label: 'Show', options: [{ value: '', label: 'All drivers' }, ...stateOptions], onChange: (value) => change({ state: value }) }),
    ],
    emptyAll: { title: 'No drivers yet', message: 'Drivers appear here when they register in the mobile app.', iconName: 'drivers' },
    table: {
      caption: 'Drivers and vehicles',
      onRowClick: (driver) => events.onOpen(driver),
      rowLabel: (driver) => `Open ${driver.fullName}`,
      columns: [
        { key: 'fullName', label: 'Driver', sortValue: (driver) => driver.fullName, render: (driver) => nameCell(driver.fullName, driver.phone, { withAvatar: true }) },
        { key: 'state', label: 'Status', sortValue: (driver) => driver.verificationStatus, render: stateChips },
        { key: 'vehicle', label: 'Vehicle', sortValue: (driver) => driver.vehicle?.registrationNo, render: vehicleCell },
        { key: 'seats', label: 'Seats used per trip', render: seatsCell },
        { key: 'rating', label: 'Rating', sortValue: (driver) => (driver.ratingCount ? driver.ratingAverage : null), render: (driver) => formatRating(driver.ratingAverage, driver.ratingCount) },
      ],
    },
  });

  return {
    el: h('div', { class: 'page__content' }, pageHeader({ title: 'Drivers and vehicles', subtitle: 'Verification status, vehicles, seats in use and ratings' }), list.el),
    region: list.region,
    showDrivers: (rows, total) => list.showRows(rows, total),
    setSelected: (id) => list.setSelected(id),
  };
}

/**
 * Opens the driver drawer in its loading state.
 * @param events  { onSuspend(driver), onReinstate(driver), onStandby(driver, value), onEditVehicle(driver) }
 */
export function openDriverDrawer({ onClose, events }) {
  const region = createRegion({ loading: 'detail', label: 'Loading the driver' });
  region.showLoading();
  const modal = openModal({ title: 'Driver', variant: 'drawer', size: 'lg', content: region.el, onClose });

  function vehicleSection(driver) {
    const { vehicle } = driver;
    if (!vehicle) {
      return [
        emptyState({ title: 'No vehicle registered', message: 'The driver has not added a vehicle yet. You can add it on their behalf.', iconName: 'drivers' }),
        h('div', { class: 'drawer__actions' }, button({ label: 'Add vehicle', variant: 'primary', iconName: 'plus', onClick: () => events.onEditVehicle(driver) })),
      ];
    }
    return [
      detailList([
        { label: 'Number plate', value: vehicle.registrationNo },
        { label: 'Status', value: statusChip('vehicle', vehicle.status) },
        { label: 'Model', value: vehicle.model },
        { label: 'Year', value: vehicle.modelYear ? String(vehicle.modelYear) : null },
        { label: 'Student seats', value: String(vehicle.capacity) },
        { label: 'Air conditioning', value: vehicle.airConditioned ? 'Yes' : 'No' },
        { label: 'Female attendant', value: vehicle.femaleAttendant ? 'Yes' : 'No' },
      ]),
      h('div', { class: 'seat-meters seat-meters--wide' }, seatMeter('Morning seats used', driver.seats.morningUsed, driver.seats.capacity), seatMeter('Afternoon seats used', driver.seats.afternoonUsed, driver.seats.capacity)),
      h('div', { class: 'drawer__actions' }, button({ label: 'Edit vehicle', iconName: 'edit', onClick: () => events.onEditVehicle(driver) })),
    ];
  }

  return {
    region,
    close: () => modal.close({ force: true }),

    /** detail: { driver (with `seats`), documents, assignments (with `planLabel`), reviews } */
    showDriver({ driver, assignments, reviews, documentSummary }) {
      const activeAssignments = assignments.filter((assignment) => assignment.status === 'ACTIVE');
      region.show(
        h('div', { class: 'drawer__head' }, nameCell(driver.fullName, driver.phone, { withAvatar: true }), stateChips(driver)),
        driver.suspended
          ? banner({
              tone: 'danger',
              iconName: 'ban',
              title: `Suspended${driver.suspendedAt ? ` since ${formatDateTime(driver.suspendedAt)}` : ''}`,
              message: `Reason: ${driver.suspensionReason || 'not recorded'}. The driver cannot start trips or accept requests.`,
            })
          : null,
        driver.verificationStatus === 'REJECTED' && driver.reviewNote ? banner({ tone: 'warning', iconName: 'info', title: 'Verification rejected', message: `Reason given: ${driver.reviewNote}` }) : null,

        sectionTitle('Profile'),
        detailList([
          { label: 'Phone', value: driver.phone ? h('a', { href: `tel:${driver.phone}` }, driver.phone) : null },
          { label: 'Email', value: driver.email ? h('a', { href: `mailto:${driver.email}` }, emailText(driver.email)) : null },
          { label: 'Driving licence', value: driver.licenseNo },
          { label: 'National ID', value: driver.nicNo },
          { label: 'Price per km', value: driver.pricePerKm === null || driver.pricePerKm === undefined ? null : formatMoney(driver.pricePerKm) },
          { label: 'Rating', value: formatRating(driver.ratingAverage, driver.ratingCount) },
          { label: 'Home address', value: driver.homeAddress, wide: true },
          { label: 'Pickup areas', value: driver.pickupAreas, wide: true },
          { label: 'Schools served', value: (driver.schools ?? []).map((school) => school.name).join(', '), wide: true },
          { label: 'Bank', value: [driver.bankName, driver.bankAccountNo].filter(Boolean).join(' · ') },
          { label: 'Registered', value: formatDate(driver.createdAt) },
          { label: 'Account', value: statusChip('account', driver.accountStatus) },
        ]),

        sectionTitle('Verification'),
        h('p', { class: 'muted' }, documentSummary),
        h('div', { class: 'drawer__actions' }, linkButton({ label: 'Review documents', href: routeHref(`/verification/${driver.id}`), iconName: 'verification' })),

        sectionTitle('Vehicle'),
        vehicleSection(driver),

        sectionTitle('Availability'),
        h(
          'div',
          { class: 'drawer__actions' },
          driver.suspended
            ? button({ label: 'Reinstate driver', variant: 'primary', iconName: 'check', onClick: () => events.onReinstate(driver) })
            : button({ label: 'Suspend driver', variant: 'danger-outline', iconName: 'ban', onClick: () => events.onSuspend(driver) }),
          driver.standby
            ? button({ label: 'Remove from standby', onClick: () => events.onStandby(driver, false) })
            : button({ label: 'Mark as standby driver', onClick: () => events.onStandby(driver, true) }),
        ),
        h(
          'p',
          { class: 'muted' },
          driver.standby
            ? 'Standby: this driver is not offered to parents in the app and is kept as a replacement an administrator can assign.'
            : 'A standby driver is not offered to parents in the app; they are kept as a replacement an administrator can assign when another driver is unavailable.',
        ),

        sectionTitle('Assigned students', activeAssignments.length),
        assignments.length > 0
          ? createTable({
              caption: `Assignments of ${driver.fullName}`,
              rows: assignments,
              pageSize: 8,
              columns: [
                { key: 'studentName', label: 'Student', render: (assignment) => h('a', { href: routeHref(`/students/${assignment.studentId}`) }, assignment.studentName) },
                { key: 'schoolName', label: 'School', render: (assignment) => assignment.schoolName ?? '—' },
                { key: 'plan', label: 'Plan', render: (assignment) => assignment.planLabel },
                { key: 'monthlyFee', label: 'Monthly fee', align: 'right', render: (assignment) => formatMoney(assignment.monthlyFee) },
                { key: 'status', label: 'Status', render: (assignment) => statusChip('assignment', assignment.status) },
                { key: 'dates', label: 'Period', render: (assignment) => `${formatDate(assignment.startDate)}${assignment.endDate ? ` to ${formatDate(assignment.endDate)}` : ' onwards'}` },
              ],
            }).el
          : h('p', { class: 'muted' }, 'No students yet. Students whose transport requests this driver accepts are listed here.'),

        sectionTitle('Reviews from parents', reviews.length),
        reviews.length > 0 ? simpleList(reviews.map((review) => reviewRow(review)), { label: 'Reviews' }) : h('p', { class: 'muted' }, 'No reviews yet. Monthly ratings from parents are listed here.'),
      );
    },
  };
}

/** Dialog that asks for the reason of a suspension. affectedStudents: number of active assignments. */
export function openSuspendDialog({ driver, onConfirm }) {
  return confirmDialog({
    title: `Suspend ${driver.fullName}?`,
    tone: 'danger',
    confirmLabel: 'Suspend driver',
    message: `${driver.fullName} will not be able to start trips or accept requests until reinstated. The driver is told the reason, and parents of the students assigned to this driver are told the driver is temporarily unavailable.`,
    fields: [{ name: 'reason', label: 'Reason for the suspension', type: 'textarea', required: true, requiredMessage: 'Enter a reason', maxLength: 500, rows: 3, counter: true, hint: 'Shown to the driver.' }],
    onConfirm,
  });
}

export function openReinstateDialog({ driver, onConfirm }) {
  return confirmDialog({
    title: `Reinstate ${driver.fullName}?`,
    confirmLabel: 'Reinstate driver',
    message: `${driver.fullName} will be able to start trips and accept requests again. The driver and the parents of assigned students are notified.`,
    onConfirm,
  });
}

/**
 * Dialog with the vehicle form.
 * @param vehicleStatuses  status codes offered in the form
 * @param onSubmit         (values, form) => promise<boolean>; the dialog closes on true
 */
export function openVehicleDialog({ driver, vehicleStatuses, onSubmit }) {
  const vehicle = driver.vehicle ?? {};
  return openFormDialog({
    title: driver.vehicle ? `Edit the vehicle of ${driver.fullName}` : `Add a vehicle for ${driver.fullName}`,
    size: 'md',
    form: {
      label: 'Vehicle',
      submitLabel: 'Save vehicle',
      className: 'form--grid',
      fields: [
        { name: 'registrationNo', label: 'Number plate', required: true, requiredMessage: 'Enter the number plate', maxLength: 20, value: vehicle.registrationNo, width: 'half', placeholder: 'WP CAB-1234' },
        { name: 'model', label: 'Model', maxLength: 80, value: vehicle.model, width: 'half', placeholder: 'Toyota HiAce' },
        { name: 'modelYear', label: 'Year', type: 'number', integer: true, min: 1980, max: 2100, value: vehicle.modelYear, width: 'half' },
        { name: 'capacity', label: 'Student seats', type: 'number', integer: true, min: 1, max: 60, required: true, requiredMessage: 'Enter the number of student seats', value: vehicle.capacity, width: 'half', hint: 'Cannot be lower than the seats already reserved.' },
        {
          name: 'status',
          label: 'Vehicle status',
          type: 'select',
          value: vehicle.status ?? 'ACTIVE',
          options: vehicleStatuses.map((status) => ({ value: status, label: humanize(status) })),
          hint: 'Only an active vehicle can run trips and take new students.',
        },
        { name: 'airConditioned', label: 'Air conditioning', type: 'checkbox', value: vehicle.airConditioned },
        { name: 'femaleAttendant', label: 'Female attendant on board', type: 'checkbox', value: vehicle.femaleAttendant },
      ],
    },
    onSubmit,
  });
}
