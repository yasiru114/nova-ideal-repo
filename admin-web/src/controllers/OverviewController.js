// Overview page controller.

import { AuthModel } from '../models/AuthModel.js';
import { DashboardModel } from '../models/DashboardModel.js';
import { DriverModel } from '../models/DriverModel.js';
import { createOverviewView } from '../views/pages/OverviewView.js';
import { BaseController } from './BaseController.js';

const REFRESH_MS = 60_000;
const SOS_EVENTS = new Set(['SOS_RAISED', 'SOS_UPDATED']);
const TRIP_EVENTS = new Set(['TRIP_STATUS', 'ATTENDANCE']);

export class OverviewController extends BaseController {
  start() {
    this.view = createOverviewView({ user: AuthModel.currentUser() });
    this.mount(this.view);

    this.loadDashboard();
    this.loadPendingDrivers();

    // Keep the figures current: on a timer, and at once when an SOS or a trip changes.
    this.every(REFRESH_MS, () => {
      this.loadDashboard({ quiet: true });
      this.loadPendingDrivers({ quiet: true });
    });
    this.subscribe('/topic/admin/live', (event) => {
      if (SOS_EVENTS.has(event.type) || TRIP_EVENTS.has(event.type)) {
        this.soon('dashboard', () => this.loadDashboard({ quiet: true }));
      }
    });
    this.onReconnect(() => this.loadDashboard({ quiet: true }));
  }

  loadDashboard({ quiet = false } = {}) {
    return this.load(this.view.regions.main, () => DashboardModel.load(), (dashboard) => this.view.showDashboard(dashboard), { quiet });
  }

  loadPendingDrivers({ quiet = false } = {}) {
    return this.load(this.view.regions.pending, () => DriverModel.list('UNDER_REVIEW'), (drivers) => this.view.showPendingDrivers(drivers), { quiet });
  }
}
