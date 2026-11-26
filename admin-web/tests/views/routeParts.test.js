import { describe, expect, it } from 'vitest';

import { h } from '../../src/core/dom.js';
import { mapKey, phasedStops, plannedLineKey, routeDrawing, stopBadge, stopMeta, straightLineNotice } from '../../src/views/components/routeParts.js';

const ATTACK = '<img src=x onerror="alert(1)">';

// A morning trip that is on its way from stop 1 to stop 2.
const STOPS = [
  { stopType: 'PICKUP', number: 1, name: 'Home of Amal', latitude: 6.91, longitude: 79.86, done: true, next: false },
  { stopType: 'PICKUP', number: 2, name: 'Home of Nimal', latitude: 6.92, longitude: 79.87, done: false, next: true },
  { stopType: 'SCHOOL', number: 3, name: 'Royal College', latitude: 6.9, longitude: 79.86, done: false, next: false },
];
const LINES = [
  [[6.9, 79.85], [6.905, 79.855], [6.91, 79.86]],
  [[6.91, 79.86], [6.915, 79.865], [6.92, 79.87]],
  [[6.92, 79.87], [6.91, 79.865], [6.9, 79.86]],
];

describe('the line under a stop\'s name', () => {
  it('names the kind of stop and the drive to it', () => {
    expect(stopMeta({ stopType: 'PICKUP', leg: { km: 1.84, minutes: 4, fromStart: true } })).toBe('Pickup · 1.8 km · 4 min from the start');
    expect(stopMeta({ stopType: 'SCHOOL', leg: { km: 0.42, minutes: 1, fromStart: false } })).toBe('School · 420 m · 1 min from the previous stop');
    expect(stopMeta({ stopType: 'DROPOFF', leg: { km: 12, minutes: 75, fromStart: false } })).toBe('Drop-off · 12.0 km · 1 h 15 min from the previous stop');
  });

  it('says so when two stops are the same place, and names only the kind when there is no leg', () => {
    expect(stopMeta({ stopType: 'PICKUP', leg: { km: 0, minutes: 0, fromStart: false } })).toBe('Pickup · same place as the previous stop');
    expect(stopMeta({ stopType: 'START', leg: null })).toBe('Driver\'s home point');
    expect(stopMeta({ stopType: 'SCHOOL' })).toBe('School');
    expect(stopMeta({ stopType: 'FUEL_STOP' })).toBe('Fuel stop');
  });

  it('numbers the badge in driving order, with S for the start', () => {
    expect(stopBadge({ stopType: 'START', number: null }).textContent).toBe('S');
    expect(stopBadge({ stopType: 'SCHOOL', number: 3 }).textContent).toBe('3');
    expect(stopBadge({ stopType: 'SCHOOL', number: 3 }).className).toBe('stops__order stops__order--school');
  });
});

describe('the stops under their phases', () => {
  const stops = [
    { stopType: 'START', name: 'Driver', phase: 'Start' },
    { stopType: 'PICKUP', name: 'Home of Amal', phase: 'Phase 1: pick up at homes' },
    { stopType: 'PICKUP', name: ATTACK },
    { stopType: 'SCHOOL', name: 'Royal College', phase: 'Phase 2: drop at schools' },
  ];

  it('makes one titled list per phase, in driving order', () => {
    const element = phasedStops(stops, (stop) => h('li', null, stop.name));
    const phases = Array.from(element.querySelectorAll('.phases__phase'));
    expect(phases.map((phase) => phase.querySelector('h4').textContent)).toEqual(['Start', 'Phase 1: pick up at homes2 stops', 'Phase 2: drop at schools1 stop']);
    expect(phases.map((phase) => phase.querySelector('ol').getAttribute('aria-label'))).toEqual(['Start', 'Phase 1: pick up at homes', 'Phase 2: drop at schools']);
    expect(phases.map((phase) => phase.querySelectorAll('li').length)).toEqual([1, 2, 1]);
    expect(Array.from(element.querySelectorAll('li')).map((item) => item.textContent)).toEqual(['Driver', 'Home of Amal', ATTACK, 'Royal College']);
    expect(element.querySelector('img')).toBeNull();
  });

  it('puts stops without a phase under one plain heading', () => {
    const element = phasedStops([{ stopType: 'PICKUP', name: 'A' }, { stopType: 'SCHOOL', name: 'B' }], (stop) => h('li', null, stop.name), { listClass: 'stops stops--compact' });
    expect(element.querySelectorAll('.phases__phase')).toHaveLength(1);
    expect(element.querySelector('h4').textContent).toBe('Stops2 stops');
    expect(element.querySelector('ol').className).toBe('stops stops--compact');
  });
});

