// Live trips page controller: the live map, SOS alerts, today's trips, trip history.

import { SettingsModel } from '../models/SettingsModel.js';
import { SosModel, applySosEvent, sosTypeLabel } from '../models/SosModel.js';
import {
  DEFAULT_STALE_SECONDS,
  TRIP_STATUSES,
  TripModel,
  applyAttendance,
  applyLiveEvent,
  attendanceSummary,
  defaultHistoryRange,
  locationState,
  recordedTrack,
  tripPlan,
  tripRangeProblem,
} from '../models/TripModel.js';
import { createLiveTripsView } from '../views/pages/LiveTripsView.js';
import { openTripDrawer } from '../views/pages/TripDrawerView.js';
import { BaseController } from './BaseController.js';

const TABS = ['live', 'today', 'history'];
const STALE_TICK_MS = 10_000; // how often "updated n min ago" and the stale flags are recalculated
const POLL_MS = 20_000; // refresh interval while the WebSocket is not connected

export class LiveTripsController extends BaseController {
  start() {
    this.trips = [];
    this.alerts = [];
    this.liveLoaded = false;
    this.alertsLoaded = false;
    this.loadedTabs = new Set();
    this.selectedId = null;
    this.selectedDetail = null;
    this.selectedLocationState = null;
    this.staleSeconds = DEFAULT_STALE_SECONDS;
    this.roadDirections = true; // false when the server is set up without road directions
    this.historyFilter = defaultHistoryRange();

    this.view = createLiveTripsView({
      tab: this.currentTab(),
      historyFilter: this.historyFilter,
      tripStatuses: TRIP_STATUSES,
      events: {
        onTabChange: (tab) => this.goTo({ tab }),
        onSelectTrip: (id) => this.selectTrip(id),
        onOpenTrip: (id) => this.goTo({ trip: id }),
        onAcknowledge: (alert) => this.acknowledge(alert),
        onResolve: (alert) => this.resolve(alert),
        onHistoryFilter: (filter) => this.changeHistoryFilter(filter),
        onRefresh: () => this.refresh(),
      },
    });
    this.mount(this.view);
    this.onDispose(() => this.view.destroy());

    this.settingsLoaded = this.loadSettings();
    this.loadAlerts();
    this.loadLive({ fit: true });
    this.view.showNoSelection(false);
    this.followAddress();

    this.subscribe('/topic/admin/live', (event) => this.onLiveEvent(event));
    this.onReconnect(() => this.refresh({ quiet: true }));
    this.every(STALE_TICK_MS, () => this.renderLive());
    this.every(POLL_MS, () => {
      if (!this.realtime.isLive()) {
        this.refresh({ quiet: true });
      }
    });
  }

  // ---- address: #/live?tab=history&trip=12

  onRouteChange({ query }) {
    this.query = query;
    this.followAddress();
  }

  currentTab() {
    return TABS.includes(this.query.tab) ? this.query.tab : 'live';
  }

  goTo(change) {
    const next = { tab: this.currentTab(), trip: this.query.trip, ...change };
    this.router.navigate('/live', { query: { tab: next.tab === 'live' ? null : next.tab, trip: next.trip } });
  }

  followAddress() {
    const tab = this.currentTab();
    this.view.showTab(tab);
    if (tab !== 'live' && !this.loadedTabs.has(tab)) {
      this.loadedTabs.add(tab);
      this.loadTab(tab);
    }
    this.followDetail(this.query.trip, () => this.goTo({ trip: null }), (id, onClose) => this.openTrip(id, onClose));
  }

  // ---- loading

  async loadSettings() {
    try {
      const settings = await SettingsModel.get();
      this.staleSeconds = settings.staleLocationSeconds;
      this.roadDirections = settings.roadDirections;
      this.renderLive();
    } catch (error) {
      // Not essential: the default limit (the backend's own default) stays in use.
      this.sessionEnded(error);
    }
  }

  /**
   * One trip with its roster and stops. It waits for the settings as well (which never fail
   * the page): they say why a plan without road paths has none.
   */
  async loadTrip(id) {
    const [detail] = await Promise.all([TripModel.get(id), this.settingsLoaded]);
    return detail;
  }

  // alertsLoaded / liveLoaded say whether the region shows data (true) or its loading or error
  // state (false). Live events only redraw a region that shows data.

