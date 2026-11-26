// Overview figures for the dashboard and the badges in the sidebar.

import { http } from '../core/http.js';

// The server names a destination for each "needs attention" item; this maps it to a page of the console.
const ATTENTION_PATHS = {
  live: '/live',
  verification: '/verification',
  payments: '/payments',
  support: '/support',
  drivers: '/drivers',
};

function number(value) {
  return Number.isFinite(Number(value)) ? Number(value) : 0;
}

/** Turns the DashboardDto into the shape the overview page and the sidebar use. */
export function shapeDashboard(dto) {
  const source = dto ?? {};
  return {
    people: {
      parents: number(source.parents),
      students: number(source.students),
      drivers: number(source.drivers),
      driversApproved: number(source.driversApproved),
      suspendedDrivers: number(source.suspendedDrivers),
      vehicles: number(source.vehicles),
      activeAssignments: number(source.activeAssignments),
    },
    trips: {
      today: number(source.tripsToday),
      inProgress: number(source.tripsInProgress),
      completedToday: number(source.tripsCompletedToday),
      studentsOnBoard: number(source.studentsOnBoard),
      absentToday: number(source.absentToday),
    },
    money: {
      collectedThisMonth: number(source.collectedThisMonth),
      outstanding: number(source.outstanding),
      overdueInvoices: number(source.overdueInvoices),
    },
    badges: {
      activeSos: number(source.activeSos),
      pendingVerifications: number(source.pendingVerifications),
      openTickets: number(source.openTickets),
    },
    week: (source.tripsLast7Days ?? []).map((day) => ({
      date: day.date,
      completed: number(day.completed),
      total: number(day.total),
    })),
    attention: (source.attention ?? []).map((item) => ({
      kind: item.kind ?? 'INFO',
      title: item.title ?? '',
      detail: item.detail ?? '',
      path: ATTENTION_PATHS[item.link] ?? null,
    })),
  };
}

export const DashboardModel = {
  async load() {
    return shapeDashboard(await http.get('/api/admin/dashboard'));
  },
};
