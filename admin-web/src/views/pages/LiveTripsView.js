// Live trips page: SOS alerts, the live map with running trips, today's trips and trip history.

import { h, setChildren } from '../../core/dom.js';
import { formatClock, formatDate, formatTime, humanize } from '../../core/format.js';
import { button } from '../components/button.js';
import { confirmDialog } from '../components/confirmDialog.js';
import { icon } from '../components/icons.js';
import { createMapWidget } from '../components/mapWidget.js';
import { mapKey, plannedLineKey, routeDrawing, straightLineNotice } from '../components/routeParts.js';
import { sosAlertList } from '../components/sosPanel.js';
import { createRegion } from '../components/states.js';
import { chip, statusChip } from '../components/statusChip.js';
import { createTable } from '../components/table.js';
import { createTabs } from '../components/tabs.js';
import { locationLabel, planSummary, rosterList, stopList, tripTitle } from '../components/tripParts.js';
import { banner, card, dateFilter, filterBar, nameCell, oneLine, pageHeader, sectionTitle, selectFilter } from '../components/ui.js';

function vehicleTone(trip) {
  if (trip.activeSos) {
    return 'sos';
  }
  return trip.location.state === 'live' ? 'live' : 'stale';
}

function tripColumns() {
  return [
    { key: 'tripDate', label: 'Date', nowrap: true, sortValue: (trip) => trip.tripDate, render: (trip) => formatDate(trip.tripDate) },
    { key: 'tripType', label: 'Trip', sortValue: (trip) => trip.tripType, render: (trip) => tripTitle(trip) },
    { key: 'driverName', label: 'Driver', sortValue: (trip) => trip.driverName, render: (trip) => nameCell(trip.driverName, oneLine(trip.vehicleRegistrationNo)) },
    { key: 'status', label: 'Status', sortValue: (trip) => trip.status, render: (trip) => statusChip('trip', trip.status) },
    { key: 'summary', label: 'Students', render: (trip) => trip.summary },
    { key: 'start', label: 'Start', nowrap: true, render: (trip) => (trip.startedAt ? formatTime(trip.startedAt) : `Planned ${formatClock(trip.scheduledStart)}`) },
    { key: 'completedAt', label: 'Finished', nowrap: true, render: (trip) => (trip.completedAt ? formatTime(trip.completedAt) : '—') },
  ];
}

/**
 * @param tab            tab shown first: 'live' | 'today' | 'history'
 * @param historyFilter  { from, to, status }
 * @param tripStatuses   status codes offered in the history filter
 * @param events         { onTabChange(tab), onSelectTrip(id), onOpenTrip(id), onAcknowledge(alert),
 *                         onResolve(alert), onHistoryFilter(filter), onRefresh() }
 */