  loadAlerts({ quiet = false } = {}) {
    if (!quiet) {
      this.alertsLoaded = false;
    }
    return this.load(
      this.view.regions.sos,
      () => SosModel.open(),
      (alerts) => {
        this.alerts = alerts;
        this.alertsLoaded = true;
        this.renderAlerts();
      },
      { quiet },
    );
  }

  loadLive({ quiet = false, fit = false } = {}) {
    if (!quiet) {
      this.liveLoaded = false;
    }
    return this.load(
      this.view.regions.liveList,
      () => TripModel.live(),
      (trips) => {
        this.trips = trips;
        this.liveLoaded = true;
        this.dropSelectionIfEnded();
        this.renderLive();
        if (fit) {
          this.view.fitMap();
        }
      },
      { quiet },
    );
  }

  loadTab(tab, { quiet = false } = {}) {
    return tab === 'today' ? this.loadToday({ quiet }) : this.loadHistory({ quiet });
  }

  loadToday({ quiet = false } = {}) {
    return this.load(this.view.regions.today, () => TripModel.list(), (trips) => this.view.showToday(trips.map((trip) => this.shapeTrip(trip))), { quiet });
  }

  /**
   * The date range is checked here first, so an obviously wrong one costs no request. The server
   * checks it too and answers 400 with a message; load() shows that message in place of the table.
   */
  loadHistory({ quiet = false } = {}) {
    const { from, to, status } = this.historyFilter;
    const problem = tripRangeProblem(from, to);
    this.view.showHistoryProblem(problem);
    if (problem) {
      return Promise.resolve(false);
    }
    return this.load(this.view.regions.history, () => TripModel.list({ from, to, status }), (trips) => this.view.showHistory(trips.map((trip) => this.shapeTrip(trip))), { quiet });
  }

  changeHistoryFilter(filter) {
    this.historyFilter = filter;
    this.loadHistory();
  }

  /** Reloads everything on screen. Used by the Refresh button, after a reconnect and while polling. */
  refresh({ quiet = false } = {}) {
    const tasks = [this.loadAlerts({ quiet }), this.loadLive({ quiet })];
    for (const tab of this.loadedTabs) {
      tasks.push(this.loadTab(tab, { quiet }));
    }
    if (this.selectedId !== null) {
      tasks.push(this.loadSelected({ quiet: true }));
    }
    return Promise.all(tasks);
  }

  // ---- shaping for the view

  shapeTrip(trip, now = Date.now()) {
    return { ...trip, location: locationState(trip, now, this.staleSeconds), summary: attendanceSummary(trip) };
  }

  shapeAlert(alert) {
    return alert ? { ...alert, typeLabel: sosTypeLabel(alert.sosType) } : null;
  }

  // ---- rendering

  renderAlerts() {
    this.view.showAlerts(this.alerts.map((alert) => this.shapeAlert(alert)));
  }

  renderLive() {
    if (!this.liveLoaded) {
      return; // the list is showing its loading or error state
    }
    const now = Date.now();
    this.view.showLiveTrips(this.trips.map((trip) => this.shapeTrip(trip, now)), { selectedId: this.selectedId, now });
    if (this.selectedId === null) {
      this.view.showNoSelection(this.trips.length > 0);
      return;
    }
    // The panel of the selected trip is only rebuilt when its position turns stale or live again.
    const selected = this.trips.find((trip) => trip.id === this.selectedId);
    const state = selected ? locationState(selected, now, this.staleSeconds).state : null;
    if (this.selectedDetail && state !== this.selectedLocationState) {
      this.renderSelected();
    }
  }

  renderSelected({ fit = false } = {}) {
    const detail = this.selectedDetail;
    if (!detail) {
      return;
    }
    // Prefer the live copy of the trip: it carries the newest position.
    const live = this.trips.find((trip) => trip.id === detail.trip.id) ?? detail.trip;
    const trip = this.shapeTrip(live);
    this.selectedLocationState = trip.location.state;
    this.view.showSelectedTrip({ ...detail, trip, plan: tripPlan({ ...detail, trip }), roadDirections: this.roadDirections }, { fit });
  }

  // ---- the selected running trip

  selectTrip(id) {
    this.selectedId = this.selectedId === id ? null : id;
    this.selectedDetail = null;
    this.selectedLocationState = null;
    this.renderLive();
    if (this.selectedId !== null) {
      this.loadSelected({ fit: true });
    }
  }

  loadSelected({ quiet = false, fit = false } = {}) {
    const id = this.selectedId;
    return this.load(
      this.view.regions.selected,
      () => this.loadTrip(id),
      (detail) => {
        if (this.selectedId !== id) {
          return;
        }
        this.selectedDetail = detail;
        this.renderSelected({ fit });
      },
      { quiet },
    );
  }

