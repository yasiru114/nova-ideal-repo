// Drivers, their vehicles and their verification documents.

import { apiPath, http } from '../core/http.js';

export const VEHICLE_STATUSES = ['ACTIVE', 'MAINTENANCE', 'INACTIVE'];

/** Seats taken on each trip against the vehicle's capacity. */
export function seatUsage(driver) {
  const capacity = driver?.vehicle?.capacity ?? 0;
  const morningUsed = driver?.morningSeatsUsed ?? 0;
  const afternoonUsed = driver?.afternoonSeatsUsed ?? 0;
  return {
    capacity,
    morningUsed,
    afternoonUsed,
    morningFree: Math.max(0, capacity - morningUsed),
    afternoonFree: Math.max(0, capacity - afternoonUsed),
  };
}

/** Seats still free for a subscription plan (BOTH needs a seat on both trips). */
export function freeSeatsForPlan(driver, plan) {
  const seats = seatUsage(driver);
  if (plan === 'MORNING') {
    return seats.morningFree;
  }
  if (plan === 'AFTERNOON') {
    return seats.afternoonFree;
  }
  return Math.min(seats.morningFree, seats.afternoonFree);
}

/** Approved, not suspended, with an active account and vehicle: may carry students. */
export function canOperate(driver) {
  return (
    driver.verificationStatus === 'APPROVED' &&
    !driver.suspended &&
    driver.accountStatus === 'ACTIVE' &&
    driver.vehicle?.status === 'ACTIVE'
  );
}

/** Free-text search over name, phone, number plate and vehicle model. */
export function filterDrivers(drivers, { search = '', state = '' } = {}) {
  const needle = search.trim().toLowerCase();
  return drivers.filter((driver) => {
    if (state === 'SUSPENDED' && !driver.suspended) {
      return false;
    }
    if (state === 'STANDBY' && !driver.standby) {
      return false;
    }
    if (state && state !== 'SUSPENDED' && state !== 'STANDBY' && driver.verificationStatus !== state) {
      return false;
    }
    if (!needle) {
      return true;
    }
    const haystack = [driver.fullName, driver.phone, driver.email, driver.vehicle?.registrationNo, driver.vehicle?.model]
      .filter(Boolean)
      .join(' ')
      .toLowerCase();
    return haystack.includes(needle);
  });
}

/** Counts used on the verification page: how complete a driver's document set is. */
export function documentProgress(slots) {
  const list = slots ?? [];
  const required = list.filter((slot) => slot.required);
  return {
    total: list.length,
    uploaded: list.filter((slot) => slot.document).length,
    approved: list.filter((slot) => slot.document?.status === 'APPROVED').length,
    rejected: list.filter((slot) => slot.document?.status === 'REJECTED').length,
    missingRequired: required.filter((slot) => !slot.document).map((slot) => slot.label),
  };
}

/** One sentence about a driver's documents: "3 of 5 documents approved, 1 rejected." */
export function documentSummary(slots) {
  const progress = documentProgress(slots);
  if (progress.total === 0) {
    return 'No documents are required.';
  }
  const parts = [`${progress.approved} of ${progress.total} documents approved`];
  if (progress.rejected > 0) {
    parts.push(`${progress.rejected} rejected`);
  }
  const waiting = progress.uploaded - progress.approved - progress.rejected;
  if (waiting > 0) {
    parts.push(`${waiting} awaiting review`);
  }
  const missing = progress.missingRequired.length > 0 ? ` Not uploaded yet: ${progress.missingRequired.join(', ')}.` : '';
  return `${parts.join(', ')}.${missing}`;
}

/** Adds `seats` (seat usage per trip) to a driver for the views. */
export function describeDriver(driver) {
  return { ...driver, seats: seatUsage(driver) };
}

/** The choices of the "Show" filter on the drivers page. */
export const DRIVER_STATE_FILTERS = [
  { value: 'APPROVED', label: 'Approved' },
  { value: 'UNDER_REVIEW', label: 'Under review' },
  { value: 'PENDING_DOCUMENTS', label: 'Awaiting documents' },
  { value: 'REJECTED', label: 'Rejected' },
  { value: 'SUSPENDED', label: 'Suspended' },
  { value: 'STANDBY', label: 'Standby drivers' },
];

/** The choices of the queue filter on the verification page; the first one is the default. */
export const VERIFICATION_FILTERS = [
  { value: 'UNDER_REVIEW', label: 'Under review' },
  { value: 'PENDING_DOCUMENTS', label: 'Awaiting documents' },
  { value: 'REJECTED', label: 'Rejected' },
  { value: 'APPROVED', label: 'Approved' },
  { value: '', label: 'All drivers' },
];

/** Converts the vehicle form (strings) into the VehicleRequest the server expects. */
export function toVehicleRequest(values) {
  const year = String(values.modelYear ?? '').trim();
  return {
    registrationNo: String(values.registrationNo ?? '').trim(),
    model: String(values.model ?? '').trim() || null,
    modelYear: year === '' ? null : Number(year),
    capacity: Number(values.capacity),
    airConditioned: Boolean(values.airConditioned),
    femaleAttendant: Boolean(values.femaleAttendant),
    status: values.status || 'ACTIVE',
  };
}

export const DriverModel = {
  /** Every driver, or only those in one verification status. */
  list(status) {
    return http.get('/api/admin/drivers', { query: { status } });
  },

  /** { driver, documents, assignments, reviews } */
  get(id) {
    return http.get(apiPath`/api/admin/drivers/${id}`);
  },

  approve(id) {
    return http.post(apiPath`/api/admin/drivers/${id}/approve`);
  },

  reject(id, reason) {
    return http.post(apiPath`/api/admin/drivers/${id}/reject`, { reason: reason.trim() });
  },

  suspend(id, reason) {
    return http.post(apiPath`/api/admin/drivers/${id}/suspend`, { reason: reason.trim() });
  },

  reinstate(id) {
    return http.post(apiPath`/api/admin/drivers/${id}/reinstate`);
  },

  setStandby(id, value) {
    return http.put(apiPath`/api/admin/drivers/${id}/standby`, undefined, { query: { value: Boolean(value) } });
  },

  saveVehicle(id, values) {
    return http.put(apiPath`/api/admin/drivers/${id}/vehicle`, toVehicleRequest(values));
  },

  /** Marks one document APPROVED, REJECTED or PENDING. Returns the driver's updated document slots. */
  reviewDocument(driverId, documentId, { status, note }) {
    return http.put(apiPath`/api/admin/drivers/${driverId}/documents/${documentId}`, {
      status,
      note: String(note ?? '').trim() || null,
    });
  },

  /** Downloads a document with the bearer token. Returns { blob, contentType, fileName }. */
  documentFile(driverId, documentId) {
    return http.getBlob(apiPath`/api/admin/drivers/${driverId}/documents/${documentId}/file`);
  },
};
