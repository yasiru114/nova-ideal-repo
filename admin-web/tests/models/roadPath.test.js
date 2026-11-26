// The road of every leg arrives as an encoded polyline. These tests pin the decoder to the
// published reference example and check how the lines of a planned route are built from it.

import { describe, expect, it } from 'vitest';

import { decodePolyline, legLines, lineLengthKm } from '../../src/models/roadPath.js';
import { encodePolyline } from '../helpers.js';

const REFERENCE = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';
const REFERENCE_POINTS = [[38.5, -120.2], [40.7, -120.95], [43.252, -126.453]];

describe('decodePolyline', () => {
  it('decodes the reference example of the format', () => {
    expect(decodePolyline(REFERENCE)).toEqual(REFERENCE_POINTS);
  });

  it('decodes a single position, and positions on both sides of the equator and of Greenwich', () => {
    expect(decodePolyline('_p~iF~ps|U')).toEqual([[38.5, -120.2]]);
    const points = [[6.9049, 79.8612], [-33.86882, 151.20929], [51.50735, -0.12776], [-0.00001, 0.00001], [0, 0]];
    expect(decodePolyline(encodePolyline(points))).toEqual(points);
  });

  it('keeps five decimal places, about one metre', () => {
    const [[latitude, longitude]] = decodePolyline(encodePolyline([[6.904912, 79.861249]]));
    expect(latitude).toBe(6.90491);
    expect(longitude).toBe(79.86125);
  });

  it('decodes a long road without drifting', () => {
    // 400 positions, each a few metres from the one before it.
    const road = Array.from({ length: 400 }, (unused, index) => [
      Math.round((6.9 + index * 0.00013) * 1e5) / 1e5,
      Math.round((79.86 - index * 0.00007) * 1e5) / 1e5,
    ]);
    const decoded = decodePolyline(encodePolyline(road));
    expect(decoded).toHaveLength(400);
    expect(decoded).toEqual(road);
  });

  it('gives no positions for a missing path', () => {
    expect(decodePolyline(null)).toEqual([]);
    expect(decodePolyline(undefined)).toEqual([]);
    expect(decodePolyline('')).toEqual([]);
    expect(decodePolyline(42)).toEqual([]);
    expect(decodePolyline({ path: REFERENCE })).toEqual([]);
  });

  it('keeps what it could read of a damaged path instead of failing', () => {
    // Cut in the middle of the third position.
    expect(decodePolyline(REFERENCE.slice(0, -3))).toEqual(REFERENCE_POINTS.slice(0, 2));
    // A latitude without its longitude.
    expect(decodePolyline('_p~iF')).toEqual([]);
    // Characters that cannot be part of an encoded polyline.
    expect(decodePolyline('_p~iF~ps|U _ulLnnqC')).toEqual([[38.5, -120.2]]);
    expect(decodePolyline('<script>')).toEqual([]);
    // A number that never ends.
    expect(decodePolyline('~~~~~~~~~~~~~~~~')).toEqual([]);
  });
});

describe('legLines', () => {
  const home = { latitude: 6.8649, longitude: 79.8997 };
  const first = { latitude: 6.872, longitude: 79.889 };
  const second = { latitude: 6.8892, longitude: 79.8571 };
  const roadToFirst = [[6.8649, 79.8997], [6.8668, 79.8975], [6.8695, 79.8931], [6.872, 79.889]];
  const roadToSecond = [[6.872, 79.889], [6.88, 79.878], [6.8892, 79.8571]];
  const stops = [
    { ...first, path: encodePolyline(roadToFirst) },
    { ...second, path: encodePolyline(roadToSecond) },
  ];

  it('follows the road to every stop', () => {
    expect(legLines(stops, { start: home })).toEqual([roadToFirst, roadToSecond]);
  });

  it('joins the stops with straight lines when the roads are not to be used', () => {
    expect(legLines(stops, { start: home, roads: false })).toEqual([
      [[6.8649, 79.8997], [6.872, 79.889]],
      [[6.872, 79.889], [6.8892, 79.8571]],
    ]);
  });

  it('draws a straight line for a leg whose path is missing or damaged', () => {
    const lines = legLines([{ ...first, path: null }, { ...second, path: '<script>' }], { start: home });
    expect(lines).toEqual([
      [[6.8649, 79.8997], [6.872, 79.889]],
      [[6.872, 79.889], [6.8892, 79.8571]],
    ]);
  });

  it('draws nothing to the first stop when the route has no separate start', () => {
    // A stored route: its first stop is the start itself, and no road leads to it.
    const route = [{ ...home, path: null }, ...stops];
    expect(legLines(route)).toEqual([[], roadToFirst, roadToSecond]);
    expect(legLines(route, { roads: false })).toEqual([[], [[6.8649, 79.8997], [6.872, 79.889]], [[6.872, 79.889], [6.8892, 79.8571]]]);
  });

  it('draws nothing between two stops at the same place', () => {
    // Two children of one home: the second stop carries a path of a single point.
    const sibling = { ...first, path: encodePolyline([[6.872, 79.889]]) };
    const lines = legLines([stops[0], sibling, stops[1]], { start: home });
    expect(lines).toEqual([roadToFirst, [], roadToSecond]);
    expect(legLines([stops[0], sibling], { start: home, roads: false })[1]).toEqual([]);
  });

  it('skips a stop without a position and carries on from the stop before it', () => {
    const lines = legLines([{ ...first }, { latitude: null, longitude: null }, { ...second }], { start: home, roads: false });
    expect(lines).toEqual([
      [[6.8649, 79.8997], [6.872, 79.889]],
      [],
      [[6.872, 79.889], [6.8892, 79.8571]],
    ]);
  });

  it('gives one line per stop, and none for no stops', () => {
    expect(legLines([])).toEqual([]);
    expect(legLines(null)).toEqual([]);
    expect(legLines(stops)).toHaveLength(2);
  });
});

describe('lineLengthKm', () => {
  it('measures a line point to point', () => {
    // 0.01 degrees of latitude is about 1.11 km.
    expect(lineLengthKm([[6.9, 79.86], [6.91, 79.86]])).toBeCloseTo(1.112, 2);
    expect(lineLengthKm([[6.9, 79.86], [6.91, 79.86], [6.92, 79.86], [6.93, 79.86]])).toBeCloseTo(3.336, 2);
  });

  it('is longer along a bending road than straight between its ends', () => {
    const road = [[6.9, 79.86], [6.905, 79.865], [6.91, 79.86]];
    expect(lineLengthKm(road)).toBeGreaterThan(lineLengthKm([road[0], road[2]]));
  });

  it('is zero for a single point and for nothing', () => {
    expect(lineLengthKm([[6.9, 79.86]])).toBe(0);
    expect(lineLengthKm([])).toBe(0);
    expect(lineLengthKm(null)).toBe(0);
  });
});
