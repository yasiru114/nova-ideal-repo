// Routes and schools page: each driver's route drawn along the roads with its stops numbered
// in driving order, manual reordering, re-optimising, and the list of schools with add/edit.

import { h, setChildren } from '../../core/dom.js';
import { formatClock, formatDateTime, formatKm, formatMinutes, humanize } from '../../core/format.js';
import { button } from '../components/button.js';
import { confirmDialog } from '../components/confirmDialog.js';
import { openFormDialog } from '../components/formDialog.js';
import { createMapWidget } from '../components/mapWidget.js';
import { mapKey, phasedStops, plannedLineKey, routeDrawing, stopBadge, stopMeta, straightLineNotice } from '../components/routeParts.js';
import { createRegion } from '../components/states.js';
import { chip } from '../components/statusChip.js';
import { createTable } from '../components/table.js';
import { createTabs } from '../components/tabs.js';
import { banner, card, detailList, nameCell, pageHeader, sectionTitle, segmented, selectFilter, setFilterOptions } from '../components/ui.js';

/** "07:30:00" from the API -> "07:30" for a time input ('' when there is none). */
function timeInputValue(value) {
  return /^(\d{2}:\d{2})/.exec(String(value ?? ''))?.[1] ?? '';
}

function fenceCircles(geofences) {
  return geofences.map((fence) => ({
    latitude: fence.latitude,
    longitude: fence.longitude,
    radiusMeters: fence.radiusMeters,
    kind: fence.fenceType,
    label: `${humanize(fence.fenceType)} geofence, ${Math.round(fence.radiusMeters)} m: ${fence.name}`,
  }));
}

/**
 * @param tab        'routes' | 'schools'
 * @param tripTypes  [{ value, label }] for the Morning/Afternoon switch
 * @param events     { onTabChange(tab), onRefresh(), onSelectDriver(driverId), onSelectTrip(tripType),
 *                     onMove(stopId, direction), onSaveOrder(), onDiscard(), onOptimise(), onAddSchool(), onEditSchool(school) }
 */