describe('what the map draws for a planned route', () => {
  it('draws one line per stop and says how far the trip is on lines and markers', () => {
    const drawing = routeDrawing({ stops: STOPS, lines: LINES });
    expect(drawing.straight).toBe(false);
    expect(drawing.legs.map((leg) => leg.state)).toEqual(['done', 'next', null]);
    expect(drawing.legs.map((leg) => leg.points)).toEqual(LINES);
    expect(drawing.stops.map((stop) => [stop.text, stop.kind, stop.done, stop.next])).toEqual([
      ['1', 'PICKUP', true, false],
      ['2', 'PICKUP', false, true],
      ['3', 'SCHOOL', false, false],
    ]);
    expect(drawing.stops.map((stop) => stop.label)).toEqual(['Stop 1 (done): Home of Amal', 'Stop 2 (next stop): Home of Nimal', 'Stop 3: Royal College']);
  });

  it('draws every line alike where the plan is compared with the recorded path, and keeps the markers', () => {
    const drawing = routeDrawing({ stops: STOPS, lines: LINES, progress: false });
    expect(drawing.legs.map((leg) => leg.state)).toEqual([null, null, null]);
    expect(drawing.legs.map((leg) => leg.points)).toEqual(LINES);
    expect(drawing.stops.map((stop) => [stop.text, stop.done, stop.next])).toEqual([['1', true, false], ['2', false, true], ['3', false, false]]);
  });

  it('adds the place a trip starts at as marker S, and marks a start stop of a route the same way', () => {
    const trip = routeDrawing({ stops: STOPS, lines: LINES, start: { latitude: 6.9, longitude: 79.85 }, straight: true });
    expect(trip.straight).toBe(true);
    expect(trip.stops.map((stop) => stop.text)).toEqual(['S', '1', '2', '3']);
    expect(trip.stops[0]).toEqual({ latitude: 6.9, longitude: 79.85, kind: 'START', text: 'S', label: 'Start: the driver\'s home point', done: false, next: false });
    expect(trip.legs).toHaveLength(3);

    const route = routeDrawing({ stops: [{ stopType: 'START', number: null, name: 'Sunil (driver)', latitude: 6.9, longitude: 79.85 }, { ...STOPS[2], number: 1 }], lines: [[[6.9, 79.85], [6.9, 79.86]]] });
    expect(route.stops.map((stop) => [stop.text, stop.label])).toEqual([['S', 'Sunil (driver)'], ['1', 'Stop 1: Royal College']]);
    expect(route.legs.map((leg) => leg.state)).toEqual([null]);
  });
});

describe('the key and the notice of a route map', () => {
  it('lists the entries it is given and leaves out the empty ones', () => {
    const key = mapKey([plannedLineKey(false), null, { sample: 'home', text: '1', label: ATTACK }]);
    expect(key.getAttribute('aria-label')).toBe('Map key');
    expect(Array.from(key.querySelectorAll('.map-key__item')).map((item) => item.textContent)).toEqual(['Planned road path', `1${ATTACK}`]);
    expect(key.querySelector('img')).toBeNull();
    expect(key.querySelector('.map-key__sample--road')).not.toBeNull();
  });

  it('names the planned line by what it is', () => {
    expect(plannedLineKey(false)).toEqual({ sample: 'road', label: 'Planned road path' });
    expect(plannedLineKey(true)).toEqual({ sample: 'straight', label: 'Straight line between stops' });
  });

  it('shows the planned road as a band where the recorded path is drawn over it', () => {
    expect(plannedLineKey(false, { band: true })).toEqual({ sample: 'road-band', label: 'Planned road path' });
    // Straight lines are dotted wherever they are drawn.
    expect(plannedLineKey(true, { band: true })).toEqual({ sample: 'straight', label: 'Straight line between stops' });
  });

  it('explains why a route is shown in straight lines', () => {
    const unreachable = straightLineNotice();
    expect(unreachable.getAttribute('role')).toBe('note');
    expect(unreachable.textContent).toContain('Road directions unavailable, showing straight lines.');
    expect(unreachable.textContent).toContain('The routing server could not be reached');
    expect(unreachable.textContent).toContain('refresh to try again');

    const switchedOff = straightLineNotice({ roadDirections: false });
    expect(switchedOff.textContent).toContain('Road directions unavailable, showing straight lines.');
    expect(switchedOff.textContent).toContain('Road directions are switched off on the server');
    expect(switchedOff.textContent).not.toContain('could not be reached');
  });
});
