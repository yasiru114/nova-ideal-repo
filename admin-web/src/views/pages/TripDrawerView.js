// Trip record drawer: summary, a map with the planned road path next to the recorded GPS path,
// the roster, the stops with the drive to each, and the geofence events.

import { h, setChildren } from '../../core/dom.js';
import { formatClock, formatDate, formatDateTime, formatKm, formatMinutes, formatTime, plural } from '../../core/format.js';
import { createMapWidget } from '../components/mapWidget.js';
import { openModal } from '../components/modal.js';
import { mapKey, plannedLineKey, routeDrawing, straightLineNotice } from '../components/routeParts.js';
import { createRegion } from '../components/states.js';
import { statusChip } from '../components/statusChip.js';
import { rosterList, stopList, tripTitle } from '../components/tripParts.js';
import { banner, detailList, sectionTitle } from '../components/ui.js';

/**
 * Opens the drawer with every part in its loading state.
 * Returns { regions: { trip, path, events }, showTrip, showPath, showGeofenceEvents, close }.
 */
export function openTripDrawer({ onClose }) {
  const trip = createRegion({ loading: 'detail', label: 'Loading the trip' });
  const path = createRegion({ loading: 'list', label: 'Loading the recorded GPS path', className: 'region--compact' });
  const events = createRegion({ loading: 'list', label: 'Loading geofence events' });
  const people = h('div', { class: 'trip-record__people' });
  const map = createMapWidget({ label: 'Map of this trip: planned road path and recorded GPS path', className: 'map--drawer' });
  const key = h('div', { class: 'map-key-holder' });

  const modal = openModal({
    title: 'Trip record',
    variant: 'drawer',
    size: 'xl',
    content: [
      trip.el,
      h('div', { class: 'trip-record__map' }, map.el, key),
      path.el,
      people,
      h('div', { class: 'trip-record__events' }, sectionTitle('Geofence events'), events.el),
    ],
    onClose: () => {
      map.destroy();
      onClose?.();
    },
  });

  return {
    regions: { trip, path, events },
    close: () => modal.close({ force: true }),

    /**
     * detail: TripDetailDto whose trip carries `summary`; activeSos carries `typeLabel`; `plan`
     * is the planned route (stops with numbers, the line to each stop) and `roadDirections`
     * says whether the server has road directions at all.
     */
    showTrip(detail) {
      const summary = detail.trip;
      const { plan } = detail;
      const straight = !plan.roadBased;
      // The planned path is one line of one colour here: it is compared with the recorded path,
      // which is drawn as a thin line on top of it (the stylesheet makes the plan a broad band).
      map.setRoute(routeDrawing({ stops: plan.stops, lines: plan.lines, start: plan.start, straight, progress: false }));
      map.fit();
      setChildren(
        key,
        mapKey([
          plannedLineKey(straight, { band: true }),
          { sample: 'track', label: 'Recorded GPS path' },
          plan.start ? { sample: 'start', text: 'S', label: 'Start' } : null,
          { sample: 'home', text: '1', label: 'Home' },
          { sample: 'school', text: '2', label: 'School' },
          { sample: 'done', text: '3', label: 'Stop done' },
          plan.nextStop ? { sample: 'next', text: '4', label: 'Next stop' } : null,
        ]),
      );
      trip.show(
        detail.activeSos
          ? banner({ tone: 'danger', iconName: 'alert', title: `SOS open: ${detail.activeSos.typeLabel}`, message: detail.activeSos.message || 'The driver asked for emergency help on this trip.' })
          : null,
        h('h3', { class: 'trip-record__title' }, `${tripTitle(summary)}, ${formatDate(summary.tripDate)}`),
        detailList(
          [
            { label: 'Status', value: statusChip('trip', summary.status) },
            { label: 'Driver', value: summary.driverName },
            { label: 'Driver phone', value: summary.driverPhone ? h('a', { href: `tel:${summary.driverPhone}` }, summary.driverPhone) : null },
            { label: 'Vehicle', value: summary.vehicleRegistrationNo },
            { label: 'Planned start', value: formatClock(summary.scheduledStart) },
            { label: 'Started', value: summary.startedAt ? formatDateTime(summary.startedAt) : 'Not started' },
            { label: 'Finished', value: summary.completedAt ? formatDateTime(summary.completedAt) : 'Not finished' },
            { label: 'Students', value: summary.summary },
            { label: 'Planned distance', value: plan.stops.length > 0 ? `${formatKm(plan.totalDistanceKm)} ${straight ? 'in straight lines' : 'by road'}` : null },
            { label: 'Planned duration', value: plan.estimatedMinutes ? formatMinutes(plan.estimatedMinutes) : null },
            { label: 'Stops done', value: plan.stops.length > 0 ? `${plan.doneCount} of ${plan.stops.length}` : null },
          ],
          { columns: 3 },
        ),
        straight && plan.stops.length > 0 ? straightLineNotice({ roadDirections: detail.roadDirections }) : null,
      );
      people.replaceChildren(
        h(
          'div',
          { class: 'grid grid--2' },
          h('div', null, sectionTitle('Students', detail.roster.length), rosterList(detail.roster)),
          h('div', null, sectionTitle('Stops in driving order', plan.stops.length), stopList(plan.stops)),
        ),
      );
    },

    /**
     * track: { points: [[latitude, longitude], ...], lengthKm } recorded during the trip,
     * oldest position first. It is drawn over the planned path so the two can be compared.
     */
    showPath(track) {
      map.setTrack(track.points);
      map.fit();
      if (track.points.length === 0) {
        path.showEmpty({ title: 'No GPS path recorded', message: 'The line the vehicle drove is drawn on the map, over the planned path, once the driver\'s phone has sent positions during the trip.', iconName: 'live' });
      } else {
        path.show(
          h(
            'p',
            { class: 'trip-record__path-note' },
            `Recorded GPS path: ${plural(track.points.length, 'position')} covering ${formatKm(track.lengthKm)}, drawn as a thin orange line over the planned path so the two can be compared.`,
          ),
        );
      }
    },

    /** events: GeofenceEventDto[] */
    showGeofenceEvents(list) {
      if (list.length === 0) {
        events.showEmpty({ title: 'No geofence events', message: 'Arrivals at and departures from pickup points and schools are logged here during the trip.', iconName: 'school' });
        return;
      }
      events.show(
        h(
          'ul',
          { class: 'simple-list' },
          list.map((event) =>
            h(
              'li',
              { class: 'simple-list__item geofence-event' },
              h('span', { class: 'geofence-event__time' }, formatTime(event.occurredAt)),
              h('span', { class: 'geofence-event__name' }, event.geofenceName),
              statusChip('geofence', event.eventType),
              Number.isFinite(event.distanceMeters) ? h('span', { class: 'geofence-event__distance' }, `${Math.round(event.distanceMeters)} m away`) : null,
            ),
          ),
        ),
      );
    },
  };
}