export function createRoutesView({ tab, tripTypes, events }) {
  const routes = createRegion({ loading: 'detail', label: 'Loading routes' });
  const schools = createRegion({ loading: 'table', label: 'Loading schools' });
  const routeMap = createMapWidget({ label: 'Map of the selected route with geofences', className: 'map--route' });
  const routeKey = h('div', { class: 'map-key-holder' });
  const schoolMap = createMapWidget({ label: 'Map of schools with their geofences', className: 'map--route' });

  // The route picker is built once so that changing it does not lose keyboard focus.
  const driverPicker = selectFilter({ label: 'Driver', options: [{ value: '', label: 'Loading…' }], onChange: (value) => events.onSelectDriver(value) });
  const tripPicker = segmented({ label: 'Trip', options: tripTypes, value: tripTypes[0].value, onChange: (value) => events.onSelectTrip(value) });
  const picker = h('div', { class: 'route-picker', hidden: true }, driverPicker, tripPicker.el);
  const orderError = h('div', { class: 'form__error', role: 'alert', hidden: true });
  const announcer = h('p', { class: 'visually-hidden', role: 'status' });

  const routesPanel = h(
    'div',
    { class: 'split split--map' },
    card({ title: 'Route', subtitle: 'The road the driver follows, stop by stop', className: 'split__list', content: [picker, orderError, routes.el, announcer] }),
    h('div', { class: 'split__detail' }, routeMap.el, routeKey),
  );
  const schoolsPanel = h(
    'div',
    { class: 'split split--map' },
    card({
      title: 'Schools',
      subtitle: 'Schools served by NovaSys, with their bell times',
      className: 'split__list',
      flush: true,
      actions: button({ label: 'Add school', variant: 'primary', size: 'sm', iconName: 'plus', onClick: () => events.onAddSchool() }),
      content: schools.el,
    }),
    h('div', { class: 'split__detail' }, schoolMap.el),
  );

  const tabs = createTabs({
    label: 'Routes and schools',
    selected: tab,
    onSelect: (id) => events.onTabChange(id),
    tabs: [
      { id: 'routes', label: 'Routes', panel: routesPanel },
      { id: 'schools', label: 'Schools', panel: schoolsPanel },
    ],
  });

  function moveButton(stop, direction) {
    const up = direction === 'up';
    return h(
      'button',
      {
        type: 'button',
        class: 'btn btn--ghost btn--icon',
        disabled: !(up ? stop.canMoveUp : stop.canMoveDown),
        dataset: { stopId: stop.id, direction },
        'aria-label': `Move ${stop.name} ${direction}`,
        title: up ? 'Move up' : 'Move down',
        onClick: () => events.onMove(stop.id, up ? -1 : 1),
      },
      up ? '↑' : '↓',
    );
  }

  /** One stop of the route: its number, its name, the drive to it and its two move buttons. */
  function stopRow(stop) {
    return h(
      'li',
      { class: 'stops__item' },
      stopBadge(stop),
      h('div', { class: 'stops__text' }, h('span', { class: 'stops__name' }, stop.name), h('span', { class: 'stops__meta' }, stopMeta(stop))),
      stop.stopType === 'START' ? chip('Fixed', 'neutral') : h('div', { class: 'stops__moves' }, moveButton(stop, 'up'), moveButton(stop, 'down')),
    );
  }

  /** The key under the route map: what the markers and the line stand for. */
  function showRouteKey(tripType, stops, straight) {
    setChildren(
      routeKey,
      mapKey([
        stops.some((stop) => stop.stopType === 'START') ? { sample: 'start', text: 'S', label: 'Start' } : null,
        { sample: 'home', text: '1', label: tripType === 'AFTERNOON' ? 'Home (drop-off)' : 'Home (pickup)' },
        { sample: 'school', text: '2', label: 'School' },
        plannedLineKey(straight),
        { sample: 'fence', label: 'Geofence' },
      ]),
    );
  }

  function clearRouteMap() {
    routeMap.setRoute();
    routeMap.setCircles([]);
    setChildren(routeKey);
  }

  /** Gives focus back to the move button that was used, so several moves can be made in a row. */
  function restoreMoveFocus(previous) {
    if (!previous) {
      return;
    }
    const candidates = Array.from(routes.el.querySelectorAll('[data-stop-id]')).filter((element) => element.dataset.stopId === previous.stopId);
    const same = candidates.find((element) => element.dataset.direction === previous.direction && !element.disabled);
    (same ?? candidates.find((element) => !element.disabled))?.focus();
  }

  return {
    el: h(
      'div',
      { class: 'page__content' },
      pageHeader({
        title: 'Routes and schools',
        subtitle: 'The stop order of every route, geofences, and the schools served',
        actions: button({ label: 'Refresh', iconName: 'refresh', onClick: () => events.onRefresh() }),
      }),
      tabs.el,
    ),
    regions: { routes, schools },

    showTab(id) {
      tabs.show(id);
    },

    /** drivers: [{ driverId, driverName, vehicleRegistrationNo }] that have routes. */
    setDrivers(drivers, selectedId) {
      picker.hidden = drivers.length === 0;
      setFilterOptions(
        driverPicker,
        drivers.map((driver) => ({ value: String(driver.driverId), label: `${driver.driverName}${driver.vehicleRegistrationNo ? ` (${driver.vehicleRegistrationNo})` : ''}` })),
        String(selectedId ?? ''),
      );
    },

    showNoRoutes() {
      picker.hidden = true;
      clearRouteMap();
      routes.showEmpty({ title: 'No routes yet', message: 'A morning and an afternoon route are created for a driver when the first student is assigned to them.', iconName: 'routes' });
    },

    /**
     * Shows one route: its totals, its stops under their phases, and its path on the map.
     *
     * @param route          RouteDto, or null when the driver has no route for this trip
     * @param summary        one sentence about the order of a morning or an afternoon route
     * @param stops          the stops in the order being edited, each with `number`, `phase`,
     *                       `leg`, `canMoveUp` and `canMoveDown`
     * @param lines          the line that leads to each stop, as [latitude, longitude] points
     * @param straight       true when the lines are straight lines between stops, not roads
     * @param changed        true when the order differs from the saved one
     * @param mixed          true when the order does not keep the two phases apart
     * @param roadDirections false when road directions are switched off on the server
     * @param speedKmh       the average speed behind the estimated time, or null when unknown
     * @param minutesPerStop the minutes the estimate adds for every stop
     * @param geofences      GeofenceDto[] belonging to this route's stops
     * @param fit            zoom the map to the route (on selection, not on every move)
     * @param announcement   text for screen readers after a move
     */
    showRoute({ tripType, route, summary, stops, lines, straight, changed, mixed, roadDirections, speedKmh, minutesPerStop, geofences, fit = false, announcement = '' }) {
      tripPicker.setValue(tripType);
      const focused = routes.el.contains(document.activeElement) ? { stopId: document.activeElement.dataset.stopId, direction: document.activeElement.dataset.direction } : null;

      if (!route) {
        clearRouteMap();
        routes.showEmpty({ title: `No ${humanize(tripType).toLowerCase()} route`, message: 'This driver has no students on this trip, so there is no route to show.', iconName: 'routes' });
        return;
      }

      routeMap.setCircles(fenceCircles(geofences));
      routeMap.setRoute(routeDrawing({ stops, lines, straight }));
      if (fit) {
        routeMap.fit();
      }
      showRouteKey(tripType, stops, straight);

      const visits = stops.filter((stop) => stop.stopType !== 'START').length;
      routes.show(
        route.roadBased ? null : straightLineNotice({ roadDirections }),
        h('p', { class: `route-summary route-summary--${String(tripType).toLowerCase()}` }, summary),
        detailList(
          [
            { label: 'Route length', value: `${formatKm(route.totalDistanceKm)} ${route.roadBased ? 'by road' : 'in straight lines'}` },
            { label: 'Estimated time', value: route.estimatedMinutes ? formatMinutes(route.estimatedMinutes) : null },
            { label: 'Order', value: route.manualOrder ? chip('Set manually', 'info') : chip('Optimised', 'success') },
            { label: 'Last updated', value: formatDateTime(route.updatedAt) },
          ],
          { columns: 2 },
        ),
        changed
          ? banner({
              tone: 'warning',
              iconName: 'info',
              title: 'Unsaved order',
              message: 'The map joins the stops with straight lines in the new order. The length and time above are still those of the saved order. Save to get the road path, distances and times of the new order, or discard to go back.',
            })
          : null,
        mixed
          ? banner({
              tone: 'warning',
              iconName: 'alert',
              title: 'Homes and schools are mixed',
              message: 'This order does not keep the two phases apart, so the driver is not led to every home and then to the schools. Re-optimise to put the phases back.',
            })
          : null,
        sectionTitle('Stops in driving order', visits),
        phasedStops(stops, stopRow, { listClass: 'stops stops--editable' }),
        h(
          'div',
          { class: 'route__actions' },
          button({ label: 'Save order', variant: 'primary', iconName: 'check', disabled: !changed, onClick: () => events.onSaveOrder() }),
          button({ label: 'Discard changes', disabled: !changed, onClick: () => events.onDiscard() }),
          button({ label: 'Re-optimise', iconName: 'refresh', onClick: () => events.onOptimise() }),
        ),
        h(
          'p',
          { class: 'muted' },
          'A stop can be moved within its phase only: a home never passes a school, and the start point is fixed. Re-optimise lets the server choose the order with the fewest kilometres again.',
          speedKmh ? ` The estimated time is driving at ${speedKmh} km/h plus ${minutesPerStop} minutes at each stop.` : null,
        ),
      );
      restoreMoveFocus(focused);
      announcer.textContent = announcement;
    },

    /** Shows the server's refusal of an order (or clears it with null). */
    showOrderError(message) {
      orderError.hidden = !message;
      orderError.textContent = message ?? '';
    },

    /** schools: SchoolDto[]; geofences: the school geofences drawn as circles. */
    showSchools(list, geofences) {
      schoolMap.setCircles(fenceCircles(geofences));
      schoolMap.setPoints(list.map((school) => ({ latitude: school.latitude, longitude: school.longitude, kind: 'school', label: school.name })));
      schoolMap.fit();
      schools.show(
        createTable({
          caption: 'Schools',
          rows: list,
          pageSize: 12,
          onRowClick: (school) => schoolMap.focusOn(school.latitude, school.longitude, 16),
          rowLabel: (school) => `Show ${school.name} on the map`,
          empty: { title: 'No schools yet', message: 'Add the schools NovaSys serves. Parents choose their child\'s school from this list.', iconName: 'school' },
          columns: [
            { key: 'name', label: 'School', sortValue: (school) => school.name, render: (school) => nameCell(school.name, school.address) },
            { key: 'morningBell', label: 'Morning bell', nowrap: true, render: (school) => formatClock(school.morningBell) },
            { key: 'afternoonClose', label: 'Afternoon close', nowrap: true, render: (school) => formatClock(school.afternoonClose) },
            {
              key: 'actions',
              label: 'Action',
              align: 'right',
              render: (school) => button({ label: 'Edit', size: 'sm', iconName: 'edit', ariaLabel: `Edit ${school.name}`, onClick: () => events.onEditSchool(school) }),
            },
          ],
        }).el,
      );
    },

    /** Removes both Leaflet maps. Called by the controller when the page is left. */
    destroy() {
      routeMap.destroy();
      schoolMap.destroy();
    },
  };
}

