// Pieces used wherever a planned route is shown (the Routes page, a running trip, a trip
// record): the stops under their phases, what the map draws, the key under the map and the
// notice for a route without road directions.

import { h } from '../../core/dom.js';
import { formatDistance, formatMinutes, humanize, plural } from '../../core/format.js';
import { icon } from './icons.js';

const STOP_KIND = { START: 'Driver\'s home point', PICKUP: 'Pickup', SCHOOL: 'School', DROPOFF: 'Drop-off' };

const isStart = (stop) => stop.stopType === 'START';

/** The round badge with the stop's number in the driving order ("S" for the start). */
export function stopBadge(stop) {
  return h('span', { class: `stops__order stops__order--${String(stop.stopType).toLowerCase()}`, 'aria-hidden': 'true' }, isStart(stop) ? 'S' : String(stop.number));
}

/**
 * The line under a stop's name: its kind and the drive to it.
 * "Pickup · 1.4 km · 3 min from the previous stop". stop.leg: { km, minutes, fromStart } or null.
 */
export function stopMeta(stop) {
  const kind = STOP_KIND[stop.stopType] ?? humanize(stop.stopType);
  if (!stop.leg) {
    return kind;
  }
  const from = stop.leg.fromStart ? 'the start' : 'the previous stop';
  if (stop.leg.km === 0) {
    return `${kind} · same place as ${from}`;
  }
  return `${kind} · ${formatDistance(stop.leg.km)} · ${formatMinutes(stop.leg.minutes)} from ${from}`;
}

/**
 * The stops of a route as one list per phase, each under its heading ("Phase 1: pick up at
 * homes"), so the order of a morning and of an afternoon route cannot be mistaken.
 *
 * @param stops      stops in driving order; `phase` is set on the first stop of each phase
 * @param renderStop (stop) => the <li> of one stop
 * @param listClass  classes of each <ol>
 */
export function phasedStops(stops, renderStop, { listClass = 'stops' } = {}) {
  const phases = [];
  for (const stop of stops) {
    if (stop.phase || phases.length === 0) {
      phases.push({ title: stop.phase ?? 'Stops', stops: [] });
    }
    phases[phases.length - 1].stops.push(stop);
  }
  return h(
    'div',
    { class: 'phases' },
    phases.map((phase) =>
      h(
        'section',
        { class: 'phases__phase' },
        h(
          'h4',
          { class: 'phases__title' },
          phase.title,
          phase.stops.every(isStart) ? null : h('span', { class: 'phases__count' }, plural(phase.stops.length, 'stop')),
        ),
        h('ol', { class: listClass, 'aria-label': phase.title }, phase.stops.map(renderStop)),
      ),
    ),
  );
}

function legState(stop) {
  if (stop.next) {
    return 'next';
  }
  return stop.done ? 'done' : null;
}

function markerLabel(stop) {
  if (isStart(stop)) {
    return stop.name;
  }
  const progress = { next: ' (next stop)', done: ' (done)' }[legState(stop)] ?? '';
  return `Stop ${stop.number}${progress}: ${stop.name}`;
}

/**
 * What the map widget draws for a planned route (the argument of its setRoute).
 *
 * @param stops     stops in driving order with `number`, and for a trip `done` and `next`
 * @param lines     the line that leads to each stop, as [latitude, longitude] points
 * @param start     { latitude, longitude } of the place a trip begins at, when it is not a stop
 * @param straight  true when the lines are straight lines between stops, not roads
 * @param progress  false to draw every line alike, whatever has been driven already. The
 *                  markers still show which stops are done. Used where the plan is compared
 *                  with the recorded path, so that the plan is one line of one colour.
 */
export function routeDrawing({ stops, lines, start = null, straight = false, progress = true }) {
  const markers = stops.map((stop) => ({
    latitude: stop.latitude,
    longitude: stop.longitude,
    kind: stop.stopType,
    text: isStart(stop) ? 'S' : String(stop.number),
    label: markerLabel(stop),
    done: Boolean(stop.done),
    next: Boolean(stop.next),
  }));
  if (start) {
    markers.unshift({ latitude: start.latitude, longitude: start.longitude, kind: 'START', text: 'S', label: 'Start: the driver\'s home point', done: false, next: false });
  }
  return {
    legs: lines.map((points, index) => ({ points, state: progress ? legState(stops[index]) : null })),
    stops: markers,
    straight,
  };
}

/**
 * The key to the shapes and colours on a route map.
 * items: [{ sample, text, label }] where `sample` names the drawing ('home', 'school', 'road',
 * 'track' ...) and `text` is what a marker sample shows inside ("S", "1").
 */
export function mapKey(items) {
  return h(
    'ul',
    { class: 'map-key', 'aria-label': 'Map key' },
    items.filter(Boolean).map((item) =>
      h('li', { class: 'map-key__item' }, h('span', { class: `map-key__sample map-key__sample--${item.sample}`, 'aria-hidden': 'true' }, item.text ?? null), item.label),
    ),
  );
}

/**
 * The key entry for the planned line: along roads, or straight when there are no road directions.
 * @param band  true where the road path is drawn as a broad band under the recorded path
 */
export function plannedLineKey(straight, { band = false } = {}) {
  if (straight) {
    return { sample: 'straight', label: 'Straight line between stops' };
  }
  return { sample: band ? 'road-band' : 'road', label: 'Planned road path' };
}

/**
 * Small notice shown with a route that the server could not lay along roads.
 * @param roadDirections  false when road directions are switched off on the server, rather
 *                        than the routing server being out of reach
 */
export function straightLineNotice({ roadDirections = true } = {}) {
  const reason = roadDirections
    ? 'The routing server could not be reached, so the distances and times are straight-line estimates. Everything else works as usual; refresh to try again.'
    : 'Road directions are switched off on the server, so the distances and times are straight-line estimates.';
  return h(
    'p',
    { class: 'route-notice', role: 'note' },
    icon('info', { size: 16 }),
    h('span', null, h('strong', null, 'Road directions unavailable, showing straight lines.'), ' ', reason),
  );
}
