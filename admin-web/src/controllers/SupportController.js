// Support desk controller: tickets (complaints and service requests) and ratings.

import { SupportModel, TICKET_KIND_OPTIONS, TICKET_STATUS_LABELS, TICKET_STATUS_OPTIONS, filterTickets, ratingsByDriver, responseRequired } from '../models/SupportModel.js';
import { createSupportView, openTicketDrawer } from '../views/pages/SupportView.js';
import { BaseController } from './BaseController.js';

const TABS = ['tickets', 'ratings'];

export class SupportController extends BaseController {
  start() {
    this.tickets = [];
    this.filter = { status: '', kind: '' };
    this.search = '';
    this.loadedTabs = new Set();

    this.view = createSupportView({
      tab: this.currentTab(),
      statusOptions: TICKET_STATUS_OPTIONS,
      kindOptions: TICKET_KIND_OPTIONS,
      events: {
        onTabChange: (tab) => this.router.navigate('/support', { query: { tab: tab === 'tickets' ? null : tab } }),
        onTicketFilter: (filter) => {
          this.filter = filter;
          this.loadTickets();
        },
        onSearchTickets: (text) => {
          this.search = text;
          this.renderTickets();
        },
        onOpenTicket: (ticket) => this.router.navigate(`/support/${encodeURIComponent(ticket.ref)}`),
      },
    });
    this.mount(this.view);
    this.followAddress();
  }

  /** "#/support?tab=ratings" shows the ratings; "#/support/C-12" opens ticket C-12. */
  onRouteChange({ params, query }) {
    this.params = params;
    this.query = query;
    this.followAddress();
  }

  currentTab() {
    return TABS.includes(this.query.tab) ? this.query.tab : 'tickets';
  }

  followAddress() {
    const tab = this.currentTab();
    this.view.showTab(tab);
    if (!this.loadedTabs.has(tab)) {
      this.loadedTabs.add(tab);
      if (tab === 'tickets') {
        this.loadTickets();
      } else {
        this.loadRatings();
      }
    }
    this.view.setSelectedTicket(this.params.ref ?? null);
    this.followDetail(this.params.ref, () => this.router.navigate('/support'), (ref, onClose) => this.openTicket(ref, onClose));
  }

  loadTickets({ quiet = false } = {}) {
    return this.load(
      this.view.regions.tickets,
      () => SupportModel.tickets(this.filter),
      (tickets) => {
        this.tickets = tickets;
        this.renderTickets();
      },
      { quiet },
    );
  }

  renderTickets() {
    if (this.isReady(this.view.regions.tickets)) {
      this.view.showTickets(filterTickets(this.tickets, this.search), this.tickets.length);
      this.view.setSelectedTicket(this.params.ref ?? null);
    }
  }

  loadRatings() {
    return this.load(this.view.regions.ratings, () => SupportModel.ratings(), (ratings) => this.view.showRatings(ratings, ratingsByDriver(ratings)));
  }

  /**
   * Opens the drawer of the ticket named in the address. A row that is already on the page is
   * shown at once; a ticket reached from a notification or a bookmark is asked from the server,
   * because the list on the page may be filtered or not loaded yet.
   */
  openTicket(ref, onClose) {
    const drawer = openTicketDrawer({
      ref,
      statusOptions: TICKET_STATUS_OPTIONS,
      responseRequired,
      onClose,
      onSubmit: (ticket, values, form) => this.updateTicket(ticket, values, form),
    });
    const listed = this.tickets.find((ticket) => ticket.ref === ref);
    this.load(drawer.region, () => (listed ? Promise.resolve(listed) : SupportModel.ticket(ref)), (ticket) => drawer.showTicket(ticket));
    return drawer;
  }

  /** Saves the status and response. Returns the updated ticket, or null when the server refused. */
  async updateTicket(ticket, values, form) {
    let updated = null;
    await this.perform(
      async () => {
        updated = await SupportModel.updateTicket(ticket, values);
      },
      {
        form,
        success: () => `Ticket ${ticket.ref} is now ${TICKET_STATUS_LABELS[updated.status].toLowerCase()}. The sender has been notified.`,
        onSuccess: () => {
          this.loadTickets({ quiet: true });
          this.refreshBadges();
        },
      },
    );
    return updated;
  }
}
