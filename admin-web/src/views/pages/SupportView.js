// Support desk: complaints and service requests in one list, the ticket drawer, and ratings.

import { h } from '../../core/dom.js';
import { formatDate, formatDateTime, humanize, plural } from '../../core/format.js';
import { createForm } from '../components/form.js';
import { createListPanel } from '../components/listPanel.js';
import { openModal } from '../components/modal.js';
import { reviewRow, stars } from '../components/review.js';
import { createRegion } from '../components/states.js';
import { chip, statusChip } from '../components/statusChip.js';
import { createTable } from '../components/table.js';
import { createTabs } from '../components/tabs.js';
import { card, detailList, longText, nameCell, oneLine, pageHeader, searchInput, sectionTitle, selectFilter, simpleList } from '../components/ui.js';

function kindChip(ticket) {
  return chip(humanize(ticket.kind), ticket.kind === 'COMPLAINT' ? 'warning' : 'info');
}

function topic(ticket) {
  return ticket.kind === 'COMPLAINT' ? ticket.category : ticket.requestType ? humanize(ticket.requestType) : null;
}

/**
 * @param tab            'tickets' | 'ratings'
 * @param statusOptions  [{ value, label }] ticket statuses
 * @param kindOptions    [{ value, label }] ticket kinds
 * @param events         { onTabChange(tab), onTicketFilter({ status, kind }), onSearchTickets(text), onOpenTicket(ticket) }
 */
export function createSupportView({ tab, statusOptions, kindOptions, events }) {
  let filter = { status: '', kind: '' };
  const changeFilter = (patch) => {
    filter = { ...filter, ...patch };
    events.onTicketFilter(filter);
  };

  const tickets = createListPanel({
    noun: 'ticket',
    filters: [
      searchInput({ label: 'Search tickets', placeholder: 'Search by reference, subject, person or student', onInput: (value) => events.onSearchTickets(value) }),
      selectFilter({ label: 'Status', options: [{ value: '', label: 'Any status' }, ...statusOptions], onChange: (value) => changeFilter({ status: value }) }),
      selectFilter({ label: 'Kind', options: [{ value: '', label: 'Complaints and requests' }, ...kindOptions], onChange: (value) => changeFilter({ kind: value }) }),
    ],
    emptyAll: { title: 'No tickets to show', message: 'Complaints and service requests sent by parents and drivers from the app appear here, newest first.', iconName: 'support' },
    table: {
      caption: 'Support tickets',
      rowKey: (ticket) => ticket.ref,
      onRowClick: (ticket) => events.onOpenTicket(ticket),
      rowLabel: (ticket) => `Open ticket ${ticket.ref}`,
      columns: [
        { key: 'ref', label: 'Ticket', sortValue: (ticket) => ticket.ref, render: (ticket) => nameCell(oneLine(ticket.ref), oneLine(formatDate(ticket.createdAt))) },
        { key: 'kind', label: 'Kind', sortValue: (ticket) => ticket.kind, render: kindChip },
        { key: 'subject', label: 'Subject', render: (ticket) => nameCell(ticket.subject || 'No subject', topic(ticket)) },
        { key: 'submittedByName', label: 'From', sortValue: (ticket) => ticket.submittedByName, render: (ticket) => nameCell(ticket.submittedByName, humanize(ticket.submittedByRole)) },
        { key: 'status', label: 'Status', sortValue: (ticket) => ticket.status, render: (ticket) => statusChip('ticket', ticket.status) },
        { key: 'respondedAt', label: 'Last response', nowrap: true, render: (ticket) => (ticket.respondedAt ? formatDateTime(ticket.respondedAt) : 'Not answered') },
      ],
    },
  });

  const ratings = createRegion({ loading: 'list', label: 'Loading ratings' });
  const tabs = createTabs({
    label: 'Support desk',
    selected: tab,
    onSelect: (id) => events.onTabChange(id),
    tabs: [
      { id: 'tickets', label: 'Tickets', panel: tickets.el },
      { id: 'ratings', label: 'Ratings', panel: ratings.el },
    ],
  });

  return {
    el: h('div', { class: 'page__content' }, pageHeader({ title: 'Support desk', subtitle: 'Complaints, service requests and the ratings parents give their drivers' }), tabs.el),
    regions: { tickets: tickets.region, ratings },
    showTab: (id) => tabs.show(id),
    showTickets: (rows, total) => tickets.showRows(rows, total),
    /** Marks the row of the ticket whose drawer is open (by reference), or none with null. */
    setSelectedTicket: (ref) => tickets.setSelected(ref),

    /** reviews: ReviewDto[]; byDriver: [{ driverId, driverName, count, average }] best first. */
    showRatings(reviews, byDriver) {
      if (reviews.length === 0) {
        ratings.showEmpty({ title: 'No ratings yet', message: 'Parents can rate their driver once a month in the app. The ratings and written feedback appear here.', iconName: 'star' });
        return;
      }
      ratings.show(
        h(
          'div',
          { class: 'grid grid--1-2' },
          card({
            title: 'Average by driver',
            flush: true,
            content: createTable({
              caption: 'Average rating by driver',
              rows: byDriver,
              rowKey: (entry) => entry.driverId,
              pageSize: 12,
              columns: [
                { key: 'driverName', label: 'Driver', render: (entry) => entry.driverName },
                { key: 'average', label: 'Average', render: (entry) => h('span', { class: 'rating-average' }, stars(Math.round(entry.average)), ` ${entry.average.toFixed(1)}`) },
                { key: 'count', label: 'Ratings', align: 'right', render: (entry) => String(entry.count) },
              ],
            }).el,
          }),
          card({ title: 'All ratings', subtitle: plural(reviews.length, 'rating'), content: simpleList(reviews.map((review) => reviewRow(review, { showDriver: true })), { label: 'All ratings' }) }),
        ),
      );
    },
  };
}

