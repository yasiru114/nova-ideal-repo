// Payments page controller: summary, invoices, transactions and driver settlements.

import { currentMonthIso, formatMonth, plural } from '../core/format.js';
import { BillingModel, INVOICE_STATUSES, canRemind, collectionPercent, filterPayments, invoiceStudents, isValidMonth, paymentMethod } from '../models/BillingModel.js';
import { SettingsModel } from '../models/SettingsModel.js';
import { createPaymentsView, openMarkPaidDialog, openMonthDialog, openRemindOverdueDialog } from '../views/pages/PaymentsView.js';
import { BaseController } from './BaseController.js';

const TABS = ['invoices', 'transactions', 'settlements'];

export class PaymentsController extends BaseController {
  start() {
    this.invoiceFilter = { status: '', month: '' };
    this.summary = null;
    this.payments = [];
    this.paymentSearch = '';
    this.payouts = [];
    this.commissionPercent = null;
    this.loadedTabs = new Set();

    this.view = createPaymentsView({
      tab: this.currentTab(),
      invoiceStatuses: INVOICE_STATUSES,
      events: {
        onTabChange: (tab) => this.router.navigate('/payments', { query: { tab: tab === 'invoices' ? null : tab } }),
        onInvoiceFilter: (filter) => {
          this.invoiceFilter = filter;
          this.loadInvoices();
          this.loadSummary();
        },
        onRemind: (invoice) => this.remind(invoice),
        onRemindOverdue: () => this.remindOverdue(),
        onGenerateInvoices: () => this.generateInvoices(),
        onSearchPayments: (text) => {
          this.paymentSearch = text;
          this.renderPayments();
        },
        onGeneratePayouts: () => this.generatePayouts(),
        onMarkPaid: (payout) => this.markPaid(payout),
      },
    });
    this.mount(this.view);
    this.loadSummary();
    this.loadSettings();
    this.followAddress();
  }

  onRouteChange({ query }) {
    this.query = query;
    this.followAddress();
  }

  currentTab() {
    return TABS.includes(this.query.tab) ? this.query.tab : 'invoices';
  }

  followAddress() {
    const tab = this.currentTab();
    this.view.showTab(tab);
    if (!this.loadedTabs.has(tab)) {
      this.loadedTabs.add(tab);
      this.loadTab(tab);
    }
  }

  loadTab(tab, options) {
    if (tab === 'transactions') {
      return this.loadPayments(options);
    }
    return tab === 'settlements' ? this.loadPayouts(options) : this.loadInvoices(options);
  }

  // ---- loading

  /** The summary follows the month chosen in the invoice filter, or the current month. */
  loadSummary({ quiet = false } = {}) {
    return this.load(
      this.view.regions.summary,
      () => BillingModel.summary(this.invoiceFilter.month || currentMonthIso()),
      (summary) => {
        this.summary = summary;
        this.view.showSummary({ ...summary, collectedPercent: collectionPercent(summary) });
      },
      { quiet },
    );
  }

  /** The service fee rate is only used for an explanatory sentence, so a failure is not shown. */
  async loadSettings() {
    try {
      const settings = await SettingsModel.get();
      this.commissionPercent = Math.round(settings.commissionRate * 1000) / 10;
      this.renderPayouts();
    } catch (error) {
      this.sessionEnded(error);
    }
  }

  loadInvoices({ quiet = false } = {}) {
    return this.load(
      this.view.regions.invoices,
      () => BillingModel.invoices(this.invoiceFilter),
      (invoices) => this.view.showInvoices(invoices.map((invoice) => ({ ...invoice, students: invoiceStudents(invoice), canRemind: canRemind(invoice) }))),
      { quiet },
    );
  }

  loadPayments({ quiet = false } = {}) {
    return this.load(
      this.view.regions.payments,
      () => BillingModel.payments(),
      (payments) => {
        this.payments = payments;
        this.renderPayments();
      },
      { quiet },
    );
  }

