// Support desk: complaints and service requests (one list of "tickets"), and driver ratings.

import { ApiError, ErrorKind, apiPath, http } from '../core/http.js';

export const TICKET_STATUSES = ['OPEN', 'IN_PROGRESS', 'RESOLVED', 'REJECTED', 'CLOSED'];
export const TICKET_KINDS = ['COMPLAINT', 'SERVICE_REQUEST'];

/**
 * Complaints and service requests are numbered separately, so a ticket is named by its kind and
 * id together: the reference "C-12" is complaint 12 and "S-12" is service request 12.
 */
const REF_PREFIX = { COMPLAINT: 'C', SERVICE_REQUEST: 'S' };

export function ticketRef(kind, id) {
  return `${REF_PREFIX[kind] ?? '?'}-${id}`;
}

/** "S-12" -> 'SERVICE_REQUEST'; null when the text is not a ticket reference. */
export function kindOfTicketRef(ref) {
  const match = /^([CS])-\d+$/.exec(String(ref ?? ''));
  return match ? TICKET_KINDS.find((kind) => REF_PREFIX[kind] === match[1]) : null;
}

export const TICKET_STATUS_LABELS = {
  OPEN: 'Open',
  IN_PROGRESS: 'In progress',
  RESOLVED: 'Resolved',
  REJECTED: 'Declined',
  CLOSED: 'Closed',
};

export const TICKET_KIND_LABELS = {
  COMPLAINT: 'Complaint',
  SERVICE_REQUEST: 'Service request',
};

/** The server refuses to resolve or decline a ticket without a written response. */
export function responseRequired(status) {
  return status === 'RESOLVED' || status === 'REJECTED';
}

export const TICKET_STATUS_OPTIONS = TICKET_STATUSES.map((status) => ({ value: status, label: TICKET_STATUS_LABELS[status] }));
export const TICKET_KIND_OPTIONS = TICKET_KINDS.map((kind) => ({ value: kind, label: TICKET_KIND_LABELS[kind] }));

/** Free-text search over tickets: reference, subject, message, people and student named. */
export function filterTickets(tickets, search = '') {
  const needle = search.trim().toLowerCase();
  if (!needle) {
    return tickets;
  }
  return tickets.filter((ticket) =>
    [ticket.ref, ticket.subject, ticket.message, ticket.submittedByName, ticket.studentName, ticket.againstDriverName, ticket.category]
      .filter(Boolean)
      .join(' ')
      .toLowerCase()
      .includes(needle),
  );
}

/** Average stars and number of ratings per driver, best first. */
export function ratingsByDriver(ratings) {
  const byDriver = new Map();
  for (const rating of ratings) {
    const entry = byDriver.get(rating.driverId) ?? { driverId: rating.driverId, driverName: rating.driverName, count: 0, total: 0 };
    entry.count += 1;
    entry.total += Number(rating.stars) || 0;
    byDriver.set(rating.driverId, entry);
  }
  return [...byDriver.values()]
    .map((entry) => ({ ...entry, average: entry.count ? entry.total / entry.count : 0 }))
    .sort((a, b) => b.average - a.average || String(a.driverName).localeCompare(String(b.driverName)));
}

export const SupportModel = {
  /** Complaints and service requests together, newest first. Both filters are optional. */
  tickets({ status, kind } = {}) {
    return http.get('/api/admin/tickets', { query: { status, kind } });
  },

  /**
   * One ticket by its reference ("C-12"). The API has no address for a single ticket, so the
   * tickets of that kind are listed and searched; a reference that matches none is "not found".
   */
  async ticket(ref) {
    const kind = kindOfTicketRef(ref);
    const tickets = kind ? await SupportModel.tickets({ kind }) : [];
    const found = tickets.find((ticket) => ticket.ref === ref);
    if (!found) {
      throw new ApiError({ kind: ErrorKind.NOT_FOUND, status: 404, message: `Ticket ${ref} could not be found. It may have been removed.` });
    }
    return found;
  },

  /** Sets a ticket's status and, optionally, the response the submitter will read. */
  updateTicket(ticket, { status, response }) {
    return http.put(apiPath`/api/admin/tickets/${ticket.kind}/${ticket.id}`, {
      status,
      response: String(response ?? '').trim() || null,
    });
  },

  ratings() {
    return http.get('/api/admin/ratings');
  },
};
