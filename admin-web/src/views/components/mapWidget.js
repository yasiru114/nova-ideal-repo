// Map widget: a thin wrapper around Leaflet so page views never touch Leaflet directly.
//
// Leaflet's stylesheet and marker images are imported from the npm package and bundled by Vite;
// nothing is loaded from a CDN. Only the map tiles come from OpenStreetMap (attribution shown).
// Leaflet treats tooltip strings as HTML, so every label is escaped before it is handed over.

import L from 'leaflet';
import 'leaflet/dist/leaflet.css';
import markerIconUrl from 'leaflet/dist/images/marker-icon.png';
import markerIconRetinaUrl from 'leaflet/dist/images/marker-icon-2x.png';
import markerShadowUrl from 'leaflet/dist/images/marker-shadow.png';

import { escapeHtml, h } from '../../core/dom.js';
import { icon } from './icons.js';

const COLOMBO = [6.9, 79.88];
const TILE_URL = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const TILE_ATTRIBUTION = '&copy; <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener noreferrer">OpenStreetMap</a> contributors';

const pinIcon = L.icon({
  iconUrl: markerIconUrl,
  iconRetinaUrl: markerIconRetinaUrl,
  shadowUrl: markerShadowUrl,
  iconSize: [25, 41],
  iconAnchor: [12, 41],
  tooltipAnchor: [16, -28],
  shadowSize: [41, 41],
});

function isPosition(item) {
  return Number.isFinite(item?.latitude) && Number.isFinite(item?.longitude);
}

/** "2" for one stop, "2–3" for stops that follow each other, "2,5" for stops that do not. */
function joinStopTexts(texts) {
  const numbers = texts.map(Number);
  const consecutive = numbers.every((number, index) => Number.isInteger(number) && (index === 0 || number === numbers[index - 1] + 1));
  return texts.length > 1 && consecutive ? `${texts[0]}–${texts[texts.length - 1]}` : texts.join(',');
}

/**
 * Stops at one place (two children of one family) share one marker, so that no number hides
 * under another. The marker shows every number and its name lists every stop.
 */
function mergeStopsAtOnePlace(stops) {
  const places = new Map();
  for (const stop of stops) {
    const key = `${stop.latitude.toFixed(5)},${stop.longitude.toFixed(5)}`;
    const place = places.get(key);
    if (place) {
      place.texts.push(String(stop.text));
      place.labels.push(stop.label);
      place.done = place.done && Boolean(stop.done);
      place.next = place.next || Boolean(stop.next);
    } else {
      places.set(key, { ...stop, texts: [String(stop.text)], labels: [stop.label], done: Boolean(stop.done), next: Boolean(stop.next) });
    }
  }
  return [...places.values()].map((place) => ({ ...place, text: joinStopTexts(place.texts), label: place.labels.join('; ') }));
}

function vehicleIcon(vehicle) {
  const classes = ['map-vehicle', `map-vehicle--${vehicle.tone ?? 'live'}`, vehicle.selected && 'is-selected'];
  return L.divIcon({
    className: 'map-marker',
    html: h('div', { class: classes }, icon(vehicle.tone === 'sos' ? 'alert' : 'drivers', { size: 16 })),
    iconSize: [36, 36],
    iconAnchor: [18, 18],
    tooltipAnchor: [0, -18],
  });
}

function stopIcon(stop) {
  // The next stop is drawn larger; a marker that stands for several stops ("2–3") is wider.
  const height = stop.next ? 36 : 28;
  const width = Math.max(height, 12 + 9 * stop.text.length);
  const classes = ['map-stop', `map-stop--${String(stop.kind ?? 'pickup').toLowerCase()}`, stop.done && 'is-done', stop.next && 'is-next'];
  return L.divIcon({
    className: 'map-marker',
    html: h('div', { class: classes }, stop.text),
    iconSize: [width, height],
    iconAnchor: [width / 2, height / 2],
    tooltipAnchor: [0, -height / 2],
  });
}

function pointIcon(point) {
  return L.divIcon({
    className: 'map-marker',
    html: h('div', { class: `map-point map-point--${point.kind ?? 'school'}` }, icon(point.kind === 'sos' ? 'alert' : 'school', { size: 14 })),
    iconSize: [30, 30],
    iconAnchor: [15, 15],
    tooltipAnchor: [0, -15],
  });
}

function nameMarker(marker, label) {
  marker.bindTooltip(escapeHtml(label), { direction: 'top' });
  marker.getElement()?.setAttribute('aria-label', label);
}

/**
 * @param label       accessible name of the map region ("Live trips map")
 * @param onMapClick  ({ latitude, longitude }) => void, for choosing a location
 */