  /**
   * Reads the selected trip again shortly: which stops are done, and so which stop is next, is
   * decided by the server from the attendance of every student at the stop.
   */
  reloadSelectedSoon() {
    this.soon('selected', () => {
      if (this.selectedId !== null) {
        this.loadSelected({ quiet: true });
      }
    });
  }

  dropSelectionIfEnded() {
    if (this.selectedId !== null && !this.trips.some((trip) => trip.id === this.selectedId)) {
      this.selectedId = null;
      this.selectedDetail = null;
      this.selectedLocationState = null;
    }
  }

  // ---- the trip record drawer

  openTrip(id, onClose) {
    const drawer = openTripDrawer({ onClose });
    this.load(
      drawer.regions.trip,
      () => this.loadTrip(id),
      (detail) => drawer.showTrip({ ...detail, trip: this.shapeTrip(detail.trip), activeSos: this.shapeAlert(detail.activeSos), plan: tripPlan(detail), roadDirections: this.roadDirections }),
    );
    this.load(drawer.regions.path, () => TripModel.path(id), (points) => drawer.showPath(recordedTrack(points)));
    this.load(drawer.regions.events, () => TripModel.geofenceEvents(id), (events) => drawer.showGeofenceEvents(events));
    return drawer;
  }

  // ---- live events from /topic/admin/live

  onLiveEvent(event) {
    switch (event.type) {
      case 'LOCATION': {
        const known = this.trips.some((trip) => trip.id === event.tripId);
        this.trips = applyLiveEvent(this.trips, event);
        if (known) {
          this.renderLive();
        } else {
          // A position for a trip that is not in the list: the list is out of date.
          this.soon('live', () => this.loadLive({ quiet: true }));
        }
        break;
      }
      case 'TRIP_STATUS': {
        const ended = this.trips.find((trip) => trip.id === event.tripId && event.payload?.status !== 'IN_PROGRESS');
        this.trips = applyLiveEvent(this.trips, event);
        if (ended && ended.id === this.selectedId) {
          this.toast.info(`The ${ended.tripType === 'MORNING' ? 'morning' : 'afternoon'} trip of ${ended.driverName} has ended.`);
        }
        this.dropSelectionIfEnded();
        this.renderLive();
        this.soon('lists', () => this.loadedTabs.forEach((tab) => this.loadTab(tab, { quiet: true })));
        break;
      }
      case 'ATTENDANCE':
        if (event.tripId === this.selectedId && this.selectedDetail && event.payload) {
          // The roster changes at once; the stops (done, next) follow from the server a moment later.
          this.selectedDetail = { ...this.selectedDetail, roster: applyAttendance(this.selectedDetail.roster, event.payload) };
          this.renderSelected();
          this.reloadSelectedSoon();
        }
        // The counts on the trip cards come from the server.
        this.soon('live', () => this.loadLive({ quiet: true }));
        break;
      case 'ROSTER_CHANGED':
        if (event.tripId === this.selectedId) {
          this.loadSelected({ quiet: true });
        }
        this.soon('live', () => this.loadLive({ quiet: true }));
        break;
      case 'SOS_RAISED':
      case 'SOS_UPDATED':
        if (this.alertsLoaded) {
          this.alerts = applySosEvent(this.alerts, event.payload);
          this.renderAlerts();
        } else {
          this.loadAlerts();
        }
        this.soon('live', () => this.loadLive({ quiet: true }));
        break;
      default:
        break;
    }
  }

  // ---- SOS responses

  acknowledge(alert) {
    return this.perform(() => SosModel.acknowledge(alert.id), {
      success: `Alert from ${alert.driverName} acknowledged.`,
      onSuccess: (updated) => this.applyAlertUpdate(updated),
    });
  }

  resolve(alert) {
    this.view.openResolveDialog(alert, (values, dialog) =>
      this.perform(() => SosModel.resolve(alert.id, values.resolution), {
        form: dialog,
        success: `Alert from ${alert.driverName} resolved.`,
        onSuccess: (updated) => this.applyAlertUpdate(updated),
      }),
    );
  }

  applyAlertUpdate(updated) {
    this.alerts = applySosEvent(this.alerts, updated);
    this.renderAlerts();
    this.refreshBadges();
    this.loadLive({ quiet: true });
  }
}
