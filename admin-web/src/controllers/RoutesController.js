// Routes and schools page controller.

import {
  RouteModel,
  TRIP_TYPE_OPTIONS,
  describeStops,
  fencesForStops,
  followsPhases,
  groupByDriver,
  isFixedStop,
  moveStop,
  orderedStops,
  replaceRoute,
  routeSummary,
  sameOrder,
  schoolFences,
} from '../models/RouteModel.js';
import { SchoolModel, validateSchool } from '../models/SchoolModel.js';
import { MINUTES_PER_STOP, SettingsModel } from '../models/SettingsModel.js';
import { legLines } from '../models/roadPath.js';
import { createRoutesView, openDiscardOrderDialog, openOptimiseDialog, openSchoolDialog } from '../views/pages/RoutesView.js';
import { BaseController } from './BaseController.js';

const TABS = ['routes', 'schools'];

export class RoutesController extends BaseController {
  start() {
    this.groups = []; // one entry per driver: { driverId, driverName, MORNING, AFTERNOON }
    this.geofences = [];
    this.driverId = null;
    this.tripType = TRIP_TYPE_OPTIONS[0].value;
    this.route = null; // the route on screen
    this.savedStops = []; // its stops as stored on the server
    this.stops = []; // its stops in the order being edited
    this.speedKmh = null; // the average speed behind the estimated times (a server setting)
    this.roadDirections = true; // false when the server is set up without road directions
    this.loadedTabs = new Set();

    this.view = createRoutesView({
      tab: this.currentTab(),
      tripTypes: TRIP_TYPE_OPTIONS,
      events: {
        onTabChange: (tab) => this.router.navigate('/routes', { query: { tab: tab === 'routes' ? null : tab } }),
        onRefresh: () => this.refresh(),
        onSelectDriver: (driverId) => this.changeSelection({ driverId }),
        onSelectTrip: (tripType) => this.changeSelection({ tripType }),
        onMove: (stopId, direction) => this.move(stopId, direction),
        onSaveOrder: () => this.saveOrder(),
        onDiscard: () => {
          this.view.showOrderError(null);
          this.showSelectedRoute();
        },
        onOptimise: () => this.optimise(),
        onAddSchool: () => this.editSchool(null),
        onEditSchool: (school) => this.editSchool(school),
      },
    });
    this.mount(this.view);
    this.onDispose(() => this.view.destroy());
    this.loadSettings();
    this.followAddress();
  }

  /** The settings only add an explanation to the page, so the routes do not wait for them. */
  async loadSettings() {
    try {
      const settings = await SettingsModel.get();
      this.speedKmh = settings.averageSpeedKmh;
      this.roadDirections = settings.roadDirections;
      if (this.route && !this.disposed) {
        this.renderRoute();
      }
    } catch (error) {
      // Not essential: the page then explains the estimated time without naming the speed.
      this.sessionEnded(error);
    }
  }

  // ---- address: #/routes?tab=schools

  onRouteChange({ query }) {
    this.query = query;
    this.followAddress();
  }

  currentTab() {
    return TABS.includes(this.query.tab) ? this.query.tab : 'routes';
  }

  followAddress() {
    const tab = this.currentTab();
    this.view.showTab(tab);
    if (!this.loadedTabs.has(tab)) {
      this.loadedTabs.add(tab);
      this.loadTab(tab);
    }
  }

  loadTab(tab) {
    return tab === 'routes' ? this.loadRoutes() : this.loadSchools();
  }

  refresh() {
    return this.loadTab(this.currentTab());
  }

  // ---- routes

  loadRoutes() {
    return this.load(
      this.view.regions.routes,
      () => Promise.all([RouteModel.list(), RouteModel.geofences()]),
      ([routes, geofences]) => {
        this.groups = groupByDriver(routes);
        this.geofences = geofences;
        this.view.showOrderError(null);
        if (this.groups.length === 0) {
          this.view.showNoRoutes();
          return;
        }
        if (!this.groups.some((group) => String(group.driverId) === String(this.driverId))) {
          this.driverId = this.groups[0].driverId;
        }
        this.view.setDrivers(this.groups, this.driverId);
        this.showSelectedRoute({ fit: true });
      },
    );
  }

  hasChanges() {
    return Boolean(this.route) && !sameOrder(this.stops, this.savedStops);
  }