export function createMapWidget({ label, center = COLOMBO, zoom = 12, onMapClick = null, className = '' }) {
  const canvas = h('div', { class: 'map__canvas' });
  const notice = h('p', { class: 'map__notice', role: 'status', hidden: true }, 'Map tiles could not be loaded. Positions are still shown; check the internet connection.');
  const element = h('div', { class: `map ${className}`.trim(), role: 'region', 'aria-label': label }, canvas, notice);

  const map = L.map(canvas, { center, zoom, scrollWheelZoom: true });
  map.attributionControl.setPrefix('<a href="https://leafletjs.com" target="_blank" rel="noopener noreferrer">Leaflet</a>');

  const tiles = L.tileLayer(TILE_URL, { maxZoom: 19, attribution: TILE_ATTRIBUTION });
  tiles.on('tileerror', () => {
    notice.hidden = false;
  });
  tiles.on('tileload', () => {
    notice.hidden = true;
  });
  tiles.addTo(map);

  const layers = {
    circles: L.layerGroup().addTo(map),
    route: L.layerGroup().addTo(map),
    track: L.layerGroup().addTo(map),
    stops: L.layerGroup().addTo(map),
    points: L.layerGroup().addTo(map),
    vehicles: L.layerGroup().addTo(map),
    pin: L.layerGroup().addTo(map),
  };
  const vehicleMarkers = new Map(); // vehicle id -> { marker, signature }
  let pendingFit = false;
  let destroyed = false;

  if (onMapClick) {
    map.on('click', (event) => onMapClick({ latitude: event.latlng.lat, longitude: event.latlng.lng }));
    canvas.classList.add('map__canvas--pick');
  }

  function hasSize() {
    const size = map.getSize();
    return size.x > 0 && size.y > 0;
  }

  function drawnPositions() {
    const positions = [];
    for (const group of Object.values(layers)) {
      group.eachLayer((layer) => {
        if (typeof layer.getLatLngs === 'function') {
          positions.push(...layer.getLatLngs().flat());
        } else if (typeof layer.getLatLng === 'function') {
          positions.push(layer.getLatLng());
        }
      });
    }
    return positions;
  }

  function fitNow() {
    const positions = drawnPositions();
    if (positions.length === 0) {
      map.setView(center, zoom);
    } else if (positions.length === 1) {
      map.setView(positions[0], 15);
    } else {
      map.fitBounds(L.latLngBounds(positions), { padding: [36, 36], maxZoom: 16 });
    }
  }

  // The map must be told when its box changes size (first layout, tab shown, window resized).
  const onResize = () => {
    if (destroyed) {
      return;
    }
    map.invalidateSize();
    if (pendingFit && hasSize()) {
      pendingFit = false;
      fitNow();
    }
  };
  const resizeObserver = typeof ResizeObserver === 'function' ? new ResizeObserver(onResize) : null;
  if (resizeObserver) {
    resizeObserver.observe(canvas);
  } else {
    window.addEventListener('resize', onResize);
  }

  return {
    el: element,

    /**
     * Shows one marker per vehicle and moves existing markers instead of recreating them.
     * vehicles: [{ id, latitude, longitude, label, tone: 'live' | 'stale' | 'sos', selected }]
     */
    setVehicles(vehicles, { onSelect = null } = {}) {
      const seen = new Set();
      for (const vehicle of vehicles.filter(isPosition)) {
        seen.add(vehicle.id);
        const signature = `${vehicle.tone}|${Boolean(vehicle.selected)}|${vehicle.label}`;
        const existing = vehicleMarkers.get(vehicle.id);
        if (existing) {
          existing.marker.setLatLng([vehicle.latitude, vehicle.longitude]);
          if (existing.signature !== signature) {
            existing.marker.setIcon(vehicleIcon(vehicle));
            existing.marker.unbindTooltip();
            nameMarker(existing.marker, vehicle.label);
            existing.signature = signature;
          }
        } else {
          const marker = L.marker([vehicle.latitude, vehicle.longitude], { icon: vehicleIcon(vehicle), keyboard: true, zIndexOffset: 500 });
          marker.addTo(layers.vehicles);
          nameMarker(marker, vehicle.label);
          if (onSelect) {
            marker.on('click', () => onSelect(vehicle.id));
          }
          vehicleMarkers.set(vehicle.id, { marker, signature });
        }
      }
      for (const [id, entry] of vehicleMarkers) {
        if (!seen.has(id)) {
          layers.vehicles.removeLayer(entry.marker);
          vehicleMarkers.delete(id);
        }
      }
    },

    /**
     * Draws a planned route: the line that leads to each stop and a numbered marker on each stop.
     * Called without arguments it removes the route.
     *
     * legs:     [{ points: [[latitude, longitude], ...], state: 'done' | 'next' | null }], one per
     *           stop in driving order. A leg along roads has many points, a straight one has two.
     * stops:    [{ latitude, longitude, text, label, kind: 'START' | 'PICKUP' | 'SCHOOL' | 'DROPOFF', done, next }]
     *           `text` is what the marker shows: the stop's number in the driving order, or "S".
     * straight: true when the legs join the stops directly instead of following roads (drawn dotted)
     */
    setRoute({ legs = [], stops = [], straight = false } = {}) {
      layers.route.clearLayers();
      layers.stops.clearLayers();

      const lines = legs.filter((leg) => leg.points.length > 1);
      if (lines.length > 0 && !straight) {
        // A white edge under the coloured line keeps a road path readable on the street map.
        L.polyline(lines.map((leg) => leg.points), { className: 'map-route-edge', weight: 9, interactive: false }).addTo(layers.route);
      }
      let nextLine = null;
      for (const leg of lines) {
        const classes = ['map-route-line', straight && 'map-route-line--straight', leg.state && `map-route-line--${leg.state}`];
        const line = L.polyline(leg.points, { className: classes.filter(Boolean).join(' '), weight: leg.state === 'next' ? 7 : 5, interactive: false });
        line.addTo(layers.route);
        if (leg.state === 'next') {
          nextLine = line;
        }
      }
      // Shapes lie in the order they were added. Keep the leg to the next stop above the other
      // legs, the recorded track above the plan and the geofences below everything.
      nextLine?.bringToFront();
      layers.track.eachLayer((layer) => layer.bringToFront());
      layers.circles.eachLayer((layer) => layer.bringToBack());

      for (const stop of mergeStopsAtOnePlace(stops.filter(isPosition))) {
        const marker = L.marker([stop.latitude, stop.longitude], { icon: stopIcon(stop), keyboard: false, zIndexOffset: stop.next ? 250 : 0 }).addTo(layers.stops);
        nameMarker(marker, stop.label);
      }
    },

    /**
     * Draws the GPS track recorded during a trip: a thin line on top of the planned route, so
     * the plan stays visible under it. points: [[latitude, longitude], ...]
     */
    setTrack(points) {
      layers.track.clearLayers();
      if (points.length > 1) {
        L.polyline(points, { className: 'map-track-line', weight: 3, interactive: false }).addTo(layers.track);
      }
    },

    /** Draws geofences. circles: [{ latitude, longitude, radiusMeters, label, kind }] */
    setCircles(circles) {
      layers.circles.clearLayers();
      for (const circle of circles.filter(isPosition)) {
        const shape = L.circle([circle.latitude, circle.longitude], {
          radius: circle.radiusMeters,
          className: `map-fence map-fence--${String(circle.kind ?? 'pickup').toLowerCase()}`,
          weight: 1.5,
        }).addTo(layers.circles);
        shape.bindTooltip(escapeHtml(circle.label), { sticky: true });
        shape.bringToBack();
      }
    },

    /** Shows labelled places such as schools. points: [{ latitude, longitude, label, kind }] */
    setPoints(points) {
      layers.points.clearLayers();
      for (const point of points.filter(isPosition)) {
        const marker = L.marker([point.latitude, point.longitude], { icon: pointIcon(point), keyboard: false }).addTo(layers.points);
        nameMarker(marker, point.label);
      }
    },

    /** Shows (or with null removes) the single pin used to choose a location. */
    setPin(position) {
      layers.pin.clearLayers();
      if (isPosition(position)) {
        L.marker([position.latitude, position.longitude], { icon: pinIcon, keyboard: false, alt: 'Chosen location' }).addTo(layers.pin);
      }
    },

    /** Zooms so that everything drawn is visible. Waits until the map has a size. */
    fit() {
      if (hasSize()) {
        fitNow();
      } else {
        pendingFit = true;
      }
    },

    focusOn(latitude, longitude, zoomLevel = 15) {
      if (Number.isFinite(latitude) && Number.isFinite(longitude)) {
        pendingFit = false;
        map.setView([latitude, longitude], Math.max(map.getZoom(), zoomLevel));
      }
    },

    /** Removes the Leaflet map and its listeners. Controllers call this from dispose(). */
    destroy() {
      if (destroyed) {
        return;
      }
      destroyed = true;
      if (resizeObserver) {
        resizeObserver.disconnect();
      } else {
        window.removeEventListener('resize', onResize);
      }
      vehicleMarkers.clear();
      map.remove();
    },
  };
}
