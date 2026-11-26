// Parent invoices, payment transactions and driver settlements.
// Payments are simulated by the backend (demo mode); no real money moves.

import { apiPath, http } from '../core/http.js';

export const INVOICE_STATUSES = ['UNPAID', 'OVERDUE', 'PAID', 'CANCELLED'];

/** Only unpaid or overdue invoices can receive a reminder (server rule). */
export function canRemind(invoice) {
  return invoice.status === 'UNPAID' || invoice.status === 'OVERDUE';
}

/** "Sanuli Perera, Kavin Perera" - the students an invoice covers. */
export function invoiceStudents(invoice) {
  const names = (invoice.lines ?? []).map((line) => line.studentName).filter(Boolean);
  return [...new Set(names)].join(', ');
}

/** Share of the month's billed amount that has been collected, from 0 to 100. */
export function collectionPercent(summary) {
  const billed = Number(summary?.billed) || 0;
  const collected = Number(summary?.collected) || 0;
  if (billed <= 0) {
    return 0;
  }
  return Math.min(100, Math.round((collected / billed) * 100));
}

const PAYMENT_METHODS = { CARD: 'Card', ONLINE_BANKING: 'Online banking', MOBILE_WALLET: 'Mobile wallet' };

/**
 * How a payment was made: { label, detail }.
 * label is the method ("Online banking"); detail is what the parent chose within it, as the
 * server words it for the receipt ("Card ending 4242", a bank name or a wallet name), or null.
 */
export function paymentMethod(payment) {
  return {
    label: PAYMENT_METHODS[payment.method] ?? payment.method ?? null,
    detail: payment.methodDetail ?? null,
  };
}

/** Free-text search over payment transactions: parent, invoice number, receipt number, how it was paid. */
export function filterPayments(payments, search = '') {
  const needle = search.trim().toLowerCase();
  if (!needle) {
    return payments;
  }
  return payments.filter((payment) => {
    const method = paymentMethod(payment);
    return [payment.parentName, payment.invoiceNo, payment.receiptNo, method.label, method.detail].filter(Boolean).join(' ').toLowerCase().includes(needle);
  });
}

/** True for a month in the form YYYY-MM. */
export function isValidMonth(value) {
  return /^\d{4}-(0[1-9]|1[0-2])$/.test(String(value ?? ''));
}

export const BillingModel = {
  /** { month, billed, collected, outstanding, overdue, overdueCount, unpaidCount } */
  summary(month) {
    return http.get('/api/admin/billing/summary', { query: { month } });
  },

  invoices({ status, month } = {}) {
    return http.get('/api/admin/invoices', { query: { status, month } });
  },

  remind(invoiceId) {
    return http.post(apiPath`/api/admin/invoices/${invoiceId}/remind`);
  },

  /** Sends an overdue notice for every overdue invoice. Returns { count }. */
  remindOverdue() {
    return http.post('/api/admin/invoices/remind-overdue');
  },

  /** Creates the month's invoices for every active assignment. Returns { count }. */
  generateInvoices(month) {
    return http.post('/api/admin/invoices/generate', undefined, { query: { month } });
  },

  /** Payment attempts made by parents (simulated gateway). */
  payments() {
    return http.get('/api/admin/payments');
  },

  /** Driver settlements, newest month first. */
  payouts() {
    return http.get('/api/admin/payouts');
  },

  /** Creates or refreshes the month's settlement for each driver from paid invoices. Returns { count }. */
  generatePayouts(month) {
    return http.post('/api/admin/payouts/generate', undefined, { query: { month } });
  },

  markPayoutPaid(payoutId) {
    return http.post(apiPath`/api/admin/payouts/${payoutId}/pay`);
  },
};