/** Asked before another route is shown while the current order has unsaved changes. */
export function openDiscardOrderDialog({ onConfirm }) {
  return confirmDialog({
    title: 'Discard the unsaved stop order?',
    tone: 'danger',
    confirmLabel: 'Discard changes',
    cancelLabel: 'Keep editing',
    message: 'You moved stops on this route but did not save. Showing another route discards those changes.',
    onConfirm,
  });
}

export function openOptimiseDialog({ route, hasUnsavedChanges, onConfirm }) {
  return confirmDialog({
    title: 'Re-optimise this route?',
    confirmLabel: 'Re-optimise',
    message: `The server works out the shortest stop order for "${route.name}" again and replaces the current order${route.manualOrder ? ', including the manual order saved earlier' : ''}${hasUnsavedChanges ? '. Your unsaved changes are discarded' : ''}.`,
    onConfirm,
  });
}

/**
 * Dialog for adding or editing a school. The location is chosen by clicking the map.
 * @param school    SchoolDto to edit, or null to add one
 * @param validate  (values) => { field: message }, the school rules (owned by SchoolModel)
 * @param onSubmit  (values, form) => promise<boolean>
 */
export function openSchoolDialog({ school, validate, onSubmit }) {
  const hasLocation = Number.isFinite(school?.latitude) && Number.isFinite(school?.longitude);
  const map = createMapWidget({
    label: 'Click the map to choose the school location',
    className: 'map--picker',
    center: hasLocation ? [school.latitude, school.longitude] : undefined,
    zoom: hasLocation ? 16 : 12,
    onMapClick: ({ latitude, longitude }) => {
      dialog.form.setValues({ latitude: latitude.toFixed(6), longitude: longitude.toFixed(6) });
      dialog.form.fields.latitude.setError(null);
      dialog.form.fields.longitude.setError(null);
      map.setPin({ latitude, longitude });
    },
  });
  const movePin = () => {
    const values = dialog.form.getValues();
    const latitude = Number(values.latitude);
    const longitude = Number(values.longitude);
    if (values.latitude !== '' && values.longitude !== '' && Number.isFinite(latitude) && Number.isFinite(longitude)) {
      map.setPin({ latitude, longitude });
    }
  };

  const dialog = openFormDialog({
    title: school ? `Edit ${school.name}` : 'Add a school',
    size: 'lg',
    extra: [h('p', { class: 'form__intro' }, 'Click the map to place the school. The pin sets the latitude and longitude below. A geofence is created around the school when it is saved.'), map.el],
    onClose: () => map.destroy(),
    form: {
      label: school ? 'Edit school' : 'Add school',
      submitLabel: school ? 'Save school' : 'Add school',
      className: 'form--grid',
      validate,
      fields: [
        { name: 'name', label: 'School name', required: true, requiredMessage: 'Enter the school name', maxLength: 150, value: school?.name },
        { name: 'address', label: 'Address', maxLength: 255, value: school?.address },
        { name: 'latitude', label: 'Latitude', type: 'number', step: 'any', min: -90, max: 90, required: true, requiredMessage: 'Click the map to choose the location', value: school?.latitude, width: 'half', onInput: movePin },
        { name: 'longitude', label: 'Longitude', type: 'number', step: 'any', min: -180, max: 180, required: true, requiredMessage: 'Click the map to choose the location', value: school?.longitude, width: 'half', onInput: movePin },
        { name: 'morningBell', label: 'Morning bell', type: 'time', value: timeInputValue(school?.morningBell), width: 'half', hint: 'When school starts.' },
        { name: 'afternoonClose', label: 'Afternoon close', type: 'time', value: timeInputValue(school?.afternoonClose), width: 'half', hint: 'When school ends.' },
      ],
    },
    onSubmit,
  });

  if (hasLocation) {
    map.setPin({ latitude: school.latitude, longitude: school.longitude });
  }
  return dialog;
}
