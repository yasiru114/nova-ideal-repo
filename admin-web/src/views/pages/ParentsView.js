// Parents page: table, detail drawer with children and invoices, disable/enable account.

import { h } from '../../core/dom.js';
import { formatDate, formatDateTime, formatMoney, formatMonth, plural } from '../../core/format.js';
import { routeHref } from '../../core/router.js';
import { button } from '../components/button.js';
import { confirmDialog } from '../components/confirmDialog.js';
import { createListPanel } from '../components/listPanel.js';
import { openModal } from '../components/modal.js';
import { createRegion } from '../components/states.js';
import { chip, statusChip } from '../components/statusChip.js';
import { createTable } from '../components/table.js';
import { detailList, emailText, nameCell, pageHeader, searchInput, sectionTitle, selectFilter, simpleList } from '../components/ui.js';

/**
 * @param events  { onFilter({ search, status }), onOpen(parent) }
 */
export function createParentsView({ events }) {
  let filters = { search: '', status: '' };
  const change = (patch) => {
    filters = { ...filters, ...patch };
    events.onFilter(filters);
  };

  const list = createListPanel({
    noun: 'parent',
    filters: [
      searchInput({ label: 'Search parents', placeholder: 'Search by name, phone, email or address', onInput: (value) => change({ search: value }) }),
      selectFilter({
        label: 'Account',
        options: [
          { value: '', label: 'All accounts' },
          { value: 'ACTIVE', label: 'Active' },
          { value: 'DISABLED', label: 'Disabled' },
        ],
        onChange: (value) => change({ status: value }),
      }),
    ],
    emptyAll: { title: 'No parents yet', message: 'Parents appear here when they register in the mobile app.', iconName: 'parents' },
    table: {
      caption: 'Parents',
      onRowClick: (parent) => events.onOpen(parent),
      rowLabel: (parent) => `Open ${parent.fullName}`,
      columns: [
        { key: 'fullName', label: 'Parent', sortValue: (parent) => parent.fullName, render: (parent) => nameCell(parent.fullName, emailText(parent.email), { withAvatar: true }) },
        { key: 'phone', label: 'Phone', nowrap: true, render: (parent) => parent.phone ?? '—' },
        { key: 'address', label: 'Address', render: (parent) => parent.address ?? '—' },
        { key: 'children', label: 'Children', align: 'right', sortValue: (parent) => parent.children, render: (parent) => String(parent.children ?? 0) },
        { key: 'status', label: 'Account', sortValue: (parent) => parent.status, render: (parent) => statusChip('account', parent.status) },
        { key: 'createdAt', label: 'Registered', nowrap: true, sortValue: (parent) => parent.createdAt, render: (parent) => formatDate(parent.createdAt) },
        { key: 'lastLoginAt', label: 'Last sign-in', nowrap: true, sortValue: (parent) => parent.lastLoginAt, render: (parent) => (parent.lastLoginAt ? formatDateTime(parent.lastLoginAt) : 'Never') },
      ],
    },
  });

  return {
    el: h('div', { class: 'page__content' }, pageHeader({ title: 'Parents', subtitle: 'Parent accounts, their children and their invoices' }), list.el),
    region: list.region,
    showParents: (rows, total) => list.showRows(rows, total),
    setSelected: (id) => list.setSelected(id),
  };
}

function childRow(student) {
  return h(
    'div',
    { class: 'person' },
    h('a', { class: 'person__name', href: routeHref(`/students/${student.id}`) }, student.fullName),
    h('span', { class: 'person__meta' }, [student.grade, student.school?.name].filter(Boolean).join(' · ')),
    student.assignment ? h('span', { class: 'person__meta' }, `Rides with ${student.assignment.driverName} (${student.assignment.vehicleRegistrationNo ?? 'no number plate'})`) : chip('Unassigned', 'warning'),
  );
}

/**
 * Opens the parent drawer in its loading state.
 * @param events  { onSetStatus(parent, status) }
 */
export function openParentDrawer({ onClose, events }) {
  const region = createRegion({ loading: 'detail', label: 'Loading the parent' });
  region.showLoading();
  const modal = openModal({ title: 'Parent', variant: 'drawer', size: 'lg', content: region.el, onClose });

  return {
    region,
    close: () => modal.close({ force: true }),

    /** detail: { parent, students, invoices } */
    showParent({ parent, students, invoices }) {
      const active = parent.status === 'ACTIVE';
      region.show(
        h('div', { class: 'drawer__head' }, nameCell(parent.fullName, emailText(parent.email), { withAvatar: true }), statusChip('account', parent.status)),
        active
          ? null
          : h('p', { class: 'muted' }, 'This account is disabled: the parent cannot sign in to the mobile app.'),

        sectionTitle('Contact'),
        detailList([
          { label: 'Phone', value: parent.phone ? h('a', { href: `tel:${parent.phone}` }, parent.phone) : null },
          { label: 'Email', value: parent.email ? h('a', { href: `mailto:${parent.email}` }, emailText(parent.email)) : null },
          { label: 'Address', value: parent.address, wide: true },
          { label: 'Registered', value: formatDate(parent.createdAt) },
          { label: 'Last sign-in', value: parent.lastLoginAt ? formatDateTime(parent.lastLoginAt) : 'Never' },
        ]),

        sectionTitle('Children', students.length),
        students.length > 0 ? simpleList(students.map(childRow), { label: 'Children' }) : h('p', { class: 'muted' }, 'No children yet. Children the parent adds in the app are listed here.'),

        sectionTitle('Invoices', invoices.length),
        invoices.length > 0
          ? createTable({
              caption: `Invoices of ${parent.fullName}`,
              rows: invoices,
              pageSize: 6,
              columns: [
                { key: 'invoiceNo', label: 'Invoice', nowrap: true, render: (invoice) => invoice.invoiceNo },
                { key: 'billingMonth', label: 'Month', nowrap: true, render: (invoice) => formatMonth(invoice.billingMonth) },
                { key: 'amount', label: 'Amount', align: 'right', render: (invoice) => formatMoney(invoice.amount) },
                { key: 'dueDate', label: 'Due', nowrap: true, render: (invoice) => formatDate(invoice.dueDate) },
                { key: 'status', label: 'Status', render: (invoice) => statusChip('invoice', invoice.status) },
              ],
            }).el
          : h('p', { class: 'muted' }, 'No invoices yet. Monthly invoices for the children\'s transport are listed here.'),

        sectionTitle('Account'),
        h(
          'div',
          { class: 'drawer__actions' },
          active
            ? button({ label: 'Disable account', variant: 'danger-outline', iconName: 'ban', onClick: () => events.onSetStatus(parent, 'DISABLED') })
            : button({ label: 'Enable account', variant: 'primary', iconName: 'check', onClick: () => events.onSetStatus(parent, 'ACTIVE') }),
        ),
      );
    },
  };
}

/** Confirmation before a parent account is disabled or enabled. */
export function openParentStatusDialog({ parent, status, onConfirm }) {
  const disabling = status === 'DISABLED';
  return confirmDialog({
    title: disabling ? `Disable ${parent.fullName}'s account?` : `Enable ${parent.fullName}'s account?`,
    tone: disabling ? 'danger' : 'primary',
    confirmLabel: disabling ? 'Disable account' : 'Enable account',
    message: disabling
      ? `${parent.fullName} will not be able to sign in to the mobile app until the account is enabled again. ${plural(parent.children ?? 0, 'child', 'children')} and their assignments are not changed.`
      : `${parent.fullName} will be able to sign in to the mobile app again.`,
    onConfirm,
  });
}
