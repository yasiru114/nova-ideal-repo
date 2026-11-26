// Schools served by NovaSys.

import { apiPath, http } from '../core/http.js';

/** "07:30" from a time input -> "07:30:00" for the API. Empty stays null (the server keeps its value). */
function toApiTime(value) {
  const text = String(value ?? '').trim();
  if (!text) {
    return null;
  }
  return text.length === 5 ? `${text}:00` : text;
}

/** Client-side checks that mirror the server's rules. Returns { field: message } (empty when valid). */
export function validateSchool(values) {
  const problems = {};
  if (!String(values.name ?? '').trim()) {
    problems.name = 'Enter the school name';
  }
  const latitude = Number(values.latitude);
  const longitude = Number(values.longitude);
  if (String(values.latitude ?? '').trim() === '' || Number.isNaN(latitude) || latitude < -90 || latitude > 90) {
    problems.latitude = 'Click the map to choose the location';
  }
  if (String(values.longitude ?? '').trim() === '' || Number.isNaN(longitude) || longitude < -180 || longitude > 180) {
    problems.longitude = 'Click the map to choose the location';
  }
  return problems;
}

/** Converts the school form (strings) into the SchoolRequest the server expects. */
export function toSchoolRequest(values) {
  return {
    name: String(values.name ?? '').trim(),
    address: String(values.address ?? '').trim() || null,
    latitude: Number(values.latitude),
    longitude: Number(values.longitude),
    morningBell: toApiTime(values.morningBell),
    afternoonClose: toApiTime(values.afternoonClose),
  };
}

export const SchoolModel = {
  list() {
    return http.get('/api/schools');
  },

  create(values) {
    return http.post('/api/admin/schools', toSchoolRequest(values));
  },

  update(id, values) {
    return http.put(apiPath`/api/admin/schools/${id}`, toSchoolRequest(values));
  },
};
