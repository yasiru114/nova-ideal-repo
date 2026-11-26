// Business settings published by the server (stale-location limit, service fee rate ...).

import { http } from '../core/http.js';
import { DEFAULT_STALE_SECONDS } from './TripModel.js';

/**
 * Minutes the server adds for every stop when it estimates the time of a route or a trip
 * (docs/CLIENT_GUIDE.md, section 5a). The driving time comes from averageSpeedKmh.
 */
export const MINUTES_PER_STOP = 2;

/** Fills in defaults so pages keep working with the values the backend ships with. */
export function shapeSettings(dto) {
  const source = dto ?? {};
  const stale = Number(source.staleLocationSeconds);
  const commission = Number(source.commissionRate);
  const speed = Number(source.averageSpeedKmh);
  return {
    timezone: source.timezone ?? 'Asia/Colombo',
    staleLocationSeconds: Number.isFinite(stale) && stale > 0 ? stale : DEFAULT_STALE_SECONDS,
    commissionRate: Number.isFinite(commission) ? commission : 0.05,
    paymentDueDay: source.paymentDueDay ?? null,
    // The speed the server assumes when it turns road distance into driving time; null when unknown.
    averageSpeedKmh: Number.isFinite(speed) && speed > 0 ? speed : null,
    // False when the server is set up without a routing server: every route is then straight lines.
    roadDirections: source.roadDirections !== false,
  };
}

export const SettingsModel = {
  async get() {
    return shapeSettings(await http.get('/api/settings'));
  },
};
