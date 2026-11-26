// Every action of the console, driven the way an administrator does it: press the button in the
// view, fill the dialog, and check the request that reaches the (fake) backend and what the page
// shows afterwards. Live events are pushed through a fake STOMP client; no real server is used.

import L from 'leaflet';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

import { startApp } from '../src/app.js';
import { session } from '../src/core/session.js';
import { HOSTILE, ROADS, fakeApi } from './fixtures.js';
import { ADMIN_USER, buttonByText, encodePolyline, errorResponse, flush, submit, topDialog, type } from './helpers.js';

const stomp = vi.hoisted(() => ({ clients: [] }));

vi.mock('@stomp/stompjs', () => ({
  Client: class FakeStompClient {
    constructor(config) {
      this.config = config;
      this.connected = false;
      this.activate = () => {};
      this.deactivate = () => {};
      this.handlers = [];
      stomp.clients.push(this);
    }

    subscribe(destination, handler) {
      const entry = { destination, handler };
      this.handlers.push(entry);
      return {
        unsubscribe: () => {
          this.handlers = this.handlers.filter((other) => other !== entry);
        },
      };
    }
  },
}));

describe('actions', () => {
  let root;
  let app;
  let backend;
  let consoleError;

  async function open(hash, routes = {}) {
    backend = fakeApi({ routes });
    window.location.hash = hash;
    await flush();
    app = startApp({ root });
    await flush(8);
    return backend;
  }

  /** Connects the fake WebSocket, as the real one does a moment after sign-in. */
  function goLive() {
    const client = stomp.clients.at(-1);
    client.connected = true;
    client.config.onConnect();
    return client;
  }

  /** Delivers a message on a STOMP destination to everything subscribed to it. */
  function push(destination, message) {
    const client = stomp.clients.at(-1);
    for (const entry of client.handlers.filter((candidate) => candidate.destination === destination)) {
      entry.handler({ body: JSON.stringify(message) });
    }
  }

  const page = () => root.querySelector('.page');

  /**
   * The legs of the route drawn last: the point lists handed to Leaflet for the last `count`
   * route lines. (jsdom has no layout, so the drawn SVG itself holds no usable coordinates.)
   */
  function drawnLegs(polyline, count) {
    const legs = polyline.mock.calls.filter(([, options]) => String(options?.className).startsWith('map-route-line')).map(([points]) => points);
    return legs.slice(-count);
  }

  /** The headings of the phases of a stop list, with their stop counts. */
  const phaseTitles = (container) => Array.from(container.querySelectorAll('.phases__title')).map((title) => title.textContent);

  /** Each stop of a stop list as "number name | kind and drive | progress". */
  function stopLines(container) {
    return Array.from(container.querySelectorAll('.stops__item')).map((item) =>
      [
        `${item.querySelector('.stops__order').textContent} ${item.querySelector('.stops__name').textContent}`,
        item.querySelector('.stops__meta').textContent,
        item.querySelector('.chip')?.textContent,
      ]
        .filter(Boolean)
        .join(' | '),
    );
  }
  const requests = (method, path) => backend.calls.filter((call) => call.method === method && call.path === path);
  const lastRequest = (method, path) => requests(method, path).at(-1);
  const toasts = () => Array.from(document.querySelectorAll('.toast__message')).map((element) => element.textContent);
  const titleOf = (dialog) => dialog?.querySelector('.modal__title')?.textContent;
  const field = (name, container = topDialog()) => container.querySelector(`[name="${name}"]`);
  const errorsOf = (container) => Array.from(container.querySelectorAll('.field__error:not([hidden])')).map((element) => element.textContent);
  const crashPanel = () => document.querySelector('[role="alertdialog"]');

  /** The input, select or textarea with this label inside the container. */
  function labelled(container, text) {
    const label = Array.from(container.querySelectorAll('label')).find((candidate) => candidate.textContent.trim().startsWith(text));
    return label ? container.querySelector(`#${CSS.escape(label.htmlFor)}`) : undefined;
  }

  function rowsOf(caption, container = document) {
    const table = Array.from(container.querySelectorAll('table')).find((candidate) => candidate.querySelector('caption').textContent === caption);
    return table ? Array.from(table.querySelectorAll('tbody tr')) : [];
  }

  const rowLabelled = (label, container = document) => container.querySelector(`tr[aria-label="${label}"]`);

  function pick(input, value) {
    input.value = value;
    input.dispatchEvent(new Event('change', { bubbles: true }));
  }

  async function press(container, text) {
    const control = buttonByText(container, text);
    expect(control, `button "${text}"`).toBeDefined();
    control.click();
    await flush(8);
  }

  async function confirm() {
    submit(topDialog().querySelector('form'));
    await flush(8);
  }

  beforeEach(() => {
    stomp.clients.length = 0;
    session.start({ token: 'jwt-admin', user: ADMIN_USER, expiresInMinutes: 720 });
    root = document.createElement('div');
    root.id = 'app';
    document.body.appendChild(root);
    consoleError = vi.spyOn(console, 'error').mockImplementation(() => {});
  });

  afterEach(async () => {
    // No test may end with the "Something went wrong" panel or an error written to the console.
    const crashed = crashPanel() !== null;
    const logged = consoleError.mock.calls.map((call) => String(call[0]?.stack ?? call[0]));
    app?.stop();
    app = null;
    session.end();
    session.takeNotice();
    window.location.hash = '';
    await flush();
    expect(logged).toEqual([]);
    expect(crashed).toBe(false);
  });

  // ---------------------------------------------------------------- overview

  describe('Overview', () => {
    it('links the SOS banner, the attention list and the waiting drivers to their pages', async () => {
      await open('#/overview');

      const sosBanner = page().querySelector('.banner--danger');
      expect(sosBanner.getAttribute('role')).toBe('alert');
      expect(sosBanner.textContent).toContain('1 SOS alert is open');
      expect(buttonByText(sosBanner, 'Open live trips').getAttribute('href')).toBe('#/live');

      const attention = Array.from(page().querySelectorAll('a.attention__item--link')).map((link) => link.getAttribute('href'));
      expect(attention).toEqual(['#/live', '#/verification', '#/payments']);

      expect(rowsOf('Drivers awaiting verification')).toHaveLength(1);
      expect(buttonByText(page(), 'Review Sunil Bandara').getAttribute('href')).toBe('#/verification/2');
      expect(lastRequest('GET', '/api/admin/drivers').query).toEqual({ status: 'UNDER_REVIEW' });
    });

    it('draws one bar per day of the last week with the numbers as text', async () => {
      await open('#/overview');
      const chart = page().querySelector('figure.chart');
      expect(chart).not.toBeNull();
      expect(chart.querySelectorAll('.chart__group')).toHaveLength(7);
      expect(chart.querySelectorAll('.chart__group.is-highlight')).toHaveLength(1);
      expect(Array.from(chart.querySelectorAll('.chart__value')).map((value) => value.textContent)).toEqual(['2/2', '2/2', '2/2', '2/2', '2/2', '2/2', '0/3']);
      // Screen readers get the same figures as a sentence.
      const spoken = chart.querySelector('svg').getAttribute('aria-label');
      expect(spoken).toContain('Trips completed out of trips planned, per day.');
      expect(spoken).toContain('0 of 3');
    });

    it('shows the sidebar badges for open alerts, waiting drivers and open tickets', async () => {
      await open('#/overview');
      const badge = (href) => root.querySelector(`nav a[href="${href}"] .nav__badge`)?.textContent;
      expect(badge('#/live')).toContain('1');
      expect(badge('#/verification')).toContain('1');
      expect(badge('#/support')).toContain('1');
    });
  });

  // -------------------------------------------------------------- live trips

  describe('Live trips', () => {
    it('shows each running trip in the list and on the map, and says when a position is out of date', async () => {
      await open('#/live');

      const cards = page().querySelectorAll('.trip-card');
      expect(cards).toHaveLength(2);
      expect(cards[0].textContent).toContain('Ruwan Jayasinghe');
      expect(cards[0].textContent).toContain('SOS open');
      expect(cards[0].querySelector('.location--live').textContent).toContain('Live');
      expect(cards[1].textContent).toContain('Asanka Fernando');
      expect(cards[1].querySelector('.location--stale').textContent).toBe('GPS staleLast updated 7 min ago');

      expect(page().querySelectorAll('.map-vehicle')).toHaveLength(2);
      expect(page().querySelector('.map-vehicle--sos')).not.toBeNull();
      expect(page().querySelector('.map-vehicle--stale')).not.toBeNull();
    });

    it('moves a marker when a LOCATION event arrives and marks the trip live again', async () => {
      await open('#/live');
      goLive();
      const setLatLng = vi.spyOn(L.Marker.prototype, 'setLatLng');
      const markersBefore = Array.from(page().querySelectorAll('.leaflet-marker-icon'));

      push('/topic/admin/live', { type: 'LOCATION', tripId: 9, payload: { latitude: 6.9, longitude: 79.87, speed: 24, heading: 90, recordedAt: new Date().toISOString() }, at: new Date().toISOString() });
      await flush();

      expect(setLatLng).toHaveBeenCalledWith([6.9, 79.87]);
      // The same marker elements are still on the map: moved, not recreated.
      expect(Array.from(page().querySelectorAll('.leaflet-marker-icon'))).toEqual(markersBefore);
      expect(page().querySelector('.map-vehicle--stale')).toBeNull();
      expect(page().querySelectorAll('.trip-card')[1].querySelector('.location--live')).not.toBeNull();
      // No extra request was needed for a position.
      expect(requests('GET', '/api/admin/trips/live')).toHaveLength(1);
    });

    it('shows the roster of the selected trip and its planned road path with numbered stops', async () => {
      const polyline = vi.spyOn(L, 'polyline');
      await open('#/live');
      goLive();

      page().querySelector('.trip-card').click();
      await flush(8);

      expect(requests('GET', '/api/admin/trips/7')).toHaveLength(1);
      const selected = page().querySelector('.live__selected');
      expect(selected.textContent).toContain('Ruwan Jayasinghe: morning trip');
      const roster = Array.from(selected.querySelectorAll('.roster__item')).map((item) => item.textContent);
      expect(roster[0]).toContain('Sanuli Perera');
      expect(roster[0]).toContain('Boarded');
      expect(roster[0]).toContain(`Health note: Peanuts; ${HOSTILE}`);
      expect(roster[1]).toContain('Kavin Perera');
      expect(roster[1]).toContain('Expected');
      expect(page().querySelector('.trip-card').getAttribute('aria-pressed')).toBe('true');

      // The stops in driving order under their phases, each with the drive to it.
      expect(phaseTitles(selected)).toEqual(['Phase 1: pick up at homes2 stops', 'Phase 2: drop at schools2 stops']);
      expect(stopLines(selected)).toEqual([
        '1 12 Temple Road, Nugegoda | Pickup · 1.6 km · 4 min from the start | Done',
        '2 8 Lake View, Kirulapone | Pickup · 710 m · 2 min from the previous stop | Next stop',
        '3 Visakha Vidyalaya | School · 3.9 km · 9 min from the previous stop | To do',
        '4 Royal College | School · 2.1 km · 5 min from the previous stop | To do',
      ]);
      expect(selected.querySelector('.plan-summary').textContent).toBe('Planned route8.3 km by road · about 28 min · 1 of 4 stops done · next stop: 8 Lake View, Kirulapone');
      expect(selected.querySelector('.route-notice')).toBeNull();

      // On the map: the start, the numbered stops, and one line per leg along the road.
      const map = page().querySelector('.live__map');
      expect(Array.from(map.querySelectorAll('.map-stop')).map((stop) => stop.textContent)).toEqual(['S', '1', '2', '3', '4']);
      expect(map.querySelector('.map-stop.is-done').textContent).toBe('1');
      expect(map.querySelector('.map-stop.is-next').textContent).toBe('2');
      expect(map.querySelectorAll('.map-stop.is-next')).toHaveLength(1);
      expect(map.querySelector('[aria-label="Stop 2 (next stop): 8 Lake View, Kirulapone"]')).not.toBeNull();
      expect(map.querySelector('[aria-label="Stop 1 (done): 12 Temple Road, Nugegoda"]')).not.toBeNull();
      expect(map.querySelectorAll('path.map-route-line')).toHaveLength(4);
      expect(map.querySelectorAll('path.map-route-line--done')).toHaveLength(1);
      expect(map.querySelectorAll('path.map-route-line--next')).toHaveLength(1);
      expect(map.querySelector('path.map-route-line--straight')).toBeNull();
      // Every leg follows its road: all the points the server sent, not only the two stops.
      expect(drawnLegs(polyline, 4)).toEqual([ROADS.homeToTemple, ROADS.templeToLake, ROADS.lakeToVisakha, ROADS.visakhaToRoyal]);
      // The vehicles stay on the map next to the path.
      expect(map.querySelectorAll('.map-vehicle')).toHaveLength(2);
      expect(Array.from(map.querySelectorAll('.map-key__item')).map((item) => item.textContent)).toEqual([
        'SStart', '1Stop done', '2Next stop', '3Home to visit', '4School to visit', 'Path already driven', 'Path to the next stop', 'Planned road path',
      ]);

      // Choosing the trip again deselects it: its path leaves the map, the vehicles stay.
      page().querySelector('.trip-card').click();
      await flush(8);
      expect(map.querySelectorAll('.map-stop')).toHaveLength(0);
      expect(map.querySelector('path.map-route-line')).toBeNull();
      expect(map.querySelector('.map-key')).toBeNull();
      expect(map.querySelectorAll('.map-vehicle')).toHaveLength(2);
    });

    it('follows attendance events: the roster at once, then the done and next stops from the server', async () => {
      let allBoarded = false;
      await open('#/live', {
        'GET /api/admin/trips/7': () => {
          const detail = backend.data.tripDetail(backend.data.liveTrip, backend.data.sos);
          if (!allBoarded) {
            return detail;
          }
          // Kavin has boarded: both pickups are done, the bus heads for the first school.
          return { ...detail, roster: detail.roster.map((entry) => ({ ...entry, status: 'BOARDED' })), stops: detail.stops.map((stop, index) => ({ ...stop, done: index < 2 })) };
        },
      });
      goLive();
      page().querySelector('.trip-card').click();
      await flush(8);
      const map = page().querySelector('.live__map');
      const selected = () => page().querySelector('.live__selected');
      expect(map.querySelector('.map-stop.is-next').textContent).toBe('2');

      allBoarded = true;
      push('/topic/admin/live', { type: 'ATTENDANCE', tripId: 7, payload: { studentId: 11, status: 'BOARDED' }, at: new Date().toISOString() });
      await flush();
      // The roster shows it straight away, before anything is asked of the server.
      expect(selected().querySelectorAll('.roster__item')[1].textContent).toContain('Boarded');
      expect(requests('GET', '/api/admin/trips/7')).toHaveLength(1);

      // A moment later the trip is read again, and the map and the stop list move on.
      await vi.waitFor(() => expect(requests('GET', '/api/admin/trips/7')).toHaveLength(2), { timeout: 3000 });
      await flush(8);
      expect(Array.from(map.querySelectorAll('.map-stop.is-done')).map((stop) => stop.textContent)).toEqual(['1', '2']);
      expect(map.querySelector('.map-stop.is-next').textContent).toBe('3');
      expect(map.querySelectorAll('path.map-route-line--done')).toHaveLength(2);
      expect(map.querySelectorAll('path.map-route-line--next')).toHaveLength(1);
      expect(stopLines(selected()).map((line) => line.split(' | ').at(-1))).toEqual(['Done', 'Done', 'Next stop', 'To do']);
      expect(selected().querySelector('.plan-summary').textContent).toContain('2 of 4 stops done · next stop: Visakha Vidyalaya');
      // The selected trip was not re-read once per event: one reload follows a burst.
      expect(requests('GET', '/api/admin/trips/7')).toHaveLength(2);
    });

    it('says so and joins the stops with straight lines when a trip was planned without road directions', async () => {
      const polyline = vi.spyOn(L, 'polyline');
      await open('#/live', {
        'GET /api/admin/trips/7': () => {
          const detail = backend.data.tripDetail(backend.data.liveTrip, backend.data.sos);
          return { ...detail, roadBased: false, stops: detail.stops.map((stop) => ({ ...stop, path: null })) };
        },
      });
      page().querySelector('.trip-card').click();
      await flush(8);

      const selected = page().querySelector('.live__selected');
      const notice = selected.querySelector('.route-notice');
      expect(notice.textContent).toContain('Road directions unavailable, showing straight lines.');
      expect(notice.textContent).toContain('The routing server could not be reached');
      expect(selected.querySelector('.plan-summary').textContent).toContain('8.3 km in straight lines');
      const map = page().querySelector('.live__map');
      expect(map.querySelectorAll('path.map-route-line.map-route-line--straight')).toHaveLength(4);
      expect(map.querySelector('path.map-route-edge')).toBeNull();
      // Each line runs from one stop exactly to the next.
      expect(drawnLegs(polyline, 4)).toEqual([
        [[6.8649, 79.8997], [6.872, 79.889]],
        [[6.872, 79.889], [6.876, 79.885]],
        [[6.876, 79.885], [6.8892, 79.8571]],
        [[6.8892, 79.8571], [6.9049, 79.8612]],
      ]);
      expect(map.querySelector('.map-key').textContent).toContain('Straight line between stops');
      // Everything else works the same: numbered stops, done and next.
      expect(map.querySelector('.map-stop.is-next').textContent).toBe('2');
      expect(selected.querySelectorAll('.stops__item')).toHaveLength(4);
    });

    it('removes a trip from the map when it ends and adds one that starts', async () => {
      await open('#/live');
      goLive();

      push('/topic/admin/live', { type: 'TRIP_STATUS', tripId: 9, payload: { ...backend.data.staleTrip, status: 'COMPLETED' }, at: new Date().toISOString() });
      await flush();
      expect(page().querySelectorAll('.trip-card')).toHaveLength(1);
      expect(page().querySelectorAll('.map-vehicle')).toHaveLength(1);

      push('/topic/admin/live', { type: 'TRIP_STATUS', tripId: 8, payload: { ...backend.data.scheduledTrip, status: 'IN_PROGRESS', lastLatitude: 6.9, lastLongitude: 79.86, lastLocationAt: new Date().toISOString() }, at: new Date().toISOString() });
      await flush();
      expect(page().querySelectorAll('.trip-card')).toHaveLength(2);
      expect(page().querySelectorAll('.map-vehicle')).toHaveLength(2);
    });

    it('acknowledges an SOS alert', async () => {
      await open('#/live', {
        'POST /api/admin/sos/3/acknowledge': () => ({ ...backend.data.sos, status: 'ACKNOWLEDGED', parentsNotified: true, acknowledgedByName: 'Nadeesha Admin', acknowledgedAt: new Date().toISOString() }),
      });
      const alerts = () => page().querySelector('.sos-list');
      expect(alerts().textContent).toContain('Vehicle breakdown: Ruwan Jayasinghe');
      expect(alerts().textContent).toContain(`Driver's message: ${HOSTILE}`);
      expect(alerts().textContent).toContain('Not yet (they are told when you acknowledge)');

      await press(page(), 'Acknowledge the alert from Ruwan Jayasinghe');

      expect(requests('POST', '/api/admin/sos/3/acknowledge')).toHaveLength(1);
      expect(alerts().textContent).toContain('Acknowledged');
      expect(alerts().textContent).toContain('Acknowledged by');
      expect(buttonByText(page(), 'Acknowledge the alert from Ruwan Jayasinghe')).toBeUndefined();
      expect(toasts()).toContain('Alert from Ruwan Jayasinghe acknowledged.');
    });

    it('resolves an SOS alert only with a resolution note', async () => {
      await open('#/live', {
        'POST /api/admin/sos/3/resolve': () => ({ ...backend.data.sos, status: 'RESOLVED', resolution: 'Replacement van sent', resolvedAt: new Date().toISOString() }),
      });

      await press(page(), 'Resolve the alert from Ruwan Jayasinghe');
      expect(titleOf(topDialog())).toBe('Resolve the alert from Ruwan Jayasinghe?');
      await confirm();
      expect(errorsOf(topDialog())).toEqual(['Describe how the emergency was resolved']);
      expect(requests('POST', '/api/admin/sos/3/resolve')).toHaveLength(0);

      type(field('resolution'), '  Replacement van sent ');
      await confirm();

      expect(lastRequest('POST', '/api/admin/sos/3/resolve').body).toEqual({ resolution: 'Replacement van sent' });
      expect(topDialog()).toBeUndefined();
      expect(page().querySelector('.card--sos').textContent).toContain('No open SOS alerts');
      expect(toasts()).toContain('Alert from Ruwan Jayasinghe resolved.');
    });

    it('adds an alert raised while the page is open and announces it', async () => {
      await open('#/live', { 'GET /api/admin/sos': [] });
      goLive();
      expect(page().querySelector('.card--sos').textContent).toContain('No open SOS alerts');

      push('/topic/admin/live', { type: 'SOS_RAISED', tripId: 7, payload: { ...backend.data.sos, sosType: 'ACCIDENT', message: 'Minor collision' }, at: new Date().toISOString() });
      await flush();

      expect(page().querySelector('.sos-list').textContent).toContain('Accident: Ruwan Jayasinghe');
      const alertToast = document.querySelector('.toasts [role="alert"] .toast');
      expect(alertToast.textContent).toContain('SOS: Accident reported by Ruwan Jayasinghe.');
      expect(buttonByText(alertToast, 'Open live trips')).toBeDefined();
    });

    it("lists today's trips and opens the full record of one: roster, stops, GPS path and geofence events", async () => {
      await open('#/live?tab=today');

      const rows = rowsOf("Today's trips");
      expect(rows).toHaveLength(4);
      expect(lastRequest('GET', '/api/admin/trips').query).toEqual({});
      rows[0].click();
      await flush(8);

      expect(window.location.hash).toBe('#/live?tab=today&trip=7');
      const drawer = topDialog();
      expect(titleOf(drawer)).toBe('Trip record');
      expect(drawer.textContent).toContain('SOS open: Vehicle breakdown');
      expect(drawer.textContent).toContain('Sanuli Perera');
      expect(drawer.textContent).toContain('Visakha Vidyalaya');
      // The map draws the planned road path and, over it, the GPS path that was recorded.
      expect(drawer.textContent).toContain('Recorded GPS path: 3 positions covering 2.6 km, drawn as a thin orange line over the planned path so the two can be compared.');
      expect(drawer.querySelectorAll('path.map-track-line')).toHaveLength(1);
      // The plan is a broad band under that thin line, and the key shows it that way.
      expect(drawer.querySelector('.map--drawer .map-key__sample--road-band, .trip-record__map .map-key__sample--road-band')).not.toBeNull();
      expect(Number(drawer.querySelector('path.map-track-line').getAttribute('stroke-width'))).toBeLessThan(Number(drawer.querySelector('path.map-route-line').getAttribute('stroke-width')));
      expect(drawer.querySelectorAll('path.map-route-line')).toHaveLength(4);
      expect(drawer.querySelector('path.map-route-line--straight')).toBeNull();
      // The plan is one line of one colour here, whatever has been driven: the key names one colour for it.
      expect(drawer.querySelector('path.map-route-line--done, path.map-route-line--next')).toBeNull();
      const shapeOrder = Array.from(drawer.querySelectorAll('.leaflet-overlay-pane path')).map((shape) => shape.getAttribute('class').split(' ')[0]);
      expect(shapeOrder.at(-1)).toBe('map-track-line');
      expect(Array.from(drawer.querySelectorAll('.map-stop')).map((stop) => stop.textContent)).toEqual(['S', '1', '2', '3', '4']);
      // The markers still say how far the trip is: stop 1 is done, stop 2 is the next one.
      expect(drawer.querySelector('.map-stop.is-done').textContent).toBe('1');
      expect(drawer.querySelector('.map-stop.is-next').textContent).toBe('2');
      expect(Array.from(drawer.querySelectorAll('.map-key__item')).map((item) => item.textContent)).toEqual([
        'Planned road path', 'Recorded GPS path', 'SStart', '1Home', '2School', '3Stop done', '4Next stop',
      ]);
      // The totals of the plan and the drive to every stop.
      const facts = Object.fromEntries(Array.from(drawer.querySelectorAll('dt')).map((term) => [term.textContent, term.nextElementSibling.textContent]));
      expect(facts).toMatchObject({ 'Planned distance': '8.3 km by road', 'Planned duration': '28 min', 'Stops done': '1 of 4' });
      expect(phaseTitles(drawer)).toEqual(['Phase 1: pick up at homes2 stops', 'Phase 2: drop at schools2 stops']);
      expect(stopLines(drawer)[1]).toBe('2 8 Lake View, Kirulapone | Pickup · 710 m · 2 min from the previous stop | Next stop');
      const events = Array.from(drawer.querySelectorAll('.geofence-event')).map((item) => item.textContent);
      expect(events).toHaveLength(2);
      expect(events[0]).toContain('Approaching');
      expect(events[0]).toContain('420 m away');
      expect(events[1]).toContain('Arrived');
      expect(requests('GET', '/api/admin/trips/7/path')).toHaveLength(1);
      expect(requests('GET', '/api/admin/trips/7/geofence-events')).toHaveLength(1);

      // Closing the drawer returns to the list address, so the Back button works too.
      await press(drawer, 'Close');
      expect(topDialog()).toBeUndefined();
      expect(window.location.hash).toBe('#/live?tab=today');
    });

    it('says so when a trip has no GPS path or geofence events yet', async () => {
      await open('#/live?tab=today&trip=8');
      const drawer = topDialog();
      expect(drawer.textContent).toContain('No GPS path recorded');
      expect(drawer.textContent).toContain('No geofence events');
      expect(drawer.querySelector('path.map-track-line')).toBeNull();
      // The plan of this afternoon trip is still drawn: the school first, then the home.
      expect(drawer.querySelectorAll('path.map-route-line')).toHaveLength(2);
      expect(phaseTitles(drawer)).toEqual(['Phase 1: collect at schools1 stop', 'Phase 2: drop at homes1 stop']);
      expect(stopLines(drawer)).toEqual([
        '1 Royal College | School · 5.4 km · 13 min from the start | To do',
        '2 8 Lake View, Kirulapone | Drop-off · 4.6 km · 11 min from the previous stop | To do',
      ]);
      // A trip that has not started has no next stop.
      expect(drawer.querySelector('.is-next')).toBeNull();
    });

    it('shows a finished trip from the history with every stop done and no next stop', async () => {
      await open('#/live?tab=history&trip=6');
      const drawer = topDialog();
      expect(drawer.querySelectorAll('.stops__item.is-done')).toHaveLength(4);
      expect(drawer.querySelector('.is-next')).toBeNull();
      expect(drawer.querySelectorAll('.map-stop.is-done')).toHaveLength(4);
      expect(drawer.querySelectorAll('path.map-route-line')).toHaveLength(4);
      expect(drawer.querySelector('path.map-route-line--done')).toBeNull();
      expect(drawer.querySelectorAll('path.map-track-line')).toHaveLength(1);
      // A finished trip has no next stop, so the key does not explain one.
      expect(Array.from(drawer.querySelectorAll('.map-key__item')).map((item) => item.textContent)).not.toContain('4Next stop');
      const facts = Object.fromEntries(Array.from(drawer.querySelectorAll('dt')).map((term) => [term.textContent, term.nextElementSibling.textContent]));
      expect(facts).toMatchObject({ 'Planned distance': '8.3 km by road', 'Stops done': '4 of 4' });
    });

    it('says in the trip record when the plan has no road directions', async () => {
      await open('#/live?tab=today&trip=7', {
        'GET /api/admin/trips/7': () => ({ ...backend.data.tripDetail(backend.data.liveTrip), roadBased: false }),
        'GET /api/settings': () => ({ ...backend.data.settings, roadDirections: false }),
      });
      const drawer = topDialog();
      const notice = drawer.querySelector('.route-notice');
      expect(notice.textContent).toContain('Road directions unavailable, showing straight lines.');
      expect(notice.textContent).toContain('Road directions are switched off on the server');
      expect(drawer.querySelectorAll('path.map-route-line--straight')).toHaveLength(4);
      expect(drawer.querySelector('.map-key').textContent).toContain('Straight line between stops');
      const facts = Object.fromEntries(Array.from(drawer.querySelectorAll('dt')).map((term) => [term.textContent, term.nextElementSibling.textContent]));
      expect(facts['Planned distance']).toBe('8.3 km in straight lines');
    });

    it('filters the history by date range and status, and refuses a range that ends before it starts', async () => {
      await open('#/live?tab=history');
      const first = lastRequest('GET', '/api/admin/trips').query;
      expect(first.from < first.to).toBe(true);
      expect(first.status).toBeUndefined();

      pick(labelled(page(), 'Status'), 'COMPLETED');
      await flush(8);
      expect(lastRequest('GET', '/api/admin/trips').query).toEqual({ ...first, status: 'COMPLETED' });
      expect(rowsOf('Trip history')).toHaveLength(1);

      const before = requests('GET', '/api/admin/trips').length;
      pick(labelled(page(), 'From'), '2999-01-01');
      await flush(8);
      expect(page().querySelector('.filter-bar__problem').textContent).toContain('The start date must be on or before the end date.');
      expect(requests('GET', '/api/admin/trips')).toHaveLength(before);
    });

    it('shows the server\'s message when it refuses the dates of the history', async () => {
      let refuse = false;
      await open('#/live?tab=history', {
        'GET /api/admin/trips': () => (refuse ? errorResponse(400, 'The start date must be on or before the end date.') : [backend.data.completedTrip]),
      });
      expect(rowsOf('Trip history')).toHaveLength(1);

      // The page's own check passes these dates; the server applies its rule and answers 400.
      refuse = true;
      pick(labelled(page(), 'Status'), 'COMPLETED');
      await flush(8);

      const error = page().querySelector('.state--error');
      expect(error.getAttribute('role')).toBe('alert');
      expect(error.textContent).toContain('The server did not accept this request');
      expect(error.textContent).toContain('The start date must be on or before the end date.');
      expect(buttonByText(error, 'Retry')).toBeUndefined();
      expect(rowsOf('Trip history')).toHaveLength(0);

      // Changing the filter asks again.
      refuse = false;
      pick(labelled(page(), 'Status'), '');
      await flush(8);
      expect(rowsOf('Trip history')).toHaveLength(1);
      expect(page().querySelector('.state--error')).toBeNull();
    });

    it('refreshes over REST when the live connection comes back', async () => {
      await open('#/live');
      const client = goLive();
      expect(root.querySelector('.connection').textContent).toContain('Live');

      client.connected = false;
      client.config.onWebSocketClose();
      expect(root.querySelector('.connection').textContent).toContain('Reconnecting');

      const before = requests('GET', '/api/admin/trips/live').length;
      client.connected = true;
      client.config.onConnect();
      await flush(8);
      expect(root.querySelector('.connection').textContent).toContain('Live');
      expect(requests('GET', '/api/admin/trips/live').length).toBe(before + 1);
    });
  });

  // ---------------------------------------------------------------- students

  describe('Students', () => {
    it('searches and filters the table', async () => {
      await open('#/students');
      expect(rowsOf('Students')).toHaveLength(3);
      expect(page().querySelector('.result-count').textContent).toBe('3 students');

      type(labelled(page(), 'Search students'), 'kavin');
      expect(rowsOf('Students')).toHaveLength(1);
      expect(page().querySelector('.result-count').textContent).toBe('Showing 1 of 3 students');

      type(labelled(page(), 'Search students'), '');
      pick(labelled(page(), 'Assignment'), 'UNASSIGNED');
      expect(rowsOf('Students')).toHaveLength(1);
      expect(rowsOf('Students')[0].textContent).toContain('Unassigned');

      pick(labelled(page(), 'Assignment'), '');
      const schools = Array.from(labelled(page(), 'School').options).map((option) => option.textContent);
      expect(schools).toEqual(['All schools', 'Royal College', 'Visakha Vidyalaya']);
      pick(labelled(page(), 'School'), '2');
      expect(rowsOf('Students').map((row) => row.getAttribute('aria-label'))).toEqual(['Open Sanuli Perera']);

      type(labelled(page(), 'Search students'), 'nobody');
      expect(page().querySelector('.state--empty').textContent).toContain('No students match');
    });

    it('opens a student from the table and closes back to the list', async () => {
      await open('#/students');
      rowLabelled('Open Sanuli Perera').click();
      await flush(8);

      expect(window.location.hash).toBe('#/students/10');
      expect(titleOf(topDialog())).toBe('Student');
      expect(rowLabelled('Open Sanuli Perera').getAttribute('aria-current')).toBe('true');

      document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
      await flush(8);
      expect(topDialog()).toBeUndefined();
      expect(window.location.hash).toBe('#/students');
    });

    it('reassigns a student: the dialog says it is audited, lists drivers who can take the student, and needs a reason', async () => {
      await open('#/students/10', {
        'POST /api/admin/assignments/reassign': () => ({ ...backend.data.assignments[0], id: 102, driverId: 4, driverName: 'Asanka Fernando' }),
      });

      await press(topDialog(), 'Reassign to another driver');

      const dialog = topDialog();
      expect(titleOf(dialog)).toBe('Reassign Sanuli Perera?');
      expect(dialog.textContent).toContain('Exceptional, audited action');
      expect(dialog.textContent).toContain('recorded in the audit trail with your name and reason');
      expect(lastRequest('GET', '/api/admin/drivers').query).toEqual({ status: 'APPROVED' });
      // Ruwan is the current driver and Nimal is suspended, so only Asanka can take the student.
      const choices = Array.from(field('newDriverId').options).map((option) => option.textContent);
      expect(choices).toEqual(['Choose a driver', 'Asanka Fernando · WP KX-3310 · 13 free seats · standby']);

      await confirm();
      expect(errorsOf(dialog)).toEqual(['Choose the new driver', 'Enter a reason']);
      expect(requests('POST', '/api/admin/assignments/reassign')).toHaveLength(0);

      type(field('newDriverId'), '4');
      type(field('reason'), '  Driver is on leave ');
      await confirm();

      expect(lastRequest('POST', '/api/admin/assignments/reassign').body).toEqual({ studentId: 10, newDriverId: 4, reason: 'Driver is on leave' });
      expect(toasts()).toContain('Sanuli Perera now rides with Asanka Fernando. The change is in the audit trail.');
      expect(titleOf(topDialog())).toBe('Student');
      // The list and the open student were read again.
      expect(requests('GET', '/api/admin/students')).toHaveLength(2);
      expect(requests('GET', '/api/admin/students/10')).toHaveLength(2);
    });

    it('offers to assign a driver to a student who has none', async () => {
      await open('#/students/12');
      expect(topDialog().textContent).toContain('Not assigned to a driver');

      await press(topDialog(), 'Assign a driver');

      expect(titleOf(topDialog())).toBe(`Assign a driver to ${HOSTILE}?`);
      expect(topDialog().querySelector('img')).toBeNull();
      const choices = Array.from(field('newDriverId').options).map((option) => option.textContent);
      expect(choices).toEqual(['Choose a driver', 'Asanka Fernando · WP KX-3310 · 13 free seats · standby', 'Ruwan Jayasinghe · WP NB-4521 · 10 free seats']);
    });

    it('ends an assignment only with a reason, and shows a server refusal inside the dialog', async () => {
      let attempts = 0;
      await open('#/students/10', {
        'POST /api/admin/assignments/100/end': () => {
          attempts += 1;
          return attempts === 1 ? errorResponse(409, 'The assignment has already ended') : { ...backend.data.assignments[0], status: 'ENDED' };
        },
      });

      await press(topDialog(), 'End assignment');
      const dialog = topDialog();
      expect(titleOf(dialog)).toBe("End Sanuli Perera's assignment?");
      await confirm();
      expect(errorsOf(dialog)).toEqual(['Enter a reason']);
      expect(attempts).toBe(0);

      type(field('reason'), 'Family moved away');
      await confirm();
      expect(dialog.querySelector('.form__error').textContent).toBe('The assignment has already ended');
      expect(titleOf(topDialog())).toBe("End Sanuli Perera's assignment?");
      expect(dialog.querySelector('button[type="submit"]').disabled).toBe(false);

      await confirm();
      expect(lastRequest('POST', '/api/admin/assignments/100/end').body).toEqual({ reason: 'Family moved away' });
      expect(toasts()).toContain("Sanuli Perera's assignment has ended.");
      expect(titleOf(topDialog())).toBe('Student');
    });
  });

  // ----------------------------------------------------------------- parents

  describe('Parents', () => {
    it('shows the children and invoices of a parent', async () => {
      await open('#/parents/5');
      const drawer = topDialog();
      expect(Array.from(drawer.querySelectorAll('a.person__name')).map((link) => link.getAttribute('href'))).toEqual(['#/students/10', '#/students/11']);
      expect(rowsOf('Invoices of Kamal Perera', drawer)).toHaveLength(2);
      expect(drawer.textContent).toContain('LKR 11,880.00');
    });

    it('disables an account after a confirmation', async () => {
      await open('#/parents/5', { 'PUT /api/admin/parents/5/status': () => ({ ...backend.data.parents[0], status: 'DISABLED' }) });

      await press(topDialog(), 'Disable account');
      const dialog = topDialog();
      expect(titleOf(dialog)).toBe("Disable Kamal Perera's account?");
      expect(dialog.textContent).toContain('will not be able to sign in to the mobile app');
      expect(requests('PUT', '/api/admin/parents/5/status')).toHaveLength(0);
      // Nothing to type, so the dialog starts on Cancel.
      expect(document.activeElement.textContent.trim()).toBe('Cancel');

      await confirm();

      expect(lastRequest('PUT', '/api/admin/parents/5/status').body).toEqual({ status: 'DISABLED' });
      expect(toasts()).toContain("Kamal Perera's account is disabled.");
      expect(requests('GET', '/api/admin/parents/5')).toHaveLength(2);
    });

    it('cancelling the confirmation changes nothing', async () => {
      await open('#/parents/5');
      await press(topDialog(), 'Disable account');
      await press(topDialog(), 'Cancel');
      expect(titleOf(topDialog())).toBe('Parent');
      expect(requests('PUT', '/api/admin/parents/5/status')).toHaveLength(0);
    });

    it('enables a disabled account', async () => {
      await open('#/parents/6', { 'PUT /api/admin/parents/6/status': () => ({ ...backend.data.parents[1], status: 'ACTIVE' }) });
      expect(topDialog().textContent).toContain('This account is disabled');

      await press(topDialog(), 'Enable account');
      await confirm();

      expect(lastRequest('PUT', '/api/admin/parents/6/status').body).toEqual({ status: 'ACTIVE' });
      expect(toasts()).toContain("Dilani Fernando's account is enabled.");
    });

    it('filters by account status and searches', async () => {
      await open('#/parents');
      pick(labelled(page(), 'Account'), 'DISABLED');
      expect(rowsOf('Parents').map((row) => row.getAttribute('aria-label'))).toEqual(['Open Dilani Fernando']);
      pick(labelled(page(), 'Account'), '');
      type(labelled(page(), 'Search parents'), 'kamal@');
      expect(rowsOf('Parents').map((row) => row.getAttribute('aria-label'))).toEqual(['Open Kamal Perera']);
    });
  });

  // ----------------------------------------------------------------- drivers

  describe('Drivers and vehicles', () => {
    it('shows seats used against capacity, the rating and the suspended flag, and filters the table', async () => {
      await open('#/drivers');

      const ruwan = rowLabelled('Open Ruwan Jayasinghe').textContent;
      expect(ruwan).toContain('Morning: 2 of 12');
      expect(ruwan).toContain('Afternoon: 2 of 12');
      expect(ruwan).toContain('4.5 (2 ratings)');
      expect(ruwan).toContain('Approved');
      const nimal = rowLabelled('Open Nimal Silva').textContent;
      expect(nimal).toContain('Suspended');
      expect(nimal).toContain('Standby');
      expect(nimal).toContain('Maintenance');
      expect(rowLabelled('Open Sunil Bandara').textContent).toContain('Under review');

      pick(labelled(page(), 'Show'), 'STANDBY');
      expect(rowsOf('Drivers and vehicles')).toHaveLength(2);
      expect(page().querySelector('.result-count').textContent).toBe('Showing 2 of 4 drivers');
      type(labelled(page(), 'Search drivers'), 'coaster');
      expect(rowsOf('Drivers and vehicles').map((row) => row.getAttribute('aria-label'))).toEqual(['Open Nimal Silva']);
    });

    it('shows a driver with assignments and reviews', async () => {
      await open('#/drivers/1');
      const drawer = topDialog();
      expect(rowsOf('Assignments of Ruwan Jayasinghe', drawer)).toHaveLength(2);
      expect(drawer.textContent).toContain('Always on time.');
      expect(drawer.textContent).toContain(HOSTILE);
      expect(drawer.querySelector('img')).toBeNull();
      expect(drawer.textContent).toContain('1 of 5 documents approved, 1 rejected, 2 awaiting review. Not uploaded yet: Vehicle registration.');
      expect(buttonByText(drawer, 'Review documents').getAttribute('href')).toBe('#/verification/1');
    });

    it('suspends a driver only with a reason', async () => {
      await open('#/drivers/1', { 'POST /api/admin/drivers/1/suspend': () => ({ ...backend.data.drivers[0], suspended: true, suspensionReason: 'Unsafe driving reported' }) });

      await press(topDialog(), 'Suspend driver');
      const dialog = topDialog();
      expect(titleOf(dialog)).toBe('Suspend Ruwan Jayasinghe?');
      await confirm();
      expect(errorsOf(dialog)).toEqual(['Enter a reason']);
      expect(requests('POST', '/api/admin/drivers/1/suspend')).toHaveLength(0);

      type(field('reason'), 'Unsafe driving reported');
      await confirm();

      expect(lastRequest('POST', '/api/admin/drivers/1/suspend').body).toEqual({ reason: 'Unsafe driving reported' });
      expect(toasts()).toContain('Ruwan Jayasinghe is suspended.');
      expect(titleOf(topDialog())).toBe('Driver');
      expect(requests('GET', '/api/admin/drivers/1')).toHaveLength(2);
    });

    it('reinstates a suspended driver after a confirmation', async () => {
      await open('#/drivers/3', { 'POST /api/admin/drivers/3/reinstate': () => ({ ...backend.data.drivers[2], suspended: false }) });
      const drawer = topDialog();
      expect(drawer.querySelector('.banner--danger').textContent).toContain(`Reason: ${HOSTILE}`);
      expect(buttonByText(drawer, 'Suspend driver')).toBeUndefined();

      await press(drawer, 'Reinstate driver');
      expect(titleOf(topDialog())).toBe('Reinstate Nimal Silva?');
      await confirm();

      expect(requests('POST', '/api/admin/drivers/3/reinstate')).toHaveLength(1);
      expect(toasts()).toContain('Nimal Silva is reinstated.');
    });

    it('switches standby on and off', async () => {
      await open('#/drivers/1', { 'PUT /api/admin/drivers/1/standby': () => ({ ...backend.data.drivers[0], standby: true }) });
      await press(topDialog(), 'Mark as standby driver');
      expect(lastRequest('PUT', '/api/admin/drivers/1/standby').query).toEqual({ value: 'true' });
      expect(toasts()).toContain('Ruwan Jayasinghe is now a standby driver.');
    });

    it('removes a driver from standby', async () => {
      await open('#/drivers/4', { 'PUT /api/admin/drivers/4/standby': () => ({ ...backend.data.drivers[3], standby: false }) });
      await press(topDialog(), 'Remove from standby');
      expect(lastRequest('PUT', '/api/admin/drivers/4/standby').query).toEqual({ value: 'false' });
      expect(toasts()).toContain('Asanka Fernando is no longer a standby driver.');
    });

    it('edits the vehicle and shows server field errors under the matching inputs', async () => {
      let attempts = 0;
      await open('#/drivers/1', {
        'PUT /api/admin/drivers/1/vehicle': ({ body }) => {
          attempts += 1;
          return attempts === 1 ? errorResponse(400, 'Validation failed', { capacity: 'Capacity cannot be lower than the seats in use' }) : { ...backend.data.drivers[0].vehicle, ...body };
        },
      });

      await press(topDialog(), 'Edit vehicle');
      const dialog = topDialog();
      expect(titleOf(dialog)).toBe('Edit the vehicle of Ruwan Jayasinghe');
      expect(field('registrationNo').value).toBe('WP NB-4521');
      expect(field('airConditioned').checked).toBe(true);

      type(field('registrationNo'), '');
      type(field('capacity'), '0');
      await confirm();
      expect(errorsOf(dialog)).toEqual(['Enter the number plate', 'Must be at least 1']);
      expect(attempts).toBe(0);

      type(field('registrationNo'), 'WP NB-4521');
      type(field('capacity'), '1');
      await confirm();
      expect(dialog.querySelector('.form__error').textContent).toBe('Validation failed');
      expect(errorsOf(dialog)).toEqual(['Capacity cannot be lower than the seats in use']);
      expect(field('capacity').getAttribute('aria-invalid')).toBe('true');

      type(field('capacity'), '14');
      field('femaleAttendant').click();
      await confirm();

      expect(lastRequest('PUT', '/api/admin/drivers/1/vehicle').body).toEqual({
        registrationNo: 'WP NB-4521', model: 'Toyota HiAce', modelYear: 2019, capacity: 14, airConditioned: true, femaleAttendant: false, status: 'ACTIVE',
      });
      expect(toasts()).toContain('Vehicle WP NB-4521 saved.');
      expect(titleOf(topDialog())).toBe('Driver');
    });
  });

  // ------------------------------------------------------------ verification

  describe('Verification', () => {
    it('shows the queue of drivers under review and switches to another status', async () => {
      await open('#/verification');
      expect(lastRequest('GET', '/api/admin/drivers').query).toEqual({ status: 'UNDER_REVIEW' });
      expect(page().textContent).toContain('Sunil Bandara');

      pick(labelled(page(), 'Show'), 'APPROVED');
      await flush(8);
      expect(lastRequest('GET', '/api/admin/drivers').query).toEqual({ status: 'APPROVED' });
      expect(page().textContent).toContain('Ruwan Jayasinghe');
      expect(page().textContent).not.toContain('Sunil Bandara');
    });
  });

  // ------------------------------------------------------------------ routes

  describe('Routes and schools', () => {
    const stopNames = () => Array.from(page().querySelectorAll('.stops--editable .stops__name')).map((name) => name.textContent);
    const routeMap = () => page().querySelector('[aria-label="Map of the selected route with geofences"]');
    const facts = () => Object.fromEntries(Array.from(page().querySelectorAll('.split__list dt')).map((term) => [term.textContent, term.nextElementSibling.textContent]));
    const stopsOnMap = () => Array.from(routeMap().querySelectorAll('.map-stop')).map((stop) => stop.textContent);

    // The roads the (fake) server answers with for another order: each has five points.
    const road = (from, to) => [0, 0.25, 0.5, 0.75, 1].map((part) => [
      Math.round((from.latitude + (to.latitude - from.latitude) * part + (part > 0 && part < 1 ? 0.002 : 0)) * 1e5) / 1e5,
      Math.round((from.longitude + (to.longitude - from.longitude) * part) * 1e5) / 1e5,
    ]);

    /** The morning route as the server returns it for an order of stop ids: fresh legs and paths. */
    function routeInOrder(stopIds, changes = {}) {
      const saved = backend.data.routes[0];
      const ordered = [saved.stops[0], ...stopIds.map((id) => saved.stops.find((stop) => stop.id === id))];
      const stops = ordered.map((stop, index) =>
        index === 0 ? stop : { ...stop, stopOrder: index, distanceFromPreviousKm: 1.5, minutesFromPrevious: 4, path: encodePolyline(road(ordered[index - 1], stop)) },
      );
      return { ...saved, totalDistanceKm: 6, estimatedMinutes: 22, ...changes, stops };
    }

    const roadsInOrder = (route) => route.stops.slice(1).map((stop, index) => road(route.stops[index], stop));

    it('draws the route along the roads, with the stops numbered in driving order under their two phases', async () => {
      const polyline = vi.spyOn(L, 'polyline');
      await open('#/routes');

      expect(stopNames()).toEqual(['Driver start point', 'Sanuli Perera', HOSTILE, 'Visakha Vidyalaya', 'Royal College']);
      // Morning: every home, then the schools.
      const summary = page().querySelector('.route-summary');
      expect(summary.textContent).toBe('Morning route: the driver goes to every home first, then to the schools.');
      expect(summary.classList.contains('route-summary--morning')).toBe(true);
      expect(phaseTitles(page())).toEqual(['Start', 'Phase 1: pick up at homes2 stops', 'Phase 2: drop at schools2 stops']);
      // Every stop says how far and how long the drive from the stop before it is.
      expect(stopLines(page())).toEqual([
        "S Driver start point | Driver's home point | Fixed",
        '1 Sanuli Perera | Pickup · 1.6 km · 4 min from the start',
        `2 ${HOSTILE} | Pickup · 710 m · 2 min from the previous stop`,
        '3 Visakha Vidyalaya | School · 3.9 km · 9 min from the previous stop',
        '4 Royal College | School · 2.1 km · 5 min from the previous stop',
      ]);
      expect(facts()).toMatchObject({ 'Route length': '8.3 km by road', 'Estimated time': '28 min', Order: 'Optimised' });
      expect(page().querySelector('.split__list').textContent).toContain('The estimated time is driving at 25 km/h plus 2 minutes at each stop.');
      expect(page().querySelector('.route-notice')).toBeNull();

      // The map: numbered stops and one line per leg that follows the road point by point.
      expect(stopsOnMap()).toEqual(['S', '1', '2', '3', '4']);
      expect(routeMap().querySelectorAll('path.map-route-line')).toHaveLength(4);
      expect(routeMap().querySelectorAll('path.map-route-edge')).toHaveLength(1);
      expect(routeMap().querySelector('path.map-route-line--straight')).toBeNull();
      const legs = drawnLegs(polyline, 4);
      expect(legs).toEqual([ROADS.homeToTemple, ROADS.templeToLake, ROADS.lakeToVisakha, ROADS.visakhaToRoyal]);
      // Far more points than the five stops: the line is the road, not stop-to-stop.
      expect(legs.flat().length).toBe(14);
      expect(Array.from(page().querySelectorAll('.map-key__item')).map((item) => item.textContent)).toEqual(['SStart', '1Home (pickup)', '2School', 'Planned road path', 'Geofence']);
      // One pickup geofence and two school geofences belong to this route.
      expect(routeMap().querySelectorAll('path.map-fence')).toHaveLength(3);
      expect(page().querySelector('img[src="x"]')).toBeNull();
    });

    it('switches to the afternoon route, which goes the other way round: schools, then homes', async () => {
      const polyline = vi.spyOn(L, 'polyline');
      await open('#/routes');
      await press(page(), 'Afternoon');

      expect(stopNames()).toEqual(['Driver start point', 'Royal College', 'Kavin Perera']);
      const summary = page().querySelector('.route-summary');
      expect(summary.textContent).toBe('Afternoon route: the driver collects at the schools first, then goes to every home.');
      expect(summary.classList.contains('route-summary--afternoon')).toBe(true);
      expect(phaseTitles(page())).toEqual(['Start', 'Phase 1: collect at schools1 stop', 'Phase 2: drop at homes1 stop']);
      expect(stopLines(page()).slice(1)).toEqual([
        '1 Royal College | School · 5.4 km · 13 min from the start',
        '2 Kavin Perera | Drop-off · 4.6 km · 11 min from the previous stop',
      ]);
      expect(page().textContent).toContain('Set manually');
      expect(page().querySelector('.map-key').textContent).toContain('Home (drop-off)');
      expect(buttonByText(page(), 'Afternoon').getAttribute('aria-pressed')).toBe('true');
      expect(drawnLegs(polyline, 2)).toEqual([ROADS.homeToRoyal, ROADS.royalToLake]);
      expect(stopsOnMap()).toEqual(['S', '1', '2']);
    });

    it('says so and draws straight lines from stop to stop when the server had no road directions', async () => {
      const polyline = vi.spyOn(L, 'polyline');
      await open('#/routes', {
        'GET /api/admin/routes': () => backend.data.routes.map((route) => ({ ...route, roadBased: false, stops: route.stops.map((stop) => ({ ...stop, path: null })) })),
      });

      const notice = page().querySelector('.split__list .route-notice');
      expect(notice.getAttribute('role')).toBe('note');
      expect(notice.textContent).toContain('Road directions unavailable, showing straight lines.');
      expect(notice.textContent).toContain('The routing server could not be reached, so the distances and times are straight-line estimates.');
      expect(facts()['Route length']).toBe('8.3 km in straight lines');
      expect(routeMap().querySelectorAll('path.map-route-line.map-route-line--straight')).toHaveLength(4);
      expect(routeMap().querySelector('path.map-route-edge')).toBeNull();
      // The line follows the stops exactly: two points per leg, each a stop's position.
      expect(drawnLegs(polyline, 4)).toEqual([
        [[6.8649, 79.8997], [6.872, 79.889]],
        [[6.872, 79.889], [6.876, 79.885]],
        [[6.876, 79.885], [6.8892, 79.8571]],
        [[6.8892, 79.8571], [6.9049, 79.8612]],
      ]);
      expect(page().querySelector('.map-key').textContent).toContain('Straight line between stops');
      // Everything else works the same: the stops, their legs and the reordering.
      expect(stopLines(page())[1]).toBe('1 Sanuli Perera | Pickup · 1.6 km · 4 min from the start');
      expect(buttonByText(page(), 'Move Sanuli Perera down').disabled).toBe(false);
      expect(buttonByText(page(), 'Re-optimise').disabled).toBe(false);
    });

    it('names the reason when road directions are switched off on the server', async () => {
      await open('#/routes', {
        'GET /api/admin/routes': () => backend.data.routes.map((route) => ({ ...route, roadBased: false })),
        'GET /api/settings': () => ({ ...backend.data.settings, roadDirections: false }),
      });
      expect(page().querySelector('.route-notice').textContent).toContain('Road directions are switched off on the server');
      // A path sent with such a route is not drawn as a road.
      expect(routeMap().querySelectorAll('path.map-route-line--straight')).toHaveLength(4);
    });

    it('moves a stop inside its phase only, and saves the new order; the map is redrawn from the roads the server returns', async () => {
      const polyline = vi.spyOn(L, 'polyline');
      await open('#/routes', {
        'PUT /api/admin/routes/1/order': ({ body }) => routeInOrder(body.stopIds, { manualOrder: true }),
      });
      expect(buttonByText(page(), 'Save order').disabled).toBe(true);
      // The fixed start cannot move, and the first movable stop cannot go above it.
      expect(buttonByText(page(), 'Move Driver start point up')).toBeUndefined();
      expect(buttonByText(page(), 'Move Sanuli Perera up').disabled).toBe(true);
      expect(buttonByText(page(), 'Move Royal College down').disabled).toBe(true);
      // A home never passes a school: the last home cannot go down, the first school cannot go up.
      expect(buttonByText(page(), `Move ${HOSTILE} down`).disabled).toBe(true);
      expect(buttonByText(page(), 'Move Visakha Vidyalaya up').disabled).toBe(true);

      await press(page(), 'Move Sanuli Perera down');

      expect(stopNames()).toEqual(['Driver start point', HOSTILE, 'Sanuli Perera', 'Visakha Vidyalaya', 'Royal College']);
      expect(page().textContent).toContain('Unsaved order');
      expect(page().querySelector('[role="status"].visually-hidden').textContent).toBe('Sanuli Perera moved to position 2 of 4.');
      expect(buttonByText(page(), 'Save order').disabled).toBe(false);
      // Sanuli is now the last home and stays above the schools.
      expect(buttonByText(page(), 'Move Sanuli Perera down').disabled).toBe(true);
      expect(phaseTitles(page())).toEqual(['Start', 'Phase 1: pick up at homes2 stops', 'Phase 2: drop at schools2 stops']);
      // Until it is saved the new order is joined by straight lines, renumbered, without leg figures.
      expect(stopsOnMap()).toEqual(['S', '1', '2', '3', '4']);
      expect(routeMap().querySelectorAll('path.map-route-line--straight')).toHaveLength(4);
      expect(drawnLegs(polyline, 4)).toEqual([
        [[6.8649, 79.8997], [6.876, 79.885]],
        [[6.876, 79.885], [6.872, 79.889]],
        [[6.872, 79.889], [6.8892, 79.8571]],
        [[6.8892, 79.8571], [6.9049, 79.8612]],
      ]);
      expect(stopLines(page())[2]).toBe('2 Sanuli Perera | Pickup');
      expect(page().querySelector('.map-key').textContent).toContain('Straight line between stops');

      await press(page(), 'Save order');

      expect(lastRequest('PUT', '/api/admin/routes/1/order').body).toEqual({ stopIds: [3, 2, 4, 5] });
      expect(toasts()).toContain('Stop order saved.');
      expect(page().textContent).not.toContain('Unsaved order');
      expect(facts()).toMatchObject({ 'Route length': '6.0 km by road', 'Estimated time': '22 min', Order: 'Set manually' });
      expect(buttonByText(page(), 'Save order').disabled).toBe(true);
      // The map follows the roads of the saved order, and the stops show the new legs.
      expect(routeMap().querySelector('path.map-route-line--straight')).toBeNull();
      expect(routeMap().querySelectorAll('path.map-route-line')).toHaveLength(4);
      expect(drawnLegs(polyline, 4)).toEqual(roadsInOrder(routeInOrder([3, 2, 4, 5])));
      expect(stopLines(page())[2]).toBe('2 Sanuli Perera | Pickup · 1.5 km · 4 min from the previous stop');
      expect(page().querySelector('.map-key').textContent).toContain('Planned road path');
    });

    it("shows the server's message when it refuses an order, and Discard puts the saved order and its road path back", async () => {
      const polyline = vi.spyOn(L, 'polyline');
      await open('#/routes', {
        'PUT /api/admin/routes/1/order': () => errorResponse(400, 'The stop list does not match this route. Refresh and try again.'),
      });

      await press(page(), 'Move Royal College up');
      expect(stopNames()).toEqual(['Driver start point', 'Sanuli Perera', HOSTILE, 'Royal College', 'Visakha Vidyalaya']);
      await press(page(), 'Save order');

      const refusal = page().querySelector('.split__list .form__error');
      expect(refusal.hidden).toBe(false);
      expect(refusal.getAttribute('role')).toBe('alert');
      expect(refusal.textContent).toBe('The stop list does not match this route. Refresh and try again.');
      expect(page().textContent).toContain('Unsaved order');
      expect(routeMap().querySelectorAll('path.map-route-line--straight')).toHaveLength(4);

      await press(page(), 'Discard changes');
      expect(stopNames()).toEqual(['Driver start point', 'Sanuli Perera', HOSTILE, 'Visakha Vidyalaya', 'Royal College']);
      expect(refusal.hidden).toBe(true);
      expect(page().textContent).not.toContain('Unsaved order');
      expect(routeMap().querySelector('path.map-route-line--straight')).toBeNull();
      expect(drawnLegs(polyline, 4)).toEqual([ROADS.homeToTemple, ROADS.templeToLake, ROADS.lakeToVisakha, ROADS.visakhaToRoyal]);
    });

    it('asks before unsaved moves are thrown away by showing another route', async () => {
      await open('#/routes');
      await press(page(), 'Move Sanuli Perera down');

      await press(page(), 'Afternoon');
      expect(titleOf(topDialog())).toBe('Discard the unsaved stop order?');
      await press(topDialog(), 'Keep editing');
      expect(page().textContent).toContain('Unsaved order');
      expect(buttonByText(page(), 'Morning').getAttribute('aria-pressed')).toBe('true');

      await press(page(), 'Afternoon');
      await confirm();
      expect(stopNames()).toEqual(['Driver start point', 'Royal College', 'Kavin Perera']);
    });

    it('re-optimises a route after a confirmation and draws the road path of the order the server chose', async () => {
      const polyline = vi.spyOn(L, 'polyline');
      await open('#/routes', {
        'GET /api/admin/routes': () => [routeInOrder([3, 2, 5, 4], { manualOrder: true, totalDistanceKm: 9.4 }), backend.data.routes[1]],
        'POST /api/admin/routes/1/optimise': () => routeInOrder([2, 3, 4, 5], { manualOrder: false, totalDistanceKm: 6.8, estimatedMinutes: 24 }),
      });
      expect(stopNames()).toEqual(['Driver start point', HOSTILE, 'Sanuli Perera', 'Royal College', 'Visakha Vidyalaya']);
      expect(facts()).toMatchObject({ 'Route length': '9.4 km by road', Order: 'Set manually' });

      await press(page(), 'Re-optimise');
      expect(titleOf(topDialog())).toBe('Re-optimise this route?');
      expect(requests('POST', '/api/admin/routes/1/optimise')).toHaveLength(0);
      await confirm();

      expect(requests('POST', '/api/admin/routes/1/optimise')).toHaveLength(1);
      expect(toasts()).toContain('Route re-optimised.');
      expect(stopNames()).toEqual(['Driver start point', 'Sanuli Perera', HOSTILE, 'Visakha Vidyalaya', 'Royal College']);
      expect(facts()).toMatchObject({ 'Route length': '6.8 km by road', 'Estimated time': '24 min', Order: 'Optimised' });
      expect(stopsOnMap()).toEqual(['S', '1', '2', '3', '4']);
      expect(routeMap().querySelector('path.map-route-line--straight')).toBeNull();
      expect(drawnLegs(polyline, 4)).toEqual(roadsInOrder(routeInOrder([2, 3, 4, 5])));
    });

    it('flags a saved order that mixes homes and schools, and offers Re-optimise instead of moves', async () => {
      await open('#/routes', {
        'GET /api/admin/routes': () => [routeInOrder([2, 4, 3, 5], { manualOrder: true }), backend.data.routes[1]],
      });

      expect(stopNames()).toEqual(['Driver start point', 'Sanuli Perera', 'Visakha Vidyalaya', HOSTILE, 'Royal College']);
      expect(page().querySelector('.split__list').textContent).toContain('Homes and schools are mixed');
      // The headings repeat, so the mixing is visible in the list itself.
      expect(phaseTitles(page())).toEqual(['Start', 'Phase 1: pick up at homes1 stop', 'Phase 2: drop at schools1 stop', 'Phase 1: pick up at homes1 stop', 'Phase 2: drop at schools1 stop']);
      const moves = Array.from(page().querySelectorAll('.stops__moves button'));
      expect(moves).toHaveLength(8);
      expect(moves.every((move) => move.disabled)).toBe(true);
      expect(buttonByText(page(), 'Re-optimise').disabled).toBe(false);
      // The saved order is still drawn along its roads.
      expect(routeMap().querySelectorAll('path.map-route-line')).toHaveLength(4);
      expect(routeMap().querySelector('path.map-route-line--straight')).toBeNull();
    });

    it('shows two children of one home as one marker that carries both numbers', async () => {
      await open('#/routes', {
        'GET /api/admin/routes': () => {
          const route = backend.data.routes[0];
          // The second child lives where the first does: the server sends a path of one point and 0 km.
          const sibling = { ...route.stops[2], latitude: route.stops[1].latitude, longitude: route.stops[1].longitude, distanceFromPreviousKm: 0, minutesFromPrevious: 0, path: encodePolyline([[route.stops[1].latitude, route.stops[1].longitude]]) };
          return [{ ...route, stops: [route.stops[0], route.stops[1], sibling, route.stops[3], route.stops[4]] }, backend.data.routes[1]];
        },
      });

      expect(stopsOnMap()).toEqual(['S', '1–2', '3', '4']);
      expect(stopLines(page())[2]).toBe(`2 ${HOSTILE} | Pickup · same place as the previous stop`);
      // No line leads from a place to itself.
      expect(routeMap().querySelectorAll('path.map-route-line')).toHaveLength(3);
      expect(page().querySelector('img[src="x"]')).toBeNull();
    });

    it('lists the schools with their bell times and draws their geofences', async () => {
      await open('#/routes?tab=schools');
      const rows = rowsOf('Schools');
      expect(rows).toHaveLength(2);
      expect(rows[0].textContent).toContain('Royal College');
      expect(rows[0].textContent).toContain('07:30');
      expect(rows[0].textContent).toContain('13:30');
      const schoolMap = page().querySelector('[aria-label="Map of schools with their geofences"]');
      expect(schoolMap.querySelectorAll('path.map-fence--school')).toHaveLength(2);
      expect(schoolMap.querySelectorAll('.map-point')).toHaveLength(2);
    });

    it('adds a school whose location is chosen by clicking the map', async () => {
      await open('#/routes?tab=schools', { 'POST /api/admin/schools': ({ body }) => ({ id: 3, ...body }) });

      await press(page(), 'Add school');
      const dialog = topDialog();
      expect(titleOf(dialog)).toBe('Add a school');
      await confirm();
      expect(errorsOf(dialog)).toEqual(['Enter the school name', 'Click the map to choose the location', 'Click the map to choose the location']);
      expect(requests('POST', '/api/admin/schools')).toHaveLength(0);

      dialog.querySelector('.map__canvas').dispatchEvent(new MouseEvent('click', { bubbles: true, clientX: 0, clientY: 0 }));
      const latitude = Number(field('latitude').value);
      const longitude = Number(field('longitude').value);
      expect(latitude).toBeCloseTo(6.9, 1);
      expect(longitude).toBeCloseTo(79.88, 1);
      expect(dialog.querySelector('img.leaflet-marker-icon')).not.toBeNull();
      expect(errorsOf(dialog)).toEqual(['Enter the school name']);

      type(field('name'), '  Ananda College ');
      type(field('address'), 'Maradana Road, Colombo 10');
      type(field('morningBell'), '07:30');
      type(field('afternoonClose'), '13:30');
      await confirm();

      expect(lastRequest('POST', '/api/admin/schools').body).toEqual({
        name: 'Ananda College', address: 'Maradana Road, Colombo 10', latitude, longitude, morningBell: '07:30:00', afternoonClose: '13:30:00',
      });
      expect(toasts()).toContain('Ananda College added.');
      expect(topDialog()).toBeUndefined();
      expect(requests('GET', '/api/schools')).toHaveLength(2);
    });

    it('edits a school', async () => {
      await open('#/routes?tab=schools', { 'PUT /api/admin/schools/1': ({ body }) => ({ id: 1, ...body }) });

      await press(page(), 'Edit Royal College');
      expect(titleOf(topDialog())).toBe('Edit Royal College');
      expect(field('name').value).toBe('Royal College');
      expect(field('morningBell').value).toBe('07:30');
      expect(topDialog().querySelector('img.leaflet-marker-icon')).not.toBeNull();

      type(field('morningBell'), '07:45');
      await confirm();

      expect(lastRequest('PUT', '/api/admin/schools/1').body).toEqual({
        name: 'Royal College', address: 'Rajakeeya Mawatha, Colombo 07', latitude: 6.9049, longitude: 79.8612, morningBell: '07:45:00', afternoonClose: '13:30:00',
      });
      expect(toasts()).toContain('Royal College saved.');
    });
  });

  // ------------------------------------------------------------- assignments

  describe('Assignments', () => {
    it('lists active assignments, searches them and opens the student of a row', async () => {
      await open('#/assignments');
      expect(lastRequest('GET', '/api/admin/assignments').query).toEqual({ status: 'ACTIVE' });
      expect(rowsOf('Active assignments')).toHaveLength(2);

      type(labelled(page(), 'Search assignments'), 'royal');
      expect(rowsOf('Active assignments').map((row) => row.getAttribute('aria-label'))).toEqual(['Open Kavin Perera']);

      rowLabelled('Open Kavin Perera').click();
      await flush(8);
      expect(window.location.hash).toBe('#/students/11');
    });

    it('shows the audit trail with who moved whom and why', async () => {
      await open('#/assignments');
      await press(page(), 'Audit trail');

      expect(window.location.hash).toBe('#/assignments?tab=audit');
      const rows = rowsOf('Reassignment audit trail');
      expect(rows).toHaveLength(1);
      expect(rows[0].textContent).toContain('Kavin Perera');
      expect(rows[0].textContent).toContain('Nimal Silva');
      expect(rows[0].textContent).toContain('Ruwan Jayasinghe');
      expect(rows[0].textContent).toContain(HOSTILE);
      expect(rows[0].textContent).toContain('Nadeesha Admin');
    });
  });

  // ---------------------------------------------------------------- payments

  describe('Payments', () => {
    it('says that payments are simulated and shows the summary cards', async () => {
      await open('#/payments');
      expect(page().textContent).toContain('Demo mode: payments are simulated');
      const cards = Array.from(page().querySelectorAll('.stat')).map((card) => card.textContent);
      expect(cards).toHaveLength(4);
      expect(cards[0]).toContain('LKR 19,800.00');
      expect(cards[1]).toContain('LKR 11,880.00');
      expect(cards[1]).toContain('60% of the amount billed');
      expect(cards[3]).toContain('1 overdue invoice');
    });

    it('filters invoices by status and month on the server', async () => {
      await open('#/payments');
      expect(rowsOf('Invoices')).toHaveLength(3);

      pick(labelled(page(), 'Status'), 'OVERDUE');
      await flush(8);
      expect(lastRequest('GET', '/api/admin/invoices').query).toEqual({ status: 'OVERDUE' });
      expect(rowsOf('Invoices')).toHaveLength(1);

      pick(labelled(page(), 'Month'), '2026-10');
      await flush(8);
      expect(lastRequest('GET', '/api/admin/invoices').query).toEqual({ status: 'OVERDUE', month: '2026-10' });
      expect(lastRequest('GET', '/api/admin/billing/summary').query).toEqual({ month: '2026-10' });
    });

    it('says under each status when the invoice was paid or the parent was last reminded', async () => {
      await open('#/payments');
      const notes = rowsOf('Invoices').map((row) => row.querySelector('.name-cell__secondary:last-child')?.textContent ?? null);
      const [unpaid, overdue, paid] = rowsOf('Invoices').map((row) => row.querySelector('td:nth-child(6)').textContent);

      expect(unpaid).toBe('UnpaidNo reminder sent');
      expect(overdue).toMatch(/^OverdueReminded \d{1,2} [A-Z][a-z]{2} \d{4}$/);
      expect(paid).toMatch(/^PaidPaid \d{1,2} [A-Z][a-z]{2} \d{4}, /);
      expect(notes.every((note) => note !== null)).toBe(true);

      // The table has no separate "Last reminder" column, so that it fits a 1280 px screen.
      expect(Array.from(page().querySelectorAll('th')).map((cell) => cell.textContent.trim())).toEqual(['Invoice', 'Parent', 'For', 'Amount', 'Due', 'Status', 'Action']);
      // Dates and invoice numbers are never split over two lines.
      expect(rowsOf('Invoices')[1].querySelector('td:nth-child(6) .nowrap').textContent).toMatch(/^\d{1,2} [A-Z][a-z]{2} \d{4}$/);
      expect(rowsOf('Invoices')[1].querySelector('td:first-child .nowrap').textContent).toBe('INV-202610-0002');
    });

    it('sends a reminder for an unpaid invoice; a paid invoice has no reminder button', async () => {
      await open('#/payments', { 'POST /api/admin/invoices/2/remind': () => ({ ...backend.data.invoices[1], lastReminderOn: '2026-11-25' }) });
      expect(page().querySelectorAll('button[aria-label^="Send a reminder"]')).toHaveLength(2);
      expect(buttonByText(page(), 'Send a reminder for invoice INV-202610-0001 to Kamal Perera')).toBeUndefined();

      await press(page(), 'Send a reminder for invoice INV-202610-0002 to Dilani Fernando');

      expect(requests('POST', '/api/admin/invoices/2/remind')).toHaveLength(1);
      expect(toasts()).toContain('Reminder sent to Dilani Fernando for invoice INV-202610-0002.');
      expect(requests('GET', '/api/admin/invoices')).toHaveLength(2);
    });

    it('sends overdue notices to all after a confirmation that says how many', async () => {
      await open('#/payments', { 'POST /api/admin/invoices/remind-overdue': { count: 1 } });

      await press(page(), 'Send overdue notices');
      expect(titleOf(topDialog())).toBe('Send overdue notices to all?');
      expect(topDialog().textContent).toContain('1 invoice at the moment');
      expect(requests('POST', '/api/admin/invoices/remind-overdue')).toHaveLength(0);
      await confirm();

      expect(requests('POST', '/api/admin/invoices/remind-overdue')).toHaveLength(1);
      expect(toasts()).toContain('Overdue notices sent for 1 invoice.');
    });

    it('generates the invoices of a chosen month', async () => {
      await open('#/payments', { 'POST /api/admin/invoices/generate': { count: 2 } });

      await press(page(), 'Generate invoices');
      expect(titleOf(topDialog())).toBe('Generate invoices');
      type(field('month'), '');
      await confirm();
      expect(errorsOf(topDialog())).toEqual(['Choose a month']);
      expect(requests('POST', '/api/admin/invoices/generate')).toHaveLength(0);

      type(field('month'), '2026-12');
      await confirm();

      expect(lastRequest('POST', '/api/admin/invoices/generate').query).toEqual({ month: '2026-12' });
      expect(lastRequest('POST', '/api/admin/invoices/generate').body).toBeUndefined();
      expect(toasts()).toContain('2 fee lines billed for December 2026.');
    });

    it('searches the payment transactions', async () => {
      await open('#/payments?tab=transactions');
      expect(rowsOf('Payment transactions')).toHaveLength(2);
      type(labelled(page(), 'Search transactions'), 'rcp-000001');
      expect(rowsOf('Payment transactions')).toHaveLength(1);
      expect(rowsOf('Payment transactions')[0].textContent).toContain('Successful');
    });

    it('shows how each payment was made: the method and the card, bank or wallet behind it', async () => {
      await open('#/payments?tab=transactions', {
        'GET /api/admin/payments': () => [
          ...backend.data.payments,
          { ...backend.data.payments[0], id: 3, method: 'ONLINE_BANKING', methodDetail: HOSTILE, receiptNo: 'RCP-000003' },
          // A payment made before the detail was recorded.
          { ...backend.data.payments[0], id: 4, method: 'CARD', methodDetail: null, receiptNo: 'RCP-000004' },
        ],
      });
      const headers = Array.from(page().querySelectorAll('table thead th')).map((header) => header.textContent.trim());
      const methodOf = (row) => {
        const cell = row.querySelectorAll('td')[headers.findIndex((header) => header.startsWith('Method'))];
        return [cell.querySelector('.name-cell__name').textContent, cell.querySelector('.name-cell__secondary')?.textContent ?? null];
      };

      const rows = rowsOf('Payment transactions');
      expect(rows.map(methodOf)).toEqual([
        ['Card', 'Card ending 4242'],
        ['Mobile wallet', 'eZ Cash'],
        ['Online banking', HOSTILE],
        ['Card', null],
      ]);
      // A provider name is text from the server: it is shown, never run.
      expect(page().querySelector('img[src="x"]')).toBeNull();

      // The search finds a payment by its card or wallet.
      type(labelled(page(), 'Search transactions'), '4242');
      expect(rowsOf('Payment transactions').map(methodOf)).toEqual([['Card', 'Card ending 4242']]);
      type(labelled(page(), 'Search transactions'), 'ez cash');
      expect(rowsOf('Payment transactions').map(methodOf)).toEqual([['Mobile wallet', 'eZ Cash']]);
    });

    it('marks a settlement as paid after a confirmation', async () => {
      await open('#/payments?tab=settlements', {
        'POST /api/admin/payouts/4/pay': () => ({ ...backend.data.payouts[0], status: 'PAID', reference: 'PO-202610-0001', paidAt: new Date().toISOString() }),
      });
      expect(page().textContent).toContain('The service fee is 5% of each paid invoice.');
      expect(page().querySelectorAll('button[aria-label^="Mark the"]')).toHaveLength(1);

      await press(page(), 'Mark the October 2026 settlement of Ruwan Jayasinghe as paid');
      const dialog = topDialog();
      expect(titleOf(dialog)).toBe('Mark the settlement of Ruwan Jayasinghe as paid?');
      expect(dialog.textContent).toContain('LKR 11,286.00');
      expect(dialog.textContent).toContain('Bank of Ceylon · 001234567');
      expect(requests('POST', '/api/admin/payouts/4/pay')).toHaveLength(0);
      await confirm();

      expect(requests('POST', '/api/admin/payouts/4/pay')).toHaveLength(1);
      expect(toasts()).toContain('Settlement of Ruwan Jayasinghe marked as paid (reference PO-202610-0001).');
      expect(requests('GET', '/api/admin/payouts')).toHaveLength(2);
    });

    it('generates the settlements of a chosen month', async () => {
      await open('#/payments?tab=settlements', { 'POST /api/admin/payouts/generate': { count: 0 } });

      await press(page(), 'Generate settlements');
      type(field('month'), '2026-11');
      await confirm();

      expect(lastRequest('POST', '/api/admin/payouts/generate').query).toEqual({ month: '2026-11' });
      expect(toasts()).toContain('No settlements for November 2026: no paid invoices were found, or all are already settled.');
    });
  });

  // ------------------------------------------------------------ support desk

  describe('Support desk', () => {
    it('lists complaints and service requests together and filters them', async () => {
      await open('#/support');
      expect(rowsOf('Support tickets').map((row) => row.getAttribute('aria-label'))).toEqual(['Open ticket C-3', 'Open ticket S-3']);

      pick(labelled(page(), 'Kind'), 'SERVICE_REQUEST');
      await flush(8);
      expect(lastRequest('GET', '/api/admin/tickets').query).toEqual({ kind: 'SERVICE_REQUEST' });
      expect(rowsOf('Support tickets')).toHaveLength(1);

      pick(labelled(page(), 'Status'), 'OPEN');
      await flush(8);
      expect(lastRequest('GET', '/api/admin/tickets').query).toEqual({ status: 'OPEN', kind: 'SERVICE_REQUEST' });
      expect(page().querySelector('.state--empty').textContent).toContain('No tickets to show');
    });

    it('answers a ticket: a response is required to resolve it', async () => {
      await open('#/support', {
        'PUT /api/admin/tickets/COMPLAINT/3': ({ body }) => ({ ...backend.data.tickets[0], status: body.status, response: body.response, respondedAt: new Date().toISOString(), respondedByName: 'Nadeesha Admin' }),
      });

      rowLabelled('Open ticket C-3').click();
      await flush();
      // The ticket has its own address, so it can be linked to (the notification bell does).
      expect(window.location.hash).toBe('#/support/C-3');
      expect(rowLabelled('Open ticket C-3').getAttribute('aria-current')).toBe('true');
      const drawer = topDialog();
      expect(titleOf(drawer)).toBe('Ticket C-3');
      expect(drawer.textContent).toContain(HOSTILE);
      expect(drawer.querySelector('img')).toBeNull();
      expect(drawer.textContent).toContain('Not answered yet.');

      type(field('status'), 'RESOLVED');
      await confirm();
      expect(errorsOf(drawer)).toEqual(['Write a response so the sender knows the outcome']);
      expect(requests('PUT', '/api/admin/tickets/COMPLAINT/3')).toHaveLength(0);

      type(field('response'), '  We spoke to the driver. ');
      await confirm();

      expect(lastRequest('PUT', '/api/admin/tickets/COMPLAINT/3').body).toEqual({ status: 'RESOLVED', response: 'We spoke to the driver.' });
      expect(toasts()).toContain('Ticket C-3 is now resolved. The sender has been notified.');
      // The drawer stays open and shows the saved answer.
      expect(titleOf(topDialog())).toBe('Ticket C-3');
      expect(topDialog().querySelector('.ticket__response').textContent).toContain('We spoke to the driver.');
      expect(topDialog().querySelector('.ticket__response').textContent).toContain('Answered by Nadeesha Admin');
      expect(requests('GET', '/api/admin/tickets')).toHaveLength(2);
    });

    it('opens a ticket from its address even when the list on the page does not contain it', async () => {
      // Only open tickets are listed; S-3 is resolved, so the drawer has to ask for it.
      await open('#/support/S-3', {
        'GET /api/admin/tickets': ({ query }) => backend.data.tickets.filter((ticket) => (query.kind ? ticket.kind === query.kind : ticket.status === 'OPEN')),
      });

      expect(rowsOf('Support tickets').map((row) => row.getAttribute('aria-label'))).toEqual(['Open ticket C-3']);
      expect(requests('GET', '/api/admin/tickets').map((call) => call.query)).toContainEqual({ kind: 'SERVICE_REQUEST' });
      const drawer = topDialog();
      expect(titleOf(drawer)).toBe('Ticket S-3');
      expect(drawer.textContent).toContain('Leave on Friday');
      expect(drawer.textContent).toContain('Answered by Nadeesha Admin');

      // Closing the drawer returns to the list's own address.
      await press(drawer, 'Close');
      expect(topDialog()).toBeUndefined();
      expect(window.location.hash).toBe('#/support');
    });

    it('says "not found" in the drawer for a ticket that does not exist', async () => {
      await open('#/support/C-999');
      const error = topDialog().querySelector('.state--error');
      expect(error.textContent).toContain('Not found');
      expect(error.textContent).toContain('Ticket C-999 could not be found.');
    });

    it('does not ask the server for an address that is not a ticket reference', async () => {
      await open('#/support/nonsense');
      expect(topDialog().querySelector('.state--error').textContent).toContain('Ticket nonsense could not be found.');
      expect(requests('GET', '/api/admin/tickets').every((call) => call.query.kind === undefined)).toBe(true);
    });

    it('a service request uses its own kind in the address, and can be set in progress without a response', async () => {
      await open('#/support', { 'PUT /api/admin/tickets/SERVICE_REQUEST/3': ({ body }) => ({ ...backend.data.tickets[1], status: body.status }) });
      rowLabelled('Open ticket S-3').click();
      await flush();

      type(field('status'), 'IN_PROGRESS');
      type(field('response'), '');
      await confirm();

      expect(lastRequest('PUT', '/api/admin/tickets/SERVICE_REQUEST/3').body).toEqual({ status: 'IN_PROGRESS', response: null });
    });

    it('shows the server message when it refuses an update', async () => {
      await open('#/support', { 'PUT /api/admin/tickets/COMPLAINT/3': () => errorResponse(400, 'A response is required when resolving or declining') });
      rowLabelled('Open ticket C-3').click();
      await flush();

      type(field('status'), 'CLOSED');
      await confirm();

      expect(topDialog().querySelector('.form__error').textContent).toBe('A response is required when resolving or declining');
      expect(topDialog().querySelector('button[type="submit"]').disabled).toBe(false);
    });

    it('shows ratings with the average per driver', async () => {
      await open('#/support?tab=ratings');
      const averages = rowsOf('Average rating by driver').map((row) => row.textContent);
      expect(averages).toHaveLength(2);
      expect(averages[0]).toContain('Ruwan Jayasinghe');
      expect(averages[0]).toContain('4.5');
      expect(averages[1]).toContain('Nimal Silva');
      expect(averages[1]).toContain('3.0');
      expect(page().querySelectorAll('[aria-label="All ratings"] li')).toHaveLength(3);
    });
  });

  // ----------------------------------------------------------------- reports

  describe('Reports', () => {
    const previews = () => backend.calls.filter((call) => call.path.startsWith('/api/admin/reports/') && !call.path.endsWith('/export'));

    it('previews the first report when the page opens, then follows the chosen type and dates', async () => {
      await open('#/reports', { 'GET /api/admin/reports/ATTENDANCE': () => ({ ...backend.data.report, type: 'ATTENDANCE', title: 'Attendance report' }) });

      // The preview only reads data, so the page loads it without being asked.
      expect(previews()).toHaveLength(1);
      expect(Object.keys(lastRequest('GET', '/api/admin/reports/TRIPS').query)).toEqual(['from', 'to']);
      expect(rowsOf('Trip report')).toHaveLength(2);
      // The server's title is the whole heading: it is not given a second "report".
      expect(page().querySelector('.report__head .card__title').textContent).toBe('Trip report');

      page().querySelector('input[type="radio"][value="ATTENDANCE"]').click();
      pick(labelled(page(), 'From'), '2026-11-01');
      pick(labelled(page(), 'To'), '2026-11-20');
      await flush(8);

      expect(lastRequest('GET', '/api/admin/reports/ATTENDANCE').query).toEqual({ from: '2026-11-01', to: '2026-11-20' });
      expect(page().textContent).toContain('Attendance report');
      const rows = rowsOf('Attendance report');
      expect(rows).toHaveLength(2);
      expect(rows[1].textContent).toContain(HOSTILE);
      expect(page().querySelector('img[src="x"]')).toBeNull();

      // Refresh asks for the same report again.
      const before = previews().length;
      await press(page(), 'Refresh');
      expect(previews()).toHaveLength(before + 1);
      expect(lastRequest('GET', '/api/admin/reports/ATTENDANCE').query).toEqual({ from: '2026-11-01', to: '2026-11-20' });
    });

    it('keeps short values on one line and lets long text wrap between words', async () => {
      const comment = 'The driver waited at the gate for ten minutes because the road was closed.';
      await open('#/reports', {
        'GET /api/admin/reports/TRIPS': () => ({ ...backend.data.report, columns: ['Invoice', 'Parent', 'Comment', 'Amount'], rows: [['INV-202611-00007', 'Chathura Wickramasinghe', comment, 4800]] }),
      });
      const cells = Array.from(rowsOf('Trip report')[0].querySelectorAll('td'));

      expect(cells.map((cell) => cell.textContent)).toEqual(['INV-202611-00007', 'Chathura Wickramasinghe', comment, '4800']);
      // A number, a name: one piece. A sentence: a paragraph that wraps (and is cut only when one word is wider than the cell).
      expect(cells.map((cell) => cell.firstElementChild.className)).toEqual(['nowrap', 'nowrap', 'long-text', 'nowrap']);
    });

    it('blocks a date range that ends before it starts, without asking the server', async () => {
      await open('#/reports');
      pick(labelled(page(), 'From'), '2026-11-20');
      pick(labelled(page(), 'To'), '2026-11-01');
      await flush(8);

      expect(page().querySelector('.filter-bar__problem').textContent).toContain('The start date must be on or before the end date.');
      expect(buttonByText(page(), 'Refresh').disabled).toBe(true);
      expect(buttonByText(page(), 'Export CSV').disabled).toBe(true);
      expect(previews().every((call) => call.query.from <= call.query.to)).toBe(true);
    });

    it('shows the server\'s reason when it refuses the dates of a preview', async () => {
      await open('#/reports', { 'GET /api/admin/reports/TRIPS': () => errorResponse(400, 'A report can cover at most one year.') });

      const error = page().querySelector('.state--error');
      expect(error.getAttribute('role')).toBe('alert');
      expect(error.textContent).toContain('The server did not accept this request');
      expect(error.textContent).toContain('A report can cover at most one year.');
      // Asking again with the same dates cannot succeed, so there is no Retry.
      expect(buttonByText(error, 'Retry')).toBeUndefined();
    });

    it('exports CSV as a download fetched with the session token', async () => {
      const anchorClick = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
      await open('#/reports', {
        'GET /api/admin/reports/TRIPS/export': () => new Response('Date,Trip\n2026-11-24,MORNING\n', { status: 200, headers: { 'Content-Type': 'text/csv', 'Content-Disposition': 'attachment; filename="trips-report.csv"' } }),
      });

      await press(page(), 'Export CSV');

      const request = lastRequest('GET', '/api/admin/reports/TRIPS/export');
      expect(request.headers.Authorization).toBe('Bearer jwt-admin');
      expect(Object.keys(request.query)).toEqual(['from', 'to']);
      expect(URL.createObjectURL).toHaveBeenCalledTimes(1);
      expect(anchorClick).toHaveBeenCalledTimes(1);
      const link = anchorClick.mock.contexts[0];
      expect(link.download).toBe('trips-report.csv');
      expect(link.href).toMatch(/^blob:/);
      expect(link.isConnected).toBe(false);
      expect(toasts()).toContain('Report exported as trips-report.csv.');
    });

    it('says why an export failed', async () => {
      await open('#/reports', { 'GET /api/admin/reports/TRIPS/export': () => errorResponse(500, 'The report could not be generated') });
      await press(page(), 'Export CSV');
      expect(toasts()).toContain('The report could not be generated');
      expect(URL.createObjectURL).not.toHaveBeenCalled();
    });
  });

  // ------------------------------------------------------- send notification

  describe('Send notification', () => {
    it('checks the fields, shows a preview, asks for confirmation and reports the number of recipients', async () => {
      await open('#/notify', { 'POST /api/admin/notifications/broadcast': { count: 1 } });
      const form = page().querySelector('form');

      submit(form);
      await flush();
      expect(errorsOf(form)).toEqual(['Enter a title', 'Enter a message']);

      type(field('audience', form), 'PARENTS');
      type(field('title', form), '  Holiday on Friday ');
      type(field('message', form), 'There is no school transport on Friday.');
      const preview = page().querySelector('.message-preview');
      expect(preview.textContent).toContain('Holiday on Friday');
      expect(preview.textContent).toContain('There is no school transport on Friday.');
      // One of the two parents in the sample data is disabled.
      expect(page().querySelector('.message-preview__reach').textContent).toBe('Goes to: Parents — 1 active account.');

      submit(form);
      await flush();
      const dialog = topDialog();
      expect(titleOf(dialog)).toBe('Send this notification?');
      expect(dialog.textContent).toContain('This goes to 1 person (parents) now and cannot be recalled.');
      expect(requests('POST', '/api/admin/notifications/broadcast')).toHaveLength(0);

      await confirm();

      expect(lastRequest('POST', '/api/admin/notifications/broadcast').body).toEqual({ audience: 'PARENTS', title: 'Holiday on Friday', message: 'There is no school transport on Friday.' });
      const result = page().querySelector('[role="status"] .banner--success');
      expect(result.textContent).toContain('Sent to 1 person');
      expect(toasts()).toContain('Notification sent to 1 person.');
      expect(field('title', form).value).toBe('');
      expect(field('message', form).value).toBe('');
    });

    it('puts server field errors under the inputs of the page form', async () => {
      await open('#/notify', { 'POST /api/admin/notifications/broadcast': () => errorResponse(400, 'Validation failed', { title: 'Title is too long' }) });
      const form = page().querySelector('form');
      type(field('title', form), 'Notice');
      type(field('message', form), 'Text');
      submit(form);
      await flush();
      await confirm();

      expect(topDialog()).toBeUndefined();
      expect(errorsOf(form)).toEqual(['Title is too long']);
      expect(form.querySelector('.form__error').textContent).toBe('Validation failed');
    });

    it('lists what was sent earlier', async () => {
      await open('#/notify');
      const recent = page().querySelector('[aria-label="Recently sent notifications"]');
      expect(recent.querySelectorAll('li')).toHaveLength(1);
      expect(recent.textContent).toContain('Sent "Holiday notice" to 3 parents');
    });
  });

  // ------------------------------------------------------------ activity log

  describe('Activity log', () => {
    it('searches the log and filters it by action', async () => {
      await open('#/activity');
      expect(rowsOf('Activity log')).toHaveLength(3);

      type(labelled(page(), 'Search the activity log'), 'ruwan');
      expect(rowsOf('Activity log')).toHaveLength(1);
      expect(rowsOf('Activity log')[0].textContent).toContain('Start trip');

      type(labelled(page(), 'Search the activity log'), '');
      const actions = Array.from(labelled(page(), 'Action').options).map((option) => option.value);
      expect(actions).toEqual(['', 'BROADCAST_NOTIFICATION', 'START_TRIP', 'SUSPEND_DRIVER']);
      pick(labelled(page(), 'Action'), 'SUSPEND_DRIVER');
      expect(rowsOf('Activity log')).toHaveLength(1);
      expect(rowsOf('Activity log')[0].textContent).toContain(HOSTILE);
    });

    it('reads the log again on Refresh', async () => {
      await open('#/activity');
      await press(page(), 'Refresh');
      expect(requests('GET', '/api/admin/activity')).toHaveLength(2);
    });
  });

  // ----------------------------------------------------------------- top bar

  describe('Top bar', () => {
    const bell = () => root.querySelector('.bell');

    it('lists the notifications of the administrator and marks one as read', async () => {
      await open('#/overview', { 'PUT /api/notifications/31/read': null });
      expect(bell().getAttribute('aria-label')).toBe('Notifications, 1 unread');

      bell().click();
      await flush(8);
      const panel = topDialog();
      expect(titleOf(panel)).toBe('Notifications');
      const items = panel.querySelectorAll('.notification');
      expect(items).toHaveLength(4);
      expect(items[0].classList.contains('is-unread')).toBe(true);
      expect(items[1].textContent).toContain(HOSTILE);
      expect(panel.querySelector('img')).toBeNull();

      await press(panel, 'Mark as read: SOS raised');

      expect(requests('PUT', '/api/notifications/31/read')).toHaveLength(1);
      expect(panel.querySelectorAll('.notification.is-unread')).toHaveLength(0);
      expect(bell().getAttribute('aria-label')).toBe('Notifications');
      expect(buttonByText(panel, 'Mark all as read').hidden).toBe(true);
    });

    it('links each notification to the page it is about', async () => {
      await open('#/overview');
      bell().click();
      await flush(8);

      const links = Array.from(topDialog().querySelectorAll('.notification')).map((item) => {
        const link = item.querySelector('a.notification__open');
        return link ? [link.textContent, link.getAttribute('href'), link.getAttribute('aria-label')] : null;
      });
      expect(links).toEqual([
        ['Open live trips', '#/live', 'Open live trips: SOS raised'],
        ['Review the driver\'s documents', '#/verification/2', 'Review the driver\'s documents: Documents submitted'],
        ['Open ticket C-3', '#/support/C-3', 'Open ticket C-3: New complaint C-3'],
        // A notification about nothing in particular has no link.
        null,
      ]);
    });

    it('opens the ticket of a support notification on the Support desk', async () => {
      await open('#/overview');
      bell().click();
      await flush(8);

      topDialog().querySelector('a[href="#/support/C-3"]').click();
      await flush(8);

      expect(window.location.hash).toBe('#/support/C-3');
      expect(root.querySelector('.topbar__title').textContent).toBe('Support desk');
      // The notification drawer is gone; the ticket's drawer is the only dialog.
      expect(document.querySelectorAll('[role="dialog"]')).toHaveLength(1);
      expect(titleOf(topDialog())).toBe('Ticket C-3');
      expect(topDialog().textContent).toContain('Late pickup');
      // It was already read, so nothing is sent.
      expect(backend.calls.filter((call) => call.method === 'PUT')).toHaveLength(0);
    });

    it('opens Live trips from an SOS notification and marks it as read', async () => {
      await open('#/overview', { 'PUT /api/notifications/31/read': null });
      bell().click();
      await flush(8);

      topDialog().querySelector('a[href="#/live"]').click();
      await flush(8);

      expect(window.location.hash).toBe('#/live');
      expect(root.querySelector('.topbar__title').textContent).toBe('Live trips');
      expect(document.querySelector('[role="dialog"]')).toBeNull();
      expect(requests('PUT', '/api/notifications/31/read')).toHaveLength(1);
      expect(bell().getAttribute('aria-label')).toBe('Notifications');
    });

    it('opens the documents of the driver named by a verification notification', async () => {
      await open('#/overview');
      bell().click();
      await flush(8);

      topDialog().querySelector('a[href="#/verification/2"]').click();
      await flush(8);

      expect(window.location.hash).toBe('#/verification/2');
      expect(page().textContent).toContain('Sunil Bandara');
      expect(page().textContent).toContain('Police clearance');
    });

    it('marks every notification as read', async () => {
      await open('#/overview', { 'PUT /api/notifications/read-all': null });
      bell().click();
      await flush(8);

      await press(topDialog(), 'Mark all as read');

      expect(requests('PUT', '/api/notifications/read-all')).toHaveLength(1);
      expect(bell().getAttribute('aria-label')).toBe('Notifications');
      expect(toasts()).toContain('All notifications marked as read.');
    });

    it('counts and announces a notification that arrives live', async () => {
      const arrived = { id: 40, type: 'SUPPORT', title: 'New complaint C-40', message: 'A parent sent a complaint.', read: false, refType: 'COMPLAINT', refId: 40, createdAt: new Date().toISOString() };
      let stored = false;
      await open('#/overview', {
        'GET /api/notifications': () => (stored ? [arrived, ...backend.data.notifications] : backend.data.notifications),
      });
      goLive();

      stored = true;
      push('/user/queue/notifications', arrived);
      await flush();

      expect(bell().getAttribute('aria-label')).toBe('Notifications, 2 unread');
      expect(toasts()).toContain('New complaint C-40: A parent sent a complaint.');

      // The toast opens the list, which the server now starts with the new message.
      await press(document.querySelector('.toasts'), 'View');
      const items = topDialog().querySelectorAll('.notification');
      expect(items).toHaveLength(5);
      expect(items[0].textContent).toContain('New complaint C-40');
      expect(items[0].querySelector('a.notification__open').getAttribute('href')).toBe('#/support/C-40');
    });

    it('shows a failure to load the notifications inside the panel, with Retry', async () => {
      await open('#/overview', { 'GET /api/notifications': () => errorResponse(500, 'Notifications are unavailable') });
      bell().click();
      await flush(8);

      const error = topDialog().querySelector('.state--error');
      expect(error.textContent).toContain('Notifications are unavailable');
      await press(error, 'Retry');
      expect(requests('GET', '/api/notifications')).toHaveLength(2);
    });

    it('changes the password after checking the new one twice', async () => {
      let attempts = 0;
      await open('#/overview', {
        'PUT /api/auth/password': () => {
          attempts += 1;
          return attempts === 1
            ? errorResponse(400, 'Your current password is incorrect')
            : { token: 'jwt-after-change', tokenType: 'Bearer', expiresInMinutes: 720, user: ADMIN_USER };
        },
      });

      await press(root, 'Change password');
      const dialog = topDialog();
      expect(titleOf(dialog)).toBe('Change password');
      for (const name of ['currentPassword', 'newPassword', 'confirmPassword']) {
        expect(field(name).type).toBe('password');
      }

      type(field('currentPassword'), 'Admin@123');
      type(field('newPassword'), 'short');
      type(field('confirmPassword'), 'different');
      await confirm();
      expect(errorsOf(dialog)).toHaveLength(2);
      expect(errorsOf(dialog)[1]).toBe('The two new passwords do not match');
      expect(attempts).toBe(0);

      type(field('newPassword'), 'Admin@123');
      type(field('confirmPassword'), 'Admin@123');
      await confirm();
      expect(errorsOf(dialog)).toEqual(['Choose a password different from the current one']);
      expect(attempts).toBe(0);

      type(field('newPassword'), 'NewPass2026');
      type(field('confirmPassword'), 'NewPass2026');
      await confirm();
      expect(dialog.querySelector('.form__error').textContent).toBe('Your current password is incorrect');
      expect(titleOf(topDialog())).toBe('Change password');
      expect(session.getToken()).toBe('jwt-admin');

      await confirm();
      expect(lastRequest('PUT', '/api/auth/password').body).toEqual({ currentPassword: 'Admin@123', newPassword: 'NewPass2026' });
      expect(toasts()).toContain('Your password has been changed. Other devices signed in to this account have been signed out.');
      expect(topDialog()).toBeUndefined();
      // The server's new token replaces the old one; the administrator stays signed in.
      expect(session.getToken()).toBe('jwt-after-change');
      expect(root.querySelector('nav[aria-label="Main"]')).not.toBeNull();
    });

    it('opens Live trips from the SOS toast raised on any page', async () => {
      await open('#/activity');
      goLive();

      push('/topic/admin/live', { type: 'SOS_RAISED', tripId: 7, payload: backend.data.sos, at: new Date().toISOString() });
      await flush();

      const alertToast = document.querySelector('.toasts [role="alert"] .toast');
      expect(alertToast.textContent).toContain('SOS: Vehicle breakdown reported by Ruwan Jayasinghe.');
      await press(alertToast, 'Open live trips');
      expect(window.location.hash).toBe('#/live');
      expect(root.querySelector('.topbar__title').textContent).toBe('Live trips');
    });
  });
});
