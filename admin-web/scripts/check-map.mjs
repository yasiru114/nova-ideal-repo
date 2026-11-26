// The part of `npm run check:browser` that looks at a map: what the page has really drawn of a
// planned route (the lines, the numbered markers, the vehicle), read from the page itself and
// compared with the stops the server sent.
//
// A drawn line is an SVG path. Its `d` attribute lists the points it is drawn through, so the
// check can count them: a road path has many, a straight line has two.

import { lineLengthKm } from '../src/models/roadPath.js';

/**
 * Runs in the page. Reads what the map found by `selector` has drawn, in pixels of the window:
 *   lines     the planned line of each leg: { corners, from, to, straight, state }
 *             (`corners` counts the points the line is drawn through; `state` is 'done', 'next'
 *             or null)
 *   edge      true when the white edge of a road path lies under the lines
 *   markers   the stop markers: { x, y, text, done, next }
 *   track     the corners of the recorded GPS path (0 when none is drawn)
 *   vehicles  the vehicle markers: { x, y, name }
 *   tiles     the street map behind it: { wanted, loaded }
 * Returns null when no such map is on screen.
 */
function drawnOnMap(selector) {
  const map = Array.from(document.querySelectorAll(selector)).find((element) => element.getBoundingClientRect().width > 0);
  if (!map) {
    return null;
  }
  const middle = (element) => {
    const box = element.getBoundingClientRect();
    return { x: box.left + box.width / 2, y: box.top + box.height / 2 };
  };
  const corners = (line) => (line.getAttribute('d') ?? '').match(/[ML]/g)?.length ?? 0;
  const pointAt = (line, distance) => {
    const point = line.getPointAtLength(distance).matrixTransform(line.getScreenCTM());
    return { x: point.x, y: point.y };
  };
  return {
    lines: Array.from(map.querySelectorAll('path.map-route-line'), (line) => ({
      corners: corners(line),
      from: pointAt(line, 0),
      to: pointAt(line, line.getTotalLength()),
      straight: line.classList.contains('map-route-line--straight'),
      state: ['done', 'next'].find((state) => line.classList.contains(`map-route-line--${state}`)) ?? null,
    })),
    edge: map.querySelector('path.map-route-edge') !== null,
    markers: Array.from(map.querySelectorAll('.map-stop'), (marker) => ({
      ...middle(marker),
      text: marker.textContent.trim(),
      done: marker.classList.contains('is-done'),
      next: marker.classList.contains('is-next'),
    })),
    track: Array.from(map.querySelectorAll('path.map-track-line'), corners).reduce((sum, count) => sum + count, 0),
    vehicles: Array.from(map.querySelectorAll('.map-vehicle'), (vehicle) => ({ ...middle(vehicle), name: vehicle.closest('.leaflet-marker-icon')?.getAttribute('aria-label') ?? '' })),
    tiles: { wanted: map.querySelectorAll('img.leaflet-tile').length, loaded: map.querySelectorAll('img.leaflet-tile-loaded').length },
  };
}

/** What the map found by `selector` has drawn now (see drawnOnMap), or null. */
export const readMap = (t, selector) => t.browser.evaluate(`(${drawnOnMap})(${JSON.stringify(selector)})`);

/** The distance between two points { x, y }. */
export const apart = (first, second) => Math.hypot(first.x - second.x, first.y - second.y);

// How far, in pixels, things may lie from where they belong:
const MARKER_GAP = 3; //    a marker from its stop (both are rounded to whole pixels)
const STRAIGHT_GAP = 1.5; // the end of a straight line from the middle of its marker
const ROAD_GAP = 30; //     the end of a road path from its marker: a road runs past a house, not through it

/**
 * A position on the map's own projection (Web Mercator), in units that are in proportion to
 * pixels at every zoom. It lets the check say where a marker must stand without knowing how
 * far the map is zoomed in.
 */
function projected({ latitude, longitude }) {
  return { x: longitude / 360, y: -Math.log(Math.tan(Math.PI / 4 + (latitude * Math.PI) / 360)) / (2 * Math.PI) };
}

/**
 * Compares what a map has drawn with the places of a route in driving order.
 * places: [{ text, latitude, longitude }], `text` being what the marker shows ("S", "1", "2").
 *
 * Returns { problem, legs, corners, gap, drawn }: `problem` says what is wrong (null when
 * nothing is), `legs` are the drawn lines in driving order (each with `leadsTo`, the text of
 * the marker it leads to), `corners` the points of all legs together and `gap` the farthest a
 * line ends from the middle of its marker.
 */
