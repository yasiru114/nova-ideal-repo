// Road paths: the roads a vehicle follows from one stop to the next.
//
// The server sends every leg of a route as an "encoded polyline" (precision 5): a short text
// that stands for a list of positions. This module turns that text back into positions and
// builds the lines a map draws for a planned route. It asks the server for nothing; it only
// works on data that RouteModel or TripModel has loaded.

/** Coordinates are stored as whole numbers of 1/100000 of a degree (about one metre). */
const PRECISION = 1e5;

/**
 * Reads one number of an encoded polyline, starting at `index`.
 *
 * Every character carries five bits of the number (its code minus 63); a sixth bit says that
 * another character follows. The lowest bit of the finished number is its sign.
 * Returns { value, next }, or null when the text ends early or holds a character that cannot
 * be part of a polyline.
 */
function readNumber(text, index) {
  let result = 0;
  let shift = 0;
  let position = index;
  // Six characters hold thirty bits, more than any coordinate needs.
  while (position < text.length && shift < 30) {
    const group = text.charCodeAt(position) - 63;
    position += 1;
    if (group < 0 || group > 63) {
      return null;
    }
    result |= (group & 0x1f) << shift;
    shift += 5;
    if (group < 0x20) {
      return { value: result & 1 ? ~(result >> 1) : result >> 1, next: position };
    }
  }
  return null;
}

/**
 * Decodes an encoded polyline (precision 5) into [[latitude, longitude], ...].
 *
 * Each position is stored as the change from the position before it, latitude first.
 * Text that is missing gives an empty list; text that is damaged gives the positions that
 * could be read before the damage, so a bad leg never stops a page from drawing the others.
 */
export function decodePolyline(text) {
  const points = [];
  if (typeof text !== 'string') {
    return points;
  }
  let index = 0;
  let latitude = 0;
  let longitude = 0;
  while (index < text.length) {
    const latitudeChange = readNumber(text, index);
    const longitudeChange = latitudeChange ? readNumber(text, latitudeChange.next) : null;
    if (!longitudeChange) {
      break;
    }
    latitude += latitudeChange.value;
    longitude += longitudeChange.value;
    points.push([latitude / PRECISION, longitude / PRECISION]);
    index = longitudeChange.next;
  }
  return points;
}

function positionOf(place) {
  return Number.isFinite(place?.latitude) && Number.isFinite(place?.longitude) ? [place.latitude, place.longitude] : null;
}

function samePosition(first, second) {
  return Math.abs(first[0] - second[0]) < 1e-6 && Math.abs(first[1] - second[1]) < 1e-6;
}

/**
 * The line that leads to each stop of a planned route, ready for the map.
 *
 * @param stops  the stops in driving order; each may carry `path`, the encoded road from the
 *               stop before it
 * @param start  { latitude, longitude } where the first leg begins when that place is not a
 *               stop itself (a trip begins at the driver's home point), or null
 * @param roads  false to ignore the road paths and join the stops with straight lines. Used
 *               when the server had no road directions, and while a stop order is being edited
 *               (the saved roads belong to the saved order, not to the edited one).
 *
 * Returns one list of [latitude, longitude] points per stop, in the same order as the stops.
 * A list is empty when nothing leads to its stop: the first stop without a start, or a stop
 * at the same place as the one before it.
 */
export function legLines(stops, { start = null, roads = true } = {}) {
  let previous = positionOf(start);
  return (stops ?? []).map((stop) => {
    const here = positionOf(stop);
    const road = roads ? decodePolyline(stop.path) : [];
    let line = [];
    if (road.length > 1) {
      line = road;
    } else if (previous && here && !samePosition(previous, here)) {
      line = [previous, here];
    }
    previous = here ?? previous;
    return line;
  });
}

/** Length of a line of [latitude, longitude] points in kilometres, measured point to point. */
export function lineLengthKm(points) {
  const toRadians = (degrees) => (degrees * Math.PI) / 180;
  let total = 0;
  for (let index = 1; index < (points ?? []).length; index += 1) {
    const [fromLatitude, fromLongitude] = points[index - 1];
    const [toLatitude, toLongitude] = points[index];
    const dLat = toRadians(toLatitude - fromLatitude);
    const dLng = toRadians(toLongitude - fromLongitude);
    const h = Math.sin(dLat / 2) ** 2 + Math.cos(toRadians(fromLatitude)) * Math.cos(toRadians(toLatitude)) * Math.sin(dLng / 2) ** 2;
    total += 2 * 6371 * Math.asin(Math.sqrt(h));
  }
  return total;
}