  /** Another driver or trip was chosen. Unsaved moves are only thrown away after a confirmation. */
  changeSelection(change) {
    const apply = () => {
      this.driverId = change.driverId ?? this.driverId;
      this.tripType = change.tripType ?? this.tripType;
      this.view.showOrderError(null);
      this.showSelectedRoute({ fit: true });
    };
    if (!this.hasChanges()) {
      apply();
      return;
    }
    // Put the pickers back until the administrator decides.
    this.view.setDrivers(this.groups, this.driverId);
    this.renderRoute();
    openDiscardOrderDialog({
      onConfirm: () => {
        apply();
        this.view.setDrivers(this.groups, this.driverId);
        return true;
      },
    });
  }

  /** Shows the selected driver's route for the selected trip in its saved order. */
  showSelectedRoute({ fit = false } = {}) {
    const group = this.groups.find((entry) => String(entry.driverId) === String(this.driverId));
    this.route = group?.[this.tripType] ?? null;
    this.savedStops = orderedStops(this.route);
    this.stops = this.savedStops;
    this.renderRoute({ fit });
  }

  renderRoute({ fit = false, announcement = '' } = {}) {
    const changed = this.hasChanges();
    // The road paths the server sent belong to the saved order. While an order is being edited,
    // and when the server had no road directions, the stops are joined by straight lines.
    const straight = this.route?.roadBased !== true || changed;
    this.view.showRoute({
      tripType: this.tripType,
      route: this.route,
      summary: routeSummary(this.tripType),
      stops: describeStops(this.stops, this.tripType, { withLegs: !changed }),
      lines: legLines(this.stops, { roads: !straight }),
      straight,
      changed,
      mixed: !followsPhases(this.stops, this.tripType),
      roadDirections: this.roadDirections,
      speedKmh: this.speedKmh,
      minutesPerStop: MINUTES_PER_STOP,
      geofences: fencesForStops(this.geofences, this.stops),
      fit,
      announcement,
    });
  }

  /** Moves a stop one place up (direction -1) or down (+1) inside its phase. Nothing is saved yet. */
  move(stopId, direction) {
    const index = this.stops.findIndex((stop) => stop.id === stopId);
    const moved = moveStop(this.stops, index, direction);
    if (moved === this.stops) {
      return;
    }
    const stop = this.stops[index];
    const visits = moved.filter((candidate) => !isFixedStop(candidate));
    this.stops = moved;
    this.view.showOrderError(null);
    this.renderRoute({ announcement: `${stop.name} moved to position ${visits.indexOf(stop) + 1} of ${visits.length}.` });
  }

  /**
   * The route came back from the server after saving or re-optimising. It carries the road
   * paths of its new order, so the map is drawn again from it.
   */
  applySavedRoute(route) {
    this.groups = replaceRoute(this.groups, route);
    this.view.showOrderError(null);
    this.showSelectedRoute({ fit: true });
  }

  saveOrder() {
    const { route, stops } = this;
    return this.perform(() => RouteModel.saveOrder(route.id, stops), {
      // The server explains why an order is not allowed; the message is shown above the stops.
      form: { showError: (error) => this.view.showOrderError(error.message) },
      success: 'Stop order saved.',
      onSuccess: (saved) => this.applySavedRoute(saved),
    });
  }

  optimise() {
    const { route } = this;
    openOptimiseDialog({
      route,
      hasUnsavedChanges: this.hasChanges(),
      onConfirm: (values, dialog) =>
        this.perform(() => RouteModel.optimise(route.id), {
          form: dialog,
          success: 'Route re-optimised.',
          onSuccess: (optimised) => this.applySavedRoute(optimised),
        }),
    });
  }

  // ---- schools

  loadSchools({ quiet = false } = {}) {
    return this.load(
      this.view.regions.schools,
      () => Promise.all([SchoolModel.list(), RouteModel.geofences()]),
      ([schools, geofences]) => this.view.showSchools(schools, schoolFences(geofences)),
      { quiet },
    );
  }

  /** Opens the school form; `school` is null when adding. */
  editSchool(school) {
    openSchoolDialog({
      school,
      validate: validateSchool,
      onSubmit: (values, form) =>
        this.perform(() => (school ? SchoolModel.update(school.id, values) : SchoolModel.create(values)), {
          form,
          success: (saved) => (school ? `${saved.name} saved.` : `${saved.name} added.`),
          onSuccess: () => {
            this.loadSchools({ quiet: true });
            // Routes pass through schools, so they are read again when that tab is next opened.
            if (!this.hasChanges()) {
              this.loadedTabs.delete('routes');
            }
          },
        }),
    });
  }
}