function comparePlannedLines(drawn, places, roads) {
  if (!drawn) {
    return { problem: 'there is no map on screen' };
  }
  const texts = drawn.markers.map((marker) => marker.text);
  if (texts.length !== places.length || !places.every((place) => texts.includes(place.text))) {
    return { problem: `the map shows the markers ${texts.join(', ') || '(none)'}, expected ${places.map((place) => place.text).join(', ')}` };
  }
  const markers = places.map((place) => drawn.markers.find((marker) => marker.text === place.text));

  // Every marker stands on its own stop: the first and the last marker give the scale of the
  // map, and from it follows where the others must be.
  const [origin, far] = [projected(places[0]), projected(places.at(-1))];
  const scale = apart(markers[0], markers.at(-1)) / apart(origin, far);
  const misplaced = places.find((place, index) => {
    const at = projected(place);
    return apart(markers[index], { x: markers[0].x + (at.x - origin.x) * scale, y: markers[0].y + (at.y - origin.y) * scale }) > MARKER_GAP;
  });
  if (misplaced) {
    return { problem: `marker ${misplaced.text} does not stand on the stop it numbers` };
  }

  if (drawn.lines.length !== places.length - 1) {
    return { problem: `the map draws ${drawn.lines.length} legs between ${places.length} places` };
  }
  // The legs are matched to the places by where they begin and end: the page draws the leg to
  // the next stop last, so that it lies on top, and their order on the page is not the driving order.
  const unused = new Set(drawn.lines);
  const legs = markers.slice(1).map((to, index) => {
    const gapOf = (line) => Math.max(apart(line.from, markers[index]), apart(line.to, to));
    const [line] = [...unused].sort((first, second) => gapOf(first) - gapOf(second));
    unused.delete(line);
    return { ...line, leadsTo: to.text, gap: gapOf(line) };
  });
  const found = { legs, corners: legs.reduce((sum, leg) => sum + leg.corners, 0), gap: Math.max(...legs.map((leg) => leg.gap)), drawn };

  const loose = legs.find((leg) => leg.gap > (roads ? ROAD_GAP : STRAIGHT_GAP));
  if (loose) {
    return { ...found, problem: `the line to stop ${loose.leadsTo} ends ${loose.gap.toFixed(1)} px from the markers it should join` };
  }
  if (roads) {
    const bare = legs.find((leg) => leg.straight || leg.corners <= 2);
    if (bare) {
      return { ...found, problem: `the leg to stop ${bare.leadsTo} is a straight line (${bare.corners} points), not a road path` };
    }
    // "Many more points than stops": at least four for every place on the route.
    if (!drawn.edge || found.corners < 4 * places.length) {
      return { ...found, problem: `the road path is drawn through ${found.corners} points for ${places.length} places${drawn.edge ? '' : ', without its white edge'}` };
    }
  } else {
    const bent = legs.find((leg) => !leg.straight || leg.corners !== 2);
    if (bent) {
      return { ...found, problem: `the leg to stop ${bent.leadsTo} has ${bent.corners} points${bent.straight ? '' : ' and is not drawn as a straight line'}` };
    }
    if (drawn.edge) {
      return { ...found, problem: 'straight lines are drawn with the white edge of a road path' };
    }
  }
  return { ...found, problem: null };
}

/**
 * Waits until the map has drawn the planned route between `places` (a map zooms and redraws
 * for a moment after its content changes) and returns what comparePlannedLines found. Stops
 * the flow when the map does not get there.
 *
 * Always: one numbered marker on every place, standing on that place, and one leg between
 * every two places that follow each other.
 * roads true:  every leg follows a road: a line through many points that begins and ends
 *              beside its two stops; many more points than there are stops.
 * roads false: every leg is one straight line from the middle of one marker to the next.
 */
export async function plannedLines(t, selector, places, { roads, where }) {
  const deadline = Date.now() + 8000;
  let found = comparePlannedLines(await readMap(t, selector), places, roads);
  while (found.problem && Date.now() < deadline) {
    await t.browser.sleep(200);
    found = comparePlannedLines(await readMap(t, selector), places, roads);
  }
  t.check(!found.problem, `${where}: ${found.problem}`);
  return found;
}

/**
 * Saves a picture of the page, in a window `height` pixels tall, once the street map behind
 * the route has loaded (it waits a few seconds at most). Returns { file, streetMap }: where
 * the picture is, and whether the street map was complete.
 */
export async function pictureWithMap(t, selector, name, { height } = {}) {
  let tiles = { wanted: 0, loaded: 0 };
  const streetMapLoaded = async () => {
    const deadline = Date.now() + 8000;
    do {
      await t.browser.sleep(300);
      ({ tiles } = (await readMap(t, selector)) ?? { tiles });
    } while ((tiles.wanted === 0 || tiles.loaded < tiles.wanted) && Date.now() < deadline);
  };
  const file = await t.picture(name, { height, ready: streetMapLoaded });
  return { file, streetMap: tiles.wanted > 0 && tiles.loaded === tiles.wanted };
}

/** Encodes [[latitude, longitude], ...] as a polyline of precision 5, the form the server sends a road path in. */
export function encodePolyline(points) {
  let text = '';
  let previous = [0, 0];
  for (const point of points) {
    const whole = point.map((value) => Math.round(value * 1e5));
    for (const axis of [0, 1]) {
      const change = whole[axis] - previous[axis];
      let value = change < 0 ? ~(change << 1) : change << 1;
      while (value >= 0x20) {
        text += String.fromCharCode((0x20 | (value & 0x1f)) + 63);
        value >>= 5;
      }
      text += String.fromCharCode(value + 63);
    }
    previous = whole;
  }
  return text;
}

/**
 * A route as the server sends it while it cannot reach its routing server: not road based,
 * every path a straight line from the stop before, the distances measured along those lines.
 */
export function withoutRoadDirections(route, speedKmh) {
  const stops = [...route.stops].sort((a, b) => a.stopOrder - b.stopOrder);
  let total = 0;
  const changed = stops.map((stop, index) => {
    if (index === 0) {
      return { ...stop, distanceFromPreviousKm: 0, minutesFromPrevious: 0, path: null };
    }
    const line = [stops[index - 1], stop].map((place) => [place.latitude, place.longitude]);
    const km = Math.round(lineLengthKm(line) * 100) / 100;
    total += km;
    return { ...stop, distanceFromPreviousKm: km, minutesFromPrevious: Math.max(1, Math.round((km / speedKmh) * 60)), path: encodePolyline(line) };
  });
  // The estimated time: the drive at the average speed, and two minutes at every stop after the start.
  const estimatedMinutes = Math.round((total / speedKmh) * 60) + 2 * (stops.length - 1);
  return { ...route, roadBased: false, totalDistanceKm: Math.round(total * 100) / 100, estimatedMinutes, stops: changed };
}
