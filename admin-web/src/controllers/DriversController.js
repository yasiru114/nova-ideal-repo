// Drivers and vehicles page controller.

import { describeAssignment } from '../models/AssignmentModel.js';
import { DRIVER_STATE_FILTERS, DriverModel, VEHICLE_STATUSES, describeDriver, documentSummary, filterDrivers } from '../models/DriverModel.js';
import { createDriversView, openDriverDrawer, openReinstateDialog, openSuspendDialog, openVehicleDialog } from '../views/pages/DriversView.js';
import { BaseController } from './BaseController.js';

export class DriversController extends BaseController {
  start() {
    this.drivers = [];
    this.filters = { search: '', state: '' };
    this.drawer = null;

    this.view = createDriversView({
      stateOptions: DRIVER_STATE_FILTERS,
      events: {
        onFilter: (filters) => {
          this.filters = filters;
          this.render();
        },
        onOpen: (driver) => this.router.navigate(`/drivers/${driver.id}`),
      },
    });
    this.mount(this.view);
    this.loadDrivers();
    this.followAddress();
  }

  onRouteChange({ params }) {
    this.params = params;
    this.followAddress();
  }

  followAddress() {
    this.view.setSelected(this.params.id ?? null);
    this.followDetail(this.params.id, () => this.router.navigate('/drivers'), (id, onClose) => this.openDriver(id, onClose));
  }

  loadDrivers({ quiet = false } = {}) {
    return this.load(
      this.view.region,
      () => DriverModel.list(),
      (drivers) => {
        this.drivers = drivers;
        this.render();
      },
      { quiet },
    );
  }

  render() {
    if (!this.isReady(this.view.region)) {
      return; // the list is loading or showing an error
    }
    this.view.showDrivers(filterDrivers(this.drivers, this.filters).map(describeDriver), this.drivers.length);
    this.view.setSelected(this.params.id ?? null);
  }

  openDriver(id, onClose) {
    this.drawer = openDriverDrawer({
      onClose,
      events: {
        onSuspend: (driver) => this.suspend(driver),
        onReinstate: (driver) => this.reinstate(driver),
        onStandby: (driver, value) => this.setStandby(driver, value),
        onEditVehicle: (driver) => this.editVehicle(driver),
      },
    });
    this.loadDriver(id);
    return this.drawer;
  }

  loadDriver(id, { quiet = false } = {}) {
    const { drawer } = this;
    return this.load(
      drawer.region,
      () => DriverModel.get(id),
      (detail) =>
        drawer.showDriver({
          driver: describeDriver(detail.driver),
          assignments: detail.assignments.map(describeAssignment),
          reviews: detail.reviews,
          documentSummary: documentSummary(detail.documents),
        }),
      { quiet },
    );
  }

  /** Reloads the table and the open drawer after a driver changed. */
  reloadDriver(driverId) {
    this.loadDrivers({ quiet: true });
    if (String(this.detailId) === String(driverId)) {
      this.loadDriver(driverId, { quiet: true });
    }
    this.refreshBadges();
  }

  suspend(driver) {
    openSuspendDialog({
      driver,
      onConfirm: (values, dialog) =>
        this.perform(() => DriverModel.suspend(driver.id, values.reason), {
          form: dialog,
          success: `${driver.fullName} is suspended.`,
          onSuccess: () => this.reloadDriver(driver.id),
          onConflict: () => this.reloadDriver(driver.id),
        }),
    });
  }

  reinstate(driver) {
    openReinstateDialog({
      driver,
      onConfirm: (values, dialog) =>
        this.perform(() => DriverModel.reinstate(driver.id), {
          form: dialog,
          success: `${driver.fullName} is reinstated.`,
          onSuccess: () => this.reloadDriver(driver.id),
          onConflict: () => this.reloadDriver(driver.id),
        }),
    });
  }

  setStandby(driver, value) {
    return this.perform(() => DriverModel.setStandby(driver.id, value), {
      success: value ? `${driver.fullName} is now a standby driver.` : `${driver.fullName} is no longer a standby driver.`,
      onSuccess: () => this.reloadDriver(driver.id),
    });
  }

  editVehicle(driver) {
    openVehicleDialog({
      driver,
      vehicleStatuses: VEHICLE_STATUSES,
      onSubmit: (values, form) =>
        this.perform(() => DriverModel.saveVehicle(driver.id, values), {
          form,
          success: (vehicle) => `Vehicle ${vehicle.registrationNo} saved.`,
          onSuccess: () => this.reloadDriver(driver.id),
        }),
    });
  }
}