export function createLiveTripsView({ tab, historyFilter, tripStatuses, events }) {
  const sos = createRegion({ loading: 'list', label: 'Loading SOS alerts' });
  const liveList = createRegion({ loading: 'list', label: 'Loading trips in progress', className: 'live__list' });
  const selected = createRegion({ loading: 'detail', label: 'Loading the selected trip' });
  const today = createRegion({ loading: 'table', label: 'Loading today\'s trips' });
  const history = createRegion({ loading: 'table', label: 'Loading trip history' });
  const historyProblem = h('p', { class: 'filter-bar__problem', role: 'alert', hidden: true });

  const map = createMapWidget({ label: 'Map of trips in progress', className: 'map--live' });
  const liveKey = h('div', { class: 'map-key-holder' });
  let filter = { ...historyFilter };

  function changeFilter(patch) {
    filter = { ...filter, ...patch };
    events.onHistoryFilter(filter);
  }

  const livePanel = h(
    'div',
    { class: 'live' },
    h('div', { class: 'live__map' }, map.el, liveKey),
    h('div', { class: 'live__side' }, card({ title: 'On the road now', content: liveList.el, className: 'live__trips' })),
    h('div', { class: 'live__selected' }, selected.el),
  );

  const todayPanel = card({ title: 'Today\'s trips', subtitle: 'Every trip planned for today, whatever its status', content: today.el, flush: true });

  const historyPanel = card({
    title: 'Trip history',
    subtitle: 'Past trips by date. Select a trip to see its roster, stops and recorded GPS path.',
    flush: true,
    content: [
      filterBar(
        dateFilter({ label: 'From', value: filter.from, onChange: (value) => changeFilter({ from: value }) }),
        dateFilter({ label: 'To', value: filter.to, onChange: (value) => changeFilter({ to: value }) }),
        selectFilter({
          label: 'Status',
          value: filter.status,
          options: [{ value: '', label: 'Any status' }, ...tripStatuses.map((status) => ({ value: status, label: humanize(status) }))],
          onChange: (value) => changeFilter({ status: value }),
        }),
      ),
      historyProblem,
      history.el,
    ],
  });

  const tabs = createTabs({
    label: 'Trip views',
    selected: tab,
    onSelect: (id) => events.onTabChange(id),
    tabs: [
      { id: 'live', label: 'Live map', panel: livePanel },
      { id: 'today', label: 'Today\'s trips', panel: todayPanel },
      { id: 'history', label: 'History', panel: historyPanel },
    ],
  });

  const element = h(
    'div',
    { class: 'page__content' },
    pageHeader({
      title: 'Live trips',
      subtitle: 'Vehicles on the road now, emergency alerts, and the record of past trips',
      actions: button({ label: 'Refresh', iconName: 'refresh', onClick: () => events.onRefresh() }),
    }),
    card({ title: 'SOS alerts', subtitle: 'Emergency requests from drivers that are still open', content: sos.el, className: 'card--sos' }),
    tabs.el,
  );

  function tripTable(trips, caption, empty) {
    return createTable({
      caption,
      rows: trips,
      columns: tripColumns(),
      onRowClick: (trip) => events.onOpenTrip(trip.id),
      rowLabel: (trip) => `Open ${tripTitle(trip)} of ${trip.driverName} on ${formatDate(trip.tripDate)}`,
      empty,
    }).el;
  }

  return {
    el: element,
    regions: { sos, liveList, selected, today, history },

    showTab(id) {
      tabs.show(id);
    },

    /** alerts: open SosDto[] with `typeLabel`. */
    showAlerts(alerts) {
      if (alerts.length === 0) {
        sos.showEmpty({ title: 'No open SOS alerts', message: 'When a driver presses the emergency button, the alert appears here with its location and the two responses: Acknowledge and Resolve.', iconName: 'check' });
        return;
      }
      sos.show(
        sosAlertList(alerts, {
          onAcknowledge: events.onAcknowledge,
          onResolve: events.onResolve,
          onLocate: (alert) => {
            tabs.show('live');
            events.onTabChange('live');
            map.setPoints([{ latitude: alert.latitude, longitude: alert.longitude, kind: 'sos', label: `SOS: ${alert.typeLabel}, ${alert.driverName}` }]);
            map.focusOn(alert.latitude, alert.longitude, 16);
            map.el.scrollIntoView?.({ block: 'center' });
          },
        }),
      );
    },

    /**
     * trips: running trips with `location` ({ state, seconds }), `summary` and `activeSos`.
     * Redrawn on every live event and on the staleness timer, so it only rebuilds the list;
     * map markers are moved, not recreated.
     */
    showLiveTrips(trips, { selectedId, now = Date.now() }) {
      map.setVehicles(
        trips.map((trip) => ({
          id: trip.id,
          latitude: trip.lastLatitude,
          longitude: trip.lastLongitude,
          tone: vehicleTone(trip),
          selected: trip.id === selectedId,
          label: `${trip.driverName}, ${trip.vehicleRegistrationNo ?? 'no vehicle'}`,
        })),
        { onSelect: (id) => events.onSelectTrip(id) },
      );

      if (trips.length === 0) {
        liveList.showEmpty({ title: 'No trips are in progress', message: 'A vehicle appears here and on the map as soon as its driver starts a trip.', iconName: 'live' });
        return;
      }
      // The list is rebuilt on every update; remember which trip had keyboard focus to give it back.
      const focusedTripId = liveList.el.contains(document.activeElement) ? document.activeElement.dataset.tripId : null;
      liveList.show(
        h(
          'ul',
          { class: 'trip-list' },
          trips.map((trip) =>
            h(
              'li',
              null,
              h(
                'button',
                {
                  type: 'button',
                  class: ['trip-card', trip.id === selectedId && 'is-selected'],
                  'aria-pressed': String(trip.id === selectedId),
                  dataset: { tripId: trip.id },
                  onClick: () => events.onSelectTrip(trip.id),
                },
                h('span', { class: 'trip-card__top' }, h('span', { class: 'trip-card__driver' }, trip.driverName), trip.activeSos ? chip('SOS open', 'danger') : null),
                h('span', { class: 'trip-card__meta' }, `${tripTitle(trip)} · ${trip.vehicleRegistrationNo ?? 'No vehicle'}`),
                h('span', { class: 'trip-card__meta' }, trip.summary),
                locationLabel(trip.location, trip.lastLocationAt, now),
              ),
            ),
          ),
        ),
      );
      if (focusedTripId) {
        Array.from(liveList.el.querySelectorAll('[data-trip-id]'))
          .find((tripButton) => tripButton.dataset.tripId === focusedTripId)
          ?.focus();
      }
    },

    /** Zooms the map so every vehicle (and the selected trip's stops) is visible. */
    fitMap() {
      map.fit();
    },

    /** Shows the hint that asks the administrator to choose a trip, and removes the last trip's route. */
    showNoSelection(hasTrips) {
      map.setRoute();
      setChildren(liveKey);
      if (hasTrips) {
        selected.showEmpty({ title: 'Select a trip', message: 'Choose a trip from the list or its marker on the map to see its planned road path, the students on board and the stops in order.', iconName: 'info' });
      } else {
        selected.clear();
      }
    },

    /**
     * detail: TripDetailDto of the selected running trip. `trip` carries `location`, `plan` is
     * the planned route (stops with numbers, the line to each stop, the next stop) and
     * `roadDirections` says whether the server has road directions at all.
     * Draws the planned path with its stops on the map, next to the moving vehicle, and shows
     * the roster and the stop list under it.
     */
    showSelectedTrip(detail, { fit = false } = {}) {
      const { trip, plan } = detail;
      const straight = !plan.roadBased;
      map.setRoute(routeDrawing({ stops: plan.stops, lines: plan.lines, start: plan.start, straight }));
      if (fit) {
        map.fit();
      }
      setChildren(
        liveKey,
        mapKey([
          plan.start ? { sample: 'start', text: 'S', label: 'Start' } : null,
          { sample: 'done', text: '1', label: 'Stop done' },
          { sample: 'next', text: '2', label: 'Next stop' },
          { sample: 'home', text: '3', label: 'Home to visit' },
          { sample: 'school', text: '4', label: 'School to visit' },
          { sample: 'road-done', label: 'Path already driven' },
          { sample: 'road-next', label: 'Path to the next stop' },
          plannedLineKey(straight),
        ]),
      );
      selected.show(
        card({
          title: `${trip.driverName}: ${tripTitle(trip).toLowerCase()}`,
          subtitle: `${trip.vehicleRegistrationNo ?? 'No vehicle'} · ${trip.driverPhone ?? 'no phone'}`,
          actions: button({ label: 'Full trip record', size: 'sm', iconName: 'eye', onClick: () => events.onOpenTrip(trip.id) }),
          content: [
            trip.location.state === 'stale'
              ? banner({ tone: 'warning', iconName: 'clock', title: 'Position is out of date', message: 'The vehicle has stopped sending GPS updates. The marker shows its last known position.' })
              : null,
            straight && plan.stops.length > 0 ? straightLineNotice({ roadDirections: detail.roadDirections }) : null,
            planSummary(plan),
            h(
              'div',
              { class: 'grid grid--2' },
              h('div', null, sectionTitle('Students', detail.roster.length), rosterList(detail.roster)),
              h('div', null, sectionTitle('Stops in driving order', plan.stops.length), stopList(plan.stops)),
            ),
          ],
        }),
      );
    },

    showToday(trips) {
      today.show(tripTable(trips, 'Today\'s trips', { title: 'No trips today', message: 'Trips are created for each driver with assigned students on school days; they appear here with their status.', iconName: 'calendar' }));
    },

    showHistory(trips) {
      history.show(tripTable(trips, 'Trip history', { title: 'No trips in this period', message: 'Trips that match the dates and status above are listed here. Try a wider date range.', iconName: 'calendar' }));
    },

    /** Shows or clears the message under the history filters. */
    showHistoryProblem(message) {
      historyProblem.hidden = !message;
      setChildren(historyProblem, message ? [icon('alert', { size: 14 }), ' ', message] : null);
    },

    /** Asks for the required resolution note before an alert is closed. */
    openResolveDialog(alert, onConfirm) {
      return confirmDialog({
        title: `Resolve the alert from ${alert.driverName}?`,
        message: 'Resolving closes the alert for everyone. Describe what happened and what was done; the note is kept with the alert.',
        confirmLabel: 'Resolve alert',
        tone: 'danger',
        fields: [{ name: 'resolution', label: 'Resolution note', type: 'textarea', required: true, requiredMessage: 'Describe how the emergency was resolved', maxLength: 1000, rows: 4 }],
        onConfirm,
      });
    },

    /** Removes the Leaflet map. Called by the controller when the page is left. */
    destroy() {
      map.destroy();
    },
  };
}
