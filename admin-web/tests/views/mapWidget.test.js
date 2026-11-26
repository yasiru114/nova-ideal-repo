// Leaflet treats tooltip strings as HTML, so the map widget is the one place where text from the
// server is handed to a library as an HTML string. These tests pin down that it is escaped first.

import L from 'leaflet';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { createMapWidget } from '../../src/views/components/mapWidget.js';

const ATTACK = '<img src=x onerror="alert(1)">';

describe('map widget', () => {
  let widget;

  function build(options = {}) {
    widget = createMapWidget({ label: 'Live trips map', ...options });
    document.body.appendChild(widget.el);
    return widget;
  }

  afterEach(() => {
    widget?.destroy();
    widget = null;
  });

  it('is a labelled region with the OpenStreetMap attribution', () => {
    build();
    expect(widget.el.getAttribute('role')).toBe('region');
    expect(widget.el.getAttribute('aria-label')).toBe('Live trips map');
    const attribution = widget.el.querySelector('.leaflet-control-attribution');
    expect(attribution.textContent).toContain('OpenStreetMap');
    expect(attribution.querySelector('a[href="https://www.openstreetmap.org/copyright"]')).not.toBeNull();
  });

  it('escapes names before Leaflet turns them into tooltip HTML', () => {
    const bindTooltip = vi.spyOn(L.Layer.prototype, 'bindTooltip');
    build();

    widget.setVehicles([{ id: 1, latitude: 6.9, longitude: 79.86, label: ATTACK, tone: 'live' }]);
    widget.setPoints([{ latitude: 6.91, longitude: 79.87, label: ATTACK, kind: 'school' }]);
    widget.setRoute({ stops: [{ latitude: 6.92, longitude: 79.88, label: ATTACK, text: '1', kind: 'PICKUP' }] });

    expect(bindTooltip).toHaveBeenCalledTimes(3);
    for (const [content] of bindTooltip.mock.calls) {
      expect(content).toBe('&lt;img src=x onerror=&quot;alert(1)&quot;&gt;');
    }
    // The accessible name is an attribute, where the raw text is safe.
    const markers = widget.el.querySelectorAll('.leaflet-marker-icon');
    expect(markers).toHaveLength(3);
    expect(markers[0].getAttribute('aria-label')).toBe(ATTACK);
    expect(widget.el.querySelector('img[src="x"]')).toBeNull();
  });

  it('shows the escaped name as plain text when the tooltip opens', () => {
    build();
    widget.setPoints([{ latitude: 6.91, longitude: 79.87, label: ATTACK, kind: 'school' }]);
    const marker = widget.el.querySelector('.leaflet-marker-icon');

    marker.dispatchEvent(new MouseEvent('mouseover', { bubbles: true }));

    const tooltip = widget.el.querySelector('.leaflet-tooltip');
    expect(tooltip).not.toBeNull();
    expect(tooltip.textContent).toBe(ATTACK);
    expect(tooltip.querySelector('img')).toBeNull();
  });

  it('moves an existing vehicle marker instead of recreating it, and removes vehicles that are gone', () => {
    build();
    widget.setVehicles([
      { id: 1, latitude: 6.9, longitude: 79.86, label: 'Ruwan Jayasinghe', tone: 'live' },
      { id: 2, latitude: 6.95, longitude: 79.9, label: 'Sunil Bandara', tone: 'stale' },
    ]);
    const before = widget.el.querySelector('.leaflet-marker-icon');
    expect(widget.el.querySelectorAll('.map-vehicle')).toHaveLength(2);
    expect(widget.el.querySelector('.map-vehicle--stale')).not.toBeNull();

    widget.setVehicles([{ id: 1, latitude: 6.91, longitude: 79.87, label: 'Ruwan Jayasinghe', tone: 'live' }]);

    expect(widget.el.querySelectorAll('.map-vehicle')).toHaveLength(1);
    expect(widget.el.querySelector('.leaflet-marker-icon')).toBe(before);
  });

  it('skips items without usable coordinates', () => {
    build();
    widget.setVehicles([{ id: 1, latitude: null, longitude: 79.86, label: 'No fix yet', tone: 'live' }]);
    widget.setPoints([{ latitude: undefined, longitude: undefined, label: 'Nowhere' }]);
    expect(widget.el.querySelectorAll('.leaflet-marker-icon')).toHaveLength(0);
  });

  it('reports a click on the map as a position, for choosing a school location', () => {
    const onMapClick = vi.fn();
    build({ onMapClick, center: [6.9, 79.88] });
    const canvas = widget.el.querySelector('.map__canvas');
    expect(canvas.classList.contains('map__canvas--pick')).toBe(true);

    canvas.dispatchEvent(new MouseEvent('click', { bubbles: true, clientX: 0, clientY: 0 }));

    expect(onMapClick).toHaveBeenCalledTimes(1);
    const [position] = onMapClick.mock.calls[0];
    expect(position.latitude).toBeCloseTo(6.9, 1);
    expect(position.longitude).toBeCloseTo(79.88, 1);
  });

  it('shows and removes the pin of a chosen location', () => {
    build();
    widget.setPin({ latitude: 6.9, longitude: 79.86 });
    expect(widget.el.querySelector('img.leaflet-marker-icon').getAttribute('alt')).toBe('Chosen location');
    widget.setPin(null);
    expect(widget.el.querySelector('img.leaflet-marker-icon')).toBeNull();
  });

  describe('a planned route', () => {
    const START = { latitude: 6.86, longitude: 79.9, label: 'Start', text: 'S', kind: 'START' };
    const HOME = { latitude: 6.87, longitude: 79.89, label: 'Stop 1: 12 Temple Road', text: '1', kind: 'PICKUP' };
    const SCHOOL = { latitude: 6.9, longitude: 79.86, label: 'Stop 2: Royal College', text: '2', kind: 'SCHOOL' };
    // A road bends: its line has more points than the two stops it joins.
    const roadToHome = [[6.86, 79.9], [6.862, 79.897], [6.866, 79.893], [6.87, 79.89]];
    const roadToSchool = [[6.87, 79.89], [6.878, 79.884], [6.885, 79.871], [6.893, 79.864], [6.9, 79.86]];
    const shapes = () => Array.from(widget.el.querySelectorAll('.leaflet-overlay-pane path'));
    const stopTexts = () => Array.from(widget.el.querySelectorAll('.map-stop')).map((stop) => stop.textContent);

    it('draws one line per leg along the road, on a white edge, and a numbered marker per stop', () => {
      build();
      widget.setRoute({ legs: [{ points: [] }, { points: roadToHome }, { points: roadToSchool }], stops: [START, HOME, SCHOOL] });

      expect(widget.el.querySelectorAll('path.map-route-line')).toHaveLength(2);
      expect(widget.el.querySelectorAll('path.map-route-edge')).toHaveLength(1);
      expect(widget.el.querySelector('path.map-route-line--straight')).toBeNull();
      // The edge lies under the legs.
      expect(shapes()[0].classList.contains('map-route-edge')).toBe(true);
      expect(stopTexts()).toEqual(['S', '1', '2']);
      expect(widget.el.querySelector('.map-stop--start').textContent).toBe('S');
      expect(widget.el.querySelector('.map-stop--pickup').textContent).toBe('1');
      expect(widget.el.querySelector('.map-stop--school').textContent).toBe('2');
      const names = Array.from(widget.el.querySelectorAll('.leaflet-marker-icon')).map((marker) => marker.getAttribute('aria-label'));
      expect(names).toEqual(['Start', 'Stop 1: 12 Temple Road', 'Stop 2: Royal College']);
    });

    it('hands every point of a road to the map, not only its ends', () => {
      const polyline = vi.spyOn(L, 'polyline');
      build();
      widget.setRoute({ legs: [{ points: [] }, { points: roadToHome }, { points: roadToSchool }], stops: [START, HOME, SCHOOL] });

      const legs = polyline.mock.calls.filter(([, options]) => options.className.startsWith('map-route-line'));
      expect(legs.map(([points]) => points)).toEqual([roadToHome, roadToSchool]);
      const [edge] = polyline.mock.calls.find(([, options]) => options.className === 'map-route-edge');
      expect(edge).toEqual([roadToHome, roadToSchool]);
    });

    it('draws straight lines dotted and without the edge', () => {
      build();
      widget.setRoute({
        legs: [{ points: [] }, { points: [[6.86, 79.9], [6.87, 79.89]] }, { points: [[6.87, 79.89], [6.9, 79.86]] }],
        stops: [START, HOME, SCHOOL],
        straight: true,
      });

      expect(widget.el.querySelectorAll('path.map-route-line.map-route-line--straight')).toHaveLength(2);
      expect(widget.el.querySelector('path.map-route-edge')).toBeNull();
    });

    it('marks the legs and stops that are done and emphasises the next stop', () => {
      build();
      widget.setRoute({
        legs: [{ points: roadToHome, state: 'done' }, { points: roadToSchool, state: 'next' }, { points: [[6.9, 79.86], [6.91, 79.85]], state: null }],
        stops: [
          { ...HOME, done: true },
          { ...SCHOOL, next: true },
          { latitude: 6.91, longitude: 79.85, label: 'Stop 3: Visakha Vidyalaya', text: '3', kind: 'SCHOOL' },
        ],
      });

      expect(widget.el.querySelectorAll('path.map-route-line--done')).toHaveLength(1);
      expect(widget.el.querySelectorAll('path.map-route-line--next')).toHaveLength(1);
      // The leg to the next stop lies above the other legs and is the thickest.
      expect(shapes().at(-1).classList.contains('map-route-line--next')).toBe(true);
      expect(Number(shapes().at(-1).getAttribute('stroke-width'))).toBeGreaterThan(Number(widget.el.querySelector('path.map-route-line--done').getAttribute('stroke-width')));
      expect(widget.el.querySelector('.map-stop.is-done').textContent).toBe('1');
      expect(widget.el.querySelector('.map-stop.is-next').textContent).toBe('2');
      expect(widget.el.querySelectorAll('.map-stop.is-next')).toHaveLength(1);
      // The next stop's marker is larger than the others.
      const size = (stop) => Number.parseInt(stop.closest('.leaflet-marker-icon').style.height, 10);
      expect(size(widget.el.querySelector('.map-stop.is-next'))).toBeGreaterThan(size(widget.el.querySelector('.map-stop.is-done')));
    });

    it('shows stops at one place as a single marker that carries every number', () => {
      build();
      widget.setRoute({
        stops: [
          { ...HOME, done: true },
          { ...HOME, label: 'Stop 2: 12 Temple Road', text: '2', next: true },
          { ...SCHOOL, text: '3' },
          { ...HOME, label: 'Stop 5: 12 Temple Road', text: '5' },
        ],
      });

      // Stops 1 and 2 follow each other; stop 5 returns to the same place later.
      expect(stopTexts()).toEqual(['1,2,5', '3']);
      const marker = widget.el.querySelector('.leaflet-marker-icon');
      expect(marker.getAttribute('aria-label')).toBe('Stop 1: 12 Temple Road; Stop 2: 12 Temple Road; Stop 5: 12 Temple Road');
      // The shared marker is done only when all of its stops are, and next when one of them is.
      expect(widget.el.querySelector('.map-stop.is-done')).toBeNull();
      expect(widget.el.querySelector('.map-stop.is-next').textContent).toBe('1,2,5');

      widget.setRoute({ stops: [HOME, { ...HOME, label: 'Stop 2: 12 Temple Road', text: '2' }] });
      expect(stopTexts()).toEqual(['1–2']);
      // A marker for several stops is wider than a marker for one.
      expect(Number.parseInt(widget.el.querySelector('.leaflet-marker-icon').style.width, 10)).toBeGreaterThan(28);
    });

    it('skips stops without a position and legs without a line', () => {
      build();
      widget.setRoute({
        legs: [{ points: [] }, { points: [[6.87, 79.89]] }, { points: roadToSchool }],
        stops: [START, { latitude: null, longitude: null, label: 'Nowhere', text: '1', kind: 'PICKUP' }, SCHOOL],
      });
      expect(widget.el.querySelectorAll('path.map-route-line')).toHaveLength(1);
      expect(stopTexts()).toEqual(['S', '2']);
    });

    it('replaces the route on the next call and removes it when called without one', () => {
      build();
      widget.setRoute({ legs: [{ points: [] }, { points: roadToHome }, { points: roadToSchool }], stops: [START, HOME, SCHOOL] });
      widget.setRoute({ legs: [{ points: [] }, { points: roadToSchool }], stops: [HOME, SCHOOL] });
      expect(widget.el.querySelectorAll('path.map-route-line')).toHaveLength(1);
      expect(stopTexts()).toEqual(['1', '2']);

      widget.setRoute();
      expect(shapes()).toHaveLength(0);
      expect(stopTexts()).toEqual([]);
    });

    it('keeps the recorded track above the plan and the geofences below it', () => {
      build();
      widget.setTrack([[6.86, 79.9], [6.865, 79.895], [6.87, 79.89]]);
      widget.setCircles([
        { latitude: 6.9, longitude: 79.86, radiusMeters: 200, label: ATTACK, kind: 'SCHOOL' },
        { latitude: null, longitude: null, radiusMeters: 150, label: 'No position', kind: 'PICKUP' },
      ]);
      widget.setRoute({ legs: [{ points: [] }, { points: roadToHome }, { points: roadToSchool, state: 'next' }], stops: [START, HOME, SCHOOL] });

      expect(widget.el.querySelectorAll('path.map-track-line')).toHaveLength(1);
      expect(widget.el.querySelectorAll('path.map-fence')).toHaveLength(1);
      expect(widget.el.querySelector('path.map-fence--school')).not.toBeNull();
      const order = shapes().map((shape) => shape.getAttribute('class').split(' ')[0]);
      expect(order).toEqual(['map-fence', 'map-route-edge', 'map-route-line', 'map-route-line', 'map-track-line']);

      // An empty track, no fences and no route remove every shape.
      widget.setTrack([]);
      widget.setCircles([]);
      widget.setRoute();
      expect(shapes()).toHaveLength(0);
      expect(widget.el.querySelector('img[src="x"]')).toBeNull();
    });
  });

  it('fit() zooms to everything drawn once the map has a size', () => {
    // jsdom has no layout: give every element a size so Leaflet believes the map is visible.
    vi.spyOn(Element.prototype, 'clientWidth', 'get').mockReturnValue(800);
    vi.spyOn(Element.prototype, 'clientHeight', 'get').mockReturnValue(600);
    const fitBounds = vi.spyOn(L.Map.prototype, 'fitBounds');
    const setView = vi.spyOn(L.Map.prototype, 'setView');
    build();

    widget.setVehicles([{ id: 1, latitude: 6.88, longitude: 79.88, label: 'Ruwan Jayasinghe', tone: 'live' }]);
    setView.mockClear();
    widget.fit();
    // One position: centre on it.
    expect(setView).toHaveBeenCalledWith(expect.objectContaining({ lat: 6.88, lng: 79.88 }), 15);

    // A road that swings out to the east: the map must fit the whole line, not only the stops.
    widget.setRoute({
      legs: [{ points: [] }, { points: [[6.86, 79.9], [6.88, 79.93], [6.9, 79.86]] }],
      stops: [
        { latitude: 6.86, longitude: 79.9, label: 'Start', text: 'S', kind: 'START' },
        { latitude: 6.9, longitude: 79.86, label: 'Stop 1', text: '1', kind: 'SCHOOL' },
      ],
    });
    widget.setCircles([{ latitude: 6.95, longitude: 79.8, radiusMeters: 200, label: 'School geofence', kind: 'SCHOOL' }]);
    widget.fit();

    const [bounds] = fitBounds.mock.calls.at(-1);
    expect(bounds.getSouth()).toBeCloseTo(6.86, 5);
    expect(bounds.getNorth()).toBeCloseTo(6.95, 5);
    expect(bounds.getWest()).toBeCloseTo(79.8, 5);
    expect(bounds.getEast()).toBeCloseTo(79.93, 5);
  });

  it('fit() with nothing drawn returns to the starting view, and focusOn() centres on a position', () => {
    vi.spyOn(Element.prototype, 'clientWidth', 'get').mockReturnValue(800);
    vi.spyOn(Element.prototype, 'clientHeight', 'get').mockReturnValue(600);
    const setView = vi.spyOn(L.Map.prototype, 'setView');
    build({ center: [6.9, 79.88], zoom: 12 });
    setView.mockClear();

    widget.fit();
    expect(setView).toHaveBeenLastCalledWith([6.9, 79.88], 12);

    widget.focusOn(6.95, 79.8, 16);
    expect(setView).toHaveBeenLastCalledWith([6.95, 79.8], 16);

    setView.mockClear();
    widget.focusOn(null, undefined);
    expect(setView).not.toHaveBeenCalled();
  });

  it('destroy() removes the Leaflet map and can be called twice', () => {
    build();
    const removeListener = vi.spyOn(window, 'removeEventListener');
    widget.destroy();
    widget.destroy();
    expect(widget.el.querySelector('.leaflet-pane')).toBeNull();
    expect(removeListener).toHaveBeenCalledWith('resize', expect.any(Function));
  });
});
