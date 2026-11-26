// Payments page: summary cards, invoices, payment transactions and driver settlements.
// Payments are simulated by the backend, and the page says so.

import { h } from '../../core/dom.js';
import { formatDate, formatDateTime, formatMoney, formatMonth, humanize, plural } from '../../core/format.js';
import { button } from '../components/button.js';
import { confirmDialog } from '../components/confirmDialog.js';
import { createListPanel } from '../components/listPanel.js';
import { createRegion } from '../components/states.js';
import { statusChip } from '../components/statusChip.js';
import { createTabs } from '../components/tabs.js';
import { banner, dateFilter, nameCell, oneLine, pageHeader, searchInput, selectFilter, statCard } from '../components/ui.js';

/**
 * The line under the status of an invoice: when it was paid, or when the parent was last
 * reminded. The date stays in one piece, so a narrow column wraps before it, not inside it.
 */
function invoiceStatusNote(invoice) {
  if (invoice.paidAt) {
    return h('span', { class: 'name-cell__secondary' }, 'Paid ', oneLine(formatDateTime(invoice.paidAt)));
  }
  if (invoice.lastReminderOn) {
    return h('span', { class: 'name-cell__secondary' }, 'Reminded ', oneLine(formatDate(invoice.lastReminderOn)));
  }
  return invoice.canRemind ? h('span', { class: 'name-cell__secondary' }, 'No reminder sent') : null;
}

/**
 * @param tab              'invoices' | 'transactions' | 'settlements'
 * @param invoiceStatuses  status codes offered in the invoice filter
 * @param events           { onTabChange(tab), onInvoiceFilter({ status, month }), onRemind(invoice), onRemindOverdue(),
 *                           onGenerateInvoices(), onSearchPayments(text), onGeneratePayouts(), onMarkPaid(payout) }
 */