/**
 * Opens the drawer of one ticket in its loading state and returns a handle:
 * { region, showTicket(ticket), close() }. showTicket draws the ticket with the form that sets
 * its status and response.
 *
 * @param ref               the ticket reference shown in the title ("C-12")
 * @param statusOptions     [{ value, label }]
 * @param responseRequired  (status) => boolean, the server's rule (owned by SupportModel)
 * @param onSubmit          (ticket, { status, response }, form) => promise<TicketDto | null>; on
 *                          success the drawer shows the returned ticket
 * @param onClose           called when the administrator closes the drawer
 */
export function openTicketDrawer({ ref, statusOptions, responseRequired, onSubmit, onClose = null }) {
  const region = createRegion({ loading: 'detail', label: `Loading ticket ${ref}` });
  const body = h('div', { class: 'ticket' });
  const modal = openModal({ title: `Ticket ${ref}`, variant: 'drawer', size: 'lg', content: region.el, onClose });
  region.showLoading();

  function render(current) {
    const form = createForm({
      label: 'Update ticket',
      submitLabel: 'Save update',
      fields: [
        { name: 'status', label: 'Status', type: 'select', value: current.status, options: statusOptions, required: true, requiredMessage: 'Choose a status' },
        {
          name: 'response',
          label: 'Response to the sender',
          type: 'textarea',
          rows: 5,
          maxLength: 2000,
          counter: true,
          value: current.response ?? '',
          hint: 'Required when the ticket is resolved or declined. The sender reads it in the app.',
        },
      ],
      validate: (values) => (responseRequired(values.status) && !values.response.trim() ? { response: 'Write a response so the sender knows the outcome' } : {}),
      onSubmit: async (values) => {
        modal.setBusy(true);
        let updated = null;
        try {
          updated = await onSubmit(current, values, form);
        } finally {
          modal.setBusy(false);
        }
        if (updated) {
          render(updated);
          // The form was rebuilt; keep keyboard focus inside the drawer.
          modal.dialog.focus();
        }
      },
    });

    body.replaceChildren(
      h('div', { class: 'drawer__head' }, h('div', { class: 'chips' }, kindChip(current), statusChip('ticket', current.status)), h('span', { class: 'muted' }, `Sent ${formatDateTime(current.createdAt)}`)),
      h('h3', { class: 'ticket__subject' }, current.subject || 'No subject'),
      longText(current.message),
      detailList([
        { label: 'From', value: `${current.submittedByName} (${humanize(current.submittedByRole)})` },
        { label: 'Phone', value: current.submittedByPhone ? h('a', { href: `tel:${current.submittedByPhone}` }, current.submittedByPhone) : null },
        { label: current.kind === 'COMPLAINT' ? 'Category' : 'Request type', value: topic(current) },
        { label: 'Student', value: current.studentName },
        current.againstDriverName ? { label: 'About driver', value: current.againstDriverName } : null,
        current.dateFrom ? { label: 'Dates', value: `${formatDate(current.dateFrom)}${current.dateTo && current.dateTo !== current.dateFrom ? ` to ${formatDate(current.dateTo)}` : ''}` } : null,
      ]),

      sectionTitle('Response'),
      current.response
        ? h('div', { class: 'ticket__response' }, longText(current.response), h('p', { class: 'muted' }, `Answered by ${current.respondedByName ?? 'an administrator'} on ${formatDateTime(current.respondedAt)}`))
        : h('p', { class: 'muted' }, 'Not answered yet.'),

      sectionTitle('Update this ticket'),
      h('p', { class: 'muted' }, 'The sender is notified of every update.'),
      form.el,
    );
  }

  return {
    region,
    showTicket(ticket) {
      render(ticket);
      region.show(body);
    },
    close: () => modal.close({ force: true }),
  };
}