  loadPayouts({ quiet = false } = {}) {
    return this.load(
      this.view.regions.payouts,
      () => BillingModel.payouts(),
      (payouts) => {
        this.payouts = payouts;
        this.renderPayouts();
      },
      { quiet },
    );
  }

  renderPayments() {
    if (this.isReady(this.view.regions.payments)) {
      const shown = filterPayments(this.payments, this.paymentSearch).map((payment) => ({ ...payment, paidWith: paymentMethod(payment) }));
      this.view.showPayments(shown, this.payments.length);
    }
  }

  renderPayouts() {
    if (this.isReady(this.view.regions.payouts)) {
      this.view.showPayouts(this.payouts, { commissionPercent: this.commissionPercent });
    }
  }

  /** After invoices changed: the table and the summary cards. */
  reloadInvoices() {
    this.loadInvoices({ quiet: true });
    this.loadSummary({ quiet: true });
  }

  // ---- actions

  remind(invoice) {
    return this.perform(() => BillingModel.remind(invoice.id), {
      success: `Reminder sent to ${invoice.parentName} for invoice ${invoice.invoiceNo}.`,
      onSuccess: () => this.reloadInvoices(),
      onConflict: () => this.reloadInvoices(),
    });
  }

  remindOverdue() {
    openRemindOverdueDialog({
      overdueCount: this.summary?.overdueCount ?? 0,
      onConfirm: (values, dialog) =>
        this.perform(() => BillingModel.remindOverdue(), {
          form: dialog,
          success: (result) => (result.count > 0 ? `Overdue notices sent for ${plural(result.count, 'invoice')}.` : 'There were no overdue invoices, so no notices were sent.'),
          onSuccess: () => this.reloadInvoices(),
        }),
    });
  }

  generateInvoices() {
    openMonthDialog({
      title: 'Generate invoices',
      confirmLabel: 'Generate invoices',
      message: 'Creates the invoices of the chosen month for every active assignment that is not billed yet. Each parent who is billed is notified that the invoice is ready.',
      month: this.invoiceFilter.month || currentMonthIso(),
      isValidMonth,
      onConfirm: (values, dialog) =>
        this.perform(() => BillingModel.generateInvoices(values.month), {
          form: dialog,
          success: (result) => (result.count > 0 ? `${plural(result.count, 'fee line')} billed for ${formatMonth(values.month)}.` : `Nothing new to bill for ${formatMonth(values.month)}: every active assignment already has its invoice.`),
          onSuccess: () => this.reloadInvoices(),
        }),
    });
  }

  generatePayouts() {
    openMonthDialog({
      title: 'Generate driver settlements',
      confirmLabel: 'Generate settlements',
      message: 'Calculates what each driver is owed for the chosen month from the invoices parents have paid, minus the service fee. Settlements that are already paid are left as they are.',
      month: currentMonthIso(),
      isValidMonth,
      onConfirm: (values, dialog) =>
        this.perform(() => BillingModel.generatePayouts(values.month), {
          form: dialog,
          success: (result) => (result.count > 0 ? `${plural(result.count, 'settlement')} calculated for ${formatMonth(values.month)}.` : `No settlements for ${formatMonth(values.month)}: no paid invoices were found, or all are already settled.`),
          onSuccess: () => this.loadPayouts({ quiet: true }),
        }),
    });
  }

  markPaid(payout) {
    openMarkPaidDialog({
      payout,
      onConfirm: (values, dialog) =>
        this.perform(() => BillingModel.markPayoutPaid(payout.id), {
          form: dialog,
          success: (paid) => `Settlement of ${payout.driverName} marked as paid${paid.reference ? ` (reference ${paid.reference})` : ''}.`,
          onSuccess: () => this.loadPayouts({ quiet: true }),
          onConflict: () => this.loadPayouts({ quiet: true }),
        }),
    });
  }
}