export function createPaymentsView({ tab, invoiceStatuses, events }) {
  const summary = createRegion({ loading: 'cards', label: 'Loading the payment summary' });
  let invoiceFilter = { status: '', month: '' };
  const changeInvoiceFilter = (patch) => {
    invoiceFilter = { ...invoiceFilter, ...patch };
    events.onInvoiceFilter(invoiceFilter);
  };

  const invoices = createListPanel({
    noun: 'invoice',
    actions: [
      button({ label: 'Send overdue notices', size: 'sm', iconName: 'send', onClick: () => events.onRemindOverdue() }),
      button({ label: 'Generate invoices', size: 'sm', variant: 'primary', iconName: 'plus', onClick: () => events.onGenerateInvoices() }),
    ],
    filters: [
      selectFilter({
        label: 'Status',
        options: [{ value: '', label: 'Any status' }, ...invoiceStatuses.map((status) => ({ value: status, label: humanize(status) }))],
        onChange: (value) => changeInvoiceFilter({ status: value }),
      }),
      dateFilter({ label: 'Month', type: 'month', onChange: (value) => changeInvoiceFilter({ month: value }) }),
    ],
    emptyAll: { title: 'No invoices to show', message: 'Invoices that match the status and month above are listed here. Use Generate invoices to create the invoices of a month.', iconName: 'payments' },
    table: {
      caption: 'Invoices',
      columns: [
        { key: 'invoiceNo', label: 'Invoice', sortValue: (invoice) => invoice.invoiceNo, render: (invoice) => nameCell(oneLine(invoice.invoiceNo), oneLine(formatMonth(invoice.billingMonth))) },
        { key: 'parentName', label: 'Parent', sortValue: (invoice) => invoice.parentName, render: (invoice) => nameCell(invoice.parentName, invoice.parentPhone) },
        { key: 'students', label: 'For', render: (invoice) => invoice.students || '—' },
        { key: 'amount', label: 'Amount', align: 'right', sortValue: (invoice) => invoice.amount, render: (invoice) => formatMoney(invoice.amount) },
        { key: 'dueDate', label: 'Due', nowrap: true, sortValue: (invoice) => invoice.dueDate, render: (invoice) => formatDate(invoice.dueDate) },
        {
          key: 'status',
          label: 'Status',
          sortValue: (invoice) => invoice.status,
          render: (invoice) => h('div', { class: 'name-cell__text' }, statusChip('invoice', invoice.status), invoiceStatusNote(invoice)),
        },
        {
          key: 'actions',
          label: 'Action',
          align: 'right',
          render: (invoice) =>
            invoice.canRemind
              ? button({ label: 'Remind', size: 'sm', iconName: 'send', ariaLabel: `Send a reminder for invoice ${invoice.invoiceNo} to ${invoice.parentName}`, onClick: () => events.onRemind(invoice) })
              : '—',
        },
      ],
    },
  });

  const payments = createListPanel({
    noun: 'transaction',
    subtitle: 'Every payment attempt made by a parent through the simulated gateway.',
    filters: [searchInput({ label: 'Search transactions', placeholder: 'Search by parent, invoice, receipt or payment method', onInput: (value) => events.onSearchPayments(value) })],
    emptyAll: { title: 'No transactions yet', message: 'When a parent pays an invoice in the app, the attempt appears here, successful or not.', iconName: 'payments' },
    table: {
      caption: 'Payment transactions',
      columns: [
        { key: 'createdAt', label: 'When', nowrap: true, sortValue: (payment) => payment.createdAt, render: (payment) => formatDateTime(payment.createdAt) },
        { key: 'parentName', label: 'Parent', sortValue: (payment) => payment.parentName, render: (payment) => payment.parentName ?? '—' },
        { key: 'invoiceNo', label: 'Invoice', render: (payment) => nameCell(oneLine(payment.invoiceNo), oneLine(formatMonth(payment.billingMonth))) },
        { key: 'amount', label: 'Amount', align: 'right', sortValue: (payment) => payment.amount, render: (payment) => formatMoney(payment.amount) },
        // paidWith: { label, detail } - the method, and what the parent chose within it ("Card ending 4242").
        {
          key: 'method',
          label: 'Method',
          sortValue: (payment) => [payment.paidWith.label, payment.paidWith.detail].filter(Boolean).join(' '),
          render: (payment) => nameCell(oneLine(payment.paidWith.label), payment.paidWith.detail ? oneLine(payment.paidWith.detail) : null),
        },
        { key: 'status', label: 'Result', sortValue: (payment) => payment.status, render: (payment) => statusChip('payment', payment.status) },
        { key: 'receiptNo', label: 'Receipt or reason', render: (payment) => (payment.status === 'SUCCESS' ? oneLine(payment.receiptNo) ?? '—' : payment.failureReason ?? '—') },
      ],
    },
  });

  const commissionNote = h('p', { class: 'muted card__note' });
  const payouts = createListPanel({
    noun: 'settlement',
    subtitle: 'What NovaSys owes each driver for a month: paid invoices minus the service fee.',
    actions: button({ label: 'Generate settlements', size: 'sm', variant: 'primary', iconName: 'plus', onClick: () => events.onGeneratePayouts() }),
    emptyAll: { title: 'No settlements yet', message: 'Use Generate settlements to calculate what each driver is owed for a month from the invoices parents have paid.', iconName: 'payments' },
    table: {
      caption: 'Driver settlements',
      columns: [
        { key: 'driverName', label: 'Driver', sortValue: (payout) => payout.driverName, render: (payout) => nameCell(payout.driverName, [payout.bankName, payout.bankAccountNo].filter(Boolean).join(' · ') || 'No bank details') },
        { key: 'payoutMonth', label: 'Month', nowrap: true, sortValue: (payout) => payout.payoutMonth, render: (payout) => formatMonth(payout.payoutMonth) },
        { key: 'grossAmount', label: 'Collected', align: 'right', render: (payout) => formatMoney(payout.grossAmount) },
        { key: 'commission', label: 'Service fee', align: 'right', render: (payout) => formatMoney(payout.commission) },
        { key: 'netAmount', label: 'To pay', align: 'right', sortValue: (payout) => payout.netAmount, render: (payout) => formatMoney(payout.netAmount) },
        {
          key: 'status',
          label: 'Status',
          sortValue: (payout) => payout.status,
          render: (payout) =>
            h('div', { class: 'name-cell__text' }, statusChip('payout', payout.status), payout.paidAt ? h('span', { class: 'name-cell__secondary' }, formatDateTime(payout.paidAt), payout.reference ? [' · ', oneLine(payout.reference)] : null) : null),
        },
        {
          key: 'actions',
          label: 'Action',
          align: 'right',
          render: (payout) =>
            payout.status === 'SCHEDULED'
              ? button({ label: 'Mark as paid', size: 'sm', variant: 'primary', ariaLabel: `Mark the ${formatMonth(payout.payoutMonth)} settlement of ${payout.driverName} as paid`, onClick: () => events.onMarkPaid(payout) })
              : '—',
        },
      ],
    },
  });

  const tabs = createTabs({
    label: 'Payments',
    selected: tab,
    onSelect: (id) => events.onTabChange(id),
    tabs: [
      { id: 'invoices', label: 'Invoices', panel: invoices.el },
      { id: 'transactions', label: 'Transactions', panel: payments.el },
      { id: 'settlements', label: 'Driver settlements', panel: h('div', null, payouts.el, commissionNote) },
    ],
  });

  return {
    el: h(
      'div',
      { class: 'page__content' },
      pageHeader({ title: 'Payments', subtitle: 'Invoices to parents, payment transactions and settlements to drivers' }),
      banner({ tone: 'info', iconName: 'info', title: 'Demo mode: payments are simulated', message: 'No real money moves. Card payments are accepted or declined by a simulated gateway, and settlements are marked as paid by hand.' }),
      summary.el,
      tabs.el,
    ),
    regions: { summary, invoices: invoices.region, payments: payments.region, payouts: payouts.region },
    showTab: (id) => tabs.show(id),

    /** figures: BillingSummaryDto with `collectedPercent` (0 to 100). */
    showSummary(figures) {
      const month = formatMonth(figures.month);
      summary.show(
        h(
          'div',
          { class: 'stats stats--4' },
          statCard({ label: `Billed for ${month}`, value: formatMoney(figures.billed), detail: 'Invoices of the month, cancelled ones left out', iconName: 'file' }),
          statCard({ label: `Collected for ${month}`, value: formatMoney(figures.collected), detail: `${figures.collectedPercent}% of the amount billed`, iconName: 'check', tone: 'success' }),
          statCard({ label: 'Outstanding, all months', value: formatMoney(figures.outstanding), detail: plural(figures.unpaidCount, 'unpaid invoice'), iconName: 'clock' }),
          statCard({ label: 'Overdue, all months', value: formatMoney(figures.overdue), detail: plural(figures.overdueCount, 'overdue invoice'), iconName: 'alert', tone: figures.overdueCount > 0 ? 'danger' : 'default' }),
        ),
      );
    },

    /** rows: InvoiceDto[] with `students` (names) and `canRemind`. */
    showInvoices: (rows) => invoices.showRows(rows),
    showPayments: (rows, total) => payments.showRows(rows, total),

    /** commissionPercent: the service fee as a percentage, or null when it is not known. */
    showPayouts(rows, { commissionPercent = null } = {}) {
      payouts.showRows(rows);
      commissionNote.textContent =
        commissionPercent === null
          ? 'The service fee is the share NovaSys keeps from each paid invoice.'
          : `The service fee is ${commissionPercent}% of each paid invoice. Generating again updates settlements that are not paid yet.`;
    },
  };
}

/**
 * Dialog that asks for a month before invoices or settlements are generated.
 * @param isValidMonth  (value) => boolean, the YYYY-MM rule (owned by BillingModel)
 */
export function openMonthDialog({ title, message, confirmLabel, month, isValidMonth, onConfirm }) {
  return confirmDialog({
    title,
    message,
    confirmLabel,
    fields: [
      {
        name: 'month',
        label: 'Month',
        type: 'month',
        required: true,
        requiredMessage: 'Choose a month',
        value: month,
        placeholder: 'YYYY-MM',
        hint: 'Format: year and month, for example 2026-11.',
        validate: (value) => (isValidMonth(value) ? null : 'Enter the month as YYYY-MM, for example 2026-11'),
      },
    ],
    onConfirm,
  });
}

export function openRemindOverdueDialog({ overdueCount, onConfirm }) {
  return confirmDialog({
    title: 'Send overdue notices to all?',
    confirmLabel: 'Send notices',
    message:
      overdueCount > 0
        ? `An overdue payment reminder is sent to the parent of each overdue invoice: ${plural(overdueCount, 'invoice')} at the moment.`
        : 'An overdue payment reminder is sent to the parent of each overdue invoice. There are no overdue invoices at the moment, so nobody will be notified.',
    onConfirm,
  });
}

export function openMarkPaidDialog({ payout, onConfirm }) {
  return confirmDialog({
    title: `Mark the settlement of ${payout.driverName} as paid?`,
    confirmLabel: 'Mark as paid',
    message: [
      h('p', null, `This records that ${formatMoney(payout.netAmount)} for ${formatMonth(payout.payoutMonth)} was transferred to ${payout.driverName}${payout.bankName ? ` (${[payout.bankName, payout.bankAccountNo].filter(Boolean).join(' · ')})` : ''}. The driver is told the money has been transferred, and this cannot be undone here.`),
      h('p', { class: 'muted' }, 'Demo mode: NovaSys does not make the bank transfer itself.'),
    ],
    onConfirm,
  });
}
