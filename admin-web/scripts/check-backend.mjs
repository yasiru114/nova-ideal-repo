// The part of `npm run check:browser` that talks to the backend without the browser.
//
// It has two jobs, and they are kept apart on purpose:
//
//   1. Setting the stage. The check needs a driver, a parent, children and a support ticket of
//      its own, so that it never touches the demo people. These are created the way the mobile
//      app would create them: each account registers itself and then acts with its own token.
//      The same goes for what happens on the road: the check's driver drives a trip of the
//      check's own children (start, positions, boarding, drop-off, end) with the driver's token.
//
//   2. Confirming. After every action in the browser, the check asks the API whether the action
//      really happened. The administrator account is used for this and can only read here:
//      signInToRead() returns an object that has get() and nothing else.
//
// No administrator action is ever sent from this file. Those all go through the page.

import { crc32, deflateSync } from 'node:zlib';

/** A failed request, with the server's status and message. */
export class BackendProblem extends Error {
  constructor(method, path, status, message) {
    super(`${method} ${path} answered ${status}: ${message}`);
    this.status = status;
    this.serverMessage = message;
  }
}

/** Sends one request and returns the JSON answer (null when the answer has no body). */
async function send(baseUrl, method, path, { token = null, body, form, query } = {}) {
  const url = new URL(path, baseUrl);
  for (const [key, value] of Object.entries(query ?? {})) {
    if (value !== null && value !== undefined && value !== '') {
      url.searchParams.set(key, String(value));
    }
  }
  const headers = { Accept: 'application/json' };
  if (token) {
    headers.Authorization = `Bearer ${token}`;
  }
  if (body !== undefined) {
    headers['Content-Type'] = 'application/json';
  }
  const response = await fetch(url, { method, headers, body: form ?? (body === undefined ? undefined : JSON.stringify(body)) });
  const text = await response.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = null;
  }
  if (!response.ok) {
    const details = data?.fieldErrors ? ` ${JSON.stringify(data.fieldErrors)}` : '';
    throw new BackendProblem(method, url.pathname, response.status, `${data?.message ?? response.statusText}${details}`);
  }
  return data;
}

/**
 * Signs in and returns a reader: { user, get(path, query) }. Used for the administrator, whose
 * account this script may only look with. The token stays inside this function.
 */
export async function signInToRead(baseUrl, identifier, password) {
  const answer = await send(baseUrl, 'POST', '/api/auth/login', { body: { identifier, password } });
  return {
    user: answer.user,
    get: (path, query) => send(baseUrl, 'GET', path, { token: answer.token, query }),
  };
}

/** True when the account can sign in with this password (used to show a password was not changed). */
export async function canSignIn(baseUrl, identifier, password) {
  try {
    await send(baseUrl, 'POST', '/api/auth/login', { body: { identifier, password } });
    return true;
  } catch (error) {
    if (error instanceof BackendProblem) {
      return false;
    }
    throw error;
  }
}

/**
 * Registers a new parent or driver, as the mobile app does, and returns the person with the
 * requests they can send for themselves: { ...details, user, get, post, put, upload }.
 */
async function register(baseUrl, details) {
  let answer = null;
  let { phone } = details;
  for (let attempt = 0; answer === null; attempt += 1) {
    try {
      answer = await send(baseUrl, 'POST', '/api/auth/register', { body: { ...details, phone } });
    } catch (error) {
      // 409: the phone number is taken (an earlier run in the same second). Try another one.
      if (!(error instanceof BackendProblem) || error.status !== 409 || attempt >= 3) {
        throw error;
      }
      phone = `+9479${String(Math.floor(Math.random() * 10_000_000)).padStart(7, '0')}`;
    }
  }
  const { token } = answer;
  return {
    ...details,
    phone,
    user: answer.user,
    get: (path, query) => send(baseUrl, 'GET', path, { token, query }),
    post: (path, body) => send(baseUrl, 'POST', path, { token, body }),
    put: (path, body) => send(baseUrl, 'PUT', path, { token, body }),
    upload: (path, form) => send(baseUrl, 'POST', path, { token, form }),
  };
}

// ---------------------------------------------------------------------------------------------
// Files a driver uploads
// ---------------------------------------------------------------------------------------------

/** A one-page PDF with a few lines of text. */
export function pdfFile(lines) {
  const escaped = lines.map((line) => line.replace(/[\\()]/g, '\\$&'));
  const page = escaped.map((line, index) => `BT /F1 ${index === 0 ? 20 : 12} Tf 60 ${770 - index * 26} Td (${line}) Tj ET`).join('\n');
  const objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>',
    `<< /Length ${page.length} >>\nstream\n${page}\nendstream`,
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  let text = '%PDF-1.4\n';
  const offsets = objects.map((object, index) => {
    const offset = text.length;
    text += `${index + 1} 0 obj\n${object}\nendobj\n`;
    return offset;
  });
  const tableAt = text.length;
  text += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n`;
  text += offsets.map((offset) => `${String(offset).padStart(10, '0')} 00000 n \n`).join('');
  text += `trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${tableAt}\n%%EOF\n`;
  return Buffer.from(text, 'latin1');
}

/** A small PNG picture: a card-like rectangle with two bands, standing in for a scanned document. */
export function pngFile(width = 360, height = 220) {
  const chunk = (type, data) => {
    const length = Buffer.alloc(4);
    length.writeUInt32BE(data.length);
    const body = Buffer.concat([Buffer.from(type, 'latin1'), data]);
    const check = Buffer.alloc(4);
    check.writeUInt32BE(crc32(body));
    return Buffer.concat([length, body, check]);
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0);
  header.writeUInt32BE(height, 4);
  header[8] = 8; // bits per colour
  header[9] = 2; // red, green, blue
  const rowLength = width * 3 + 1; // each row starts with a filter byte (0: none)
  const pixels = Buffer.alloc(rowLength * height);
  for (let y = 0; y < height; y += 1) {
    for (let x = 0; x < width; x += 1) {
      const border = x < 6 || y < 6 || x >= width - 6 || y >= height - 6;
      const band = y > 40 && y < 70;
      const [red, green, blue] = border ? [15, 76, 68] : band ? [20, 122, 108] : [233, 244, 241];
      pixels.set([red, green, blue], y * rowLength + 1 + x * 3);
    }
  }
  return Buffer.concat([Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]), chunk('IHDR', header), chunk('IDAT', deflateSync(pixels)), chunk('IEND', Buffer.alloc(0))]);
}

// ---------------------------------------------------------------------------------------------
// The records of one run
// ---------------------------------------------------------------------------------------------

/**
 * Registers a driver who is ready to be verified: profile filled in, a vehicle, the required
 * documents uploaded (PDF and PNG in turn, so the viewer is tried with both) and submitted.
 *
 * @param details  { fullName, phone, email, password, plate, school, home: { latitude, longitude } }
 */
export async function createDriver(baseUrl, { fullName, phone, email, password, plate, school, home }) {
  const driver = await register(baseUrl, {
    role: 'DRIVER',
    fullName,
    phone,
    email,
    password,
    licenseNo: `B${phone.slice(-7)}`,
    nicNo: `19${phone.slice(-7)}0V`,
  });
  driver.id = driver.user.driverId;
  driver.plate = plate;

  await driver.put('/api/driver/profile', {
    pricePerKm: 40,
    homeAddress: '12 Check Lane, Colombo 05',
    homeLatitude: home.latitude,
    homeLongitude: home.longitude,
    pickupAreas: 'Colombo 05, Colombo 06',
    bankName: 'Check Bank',
    bankAccountNo: `0001${phone.slice(-7)}`,
    schoolIds: [school.id],
  });
  await driver.put('/api/driver/vehicle', { registrationNo: plate, model: 'Toyota HiAce', modelYear: 2019, capacity: 8, airConditioned: true, femaleAttendant: false });

  const slots = await driver.get('/api/driver/documents');
  driver.documents = [];
  for (const [index, slot] of slots.filter((candidate) => candidate.required).entries()) {
    const asPdf = index % 2 === 0;
    const fileName = `${slot.docType.toLowerCase().replaceAll('_', '-')}.${asPdf ? 'pdf' : 'png'}`;
    const bytes = asPdf ? pdfFile([slot.label, fullName, 'A file made by npm run check:browser. It is not a real document.']) : pngFile();
    const form = new FormData();
    form.append('type', slot.docType);
    form.append('file', new Blob([bytes], { type: asPdf ? 'application/pdf' : 'image/png' }), fileName);
    await driver.upload('/api/driver/documents', form);
    driver.documents.push({ docType: slot.docType, label: slot.label, kind: asPdf ? 'pdf' : 'image', fileName });
  }
  await driver.post('/api/driver/documents/submit');
  return driver;
}

/** Registers a parent. */
export async function createParent(baseUrl, { fullName, phone, email, password }) {
  const parent = await register(baseUrl, { role: 'PARENT', fullName, phone, email, password, address: '7 Check Road, Colombo 05' });
  parent.id = parent.user.parentId;
  return parent;
}

/** The parent adds a child. Returns the StudentDto. */
export function addChild(parent, { fullName, school, latitude, longitude, pickupAddress }) {
  return parent.post('/api/parent/students', {
    fullName,
    dateOfBirth: '2016-05-14',
    schoolId: school.id,
    grade: 'Grade 4',
    pickupAddress,
    pickupLatitude: latitude,
    pickupLongitude: longitude,
    emergencyContactName: parent.fullName,
    emergencyContactPhone: parent.phone,
  });
}

/** The parent asks the driver for a seat and the driver accepts: the usual way a child gets a driver. */
export async function seatChild(parent, driver, child) {
  const request = await parent.post('/api/parent/requests', { studentId: child.id, driverId: driver.id, plan: 'BOTH', message: 'Seat requested by npm run check:browser.' });
  return driver.post(`/api/driver/requests/${request.id}/approve`);
}

/** The parent moves the pickup point of a child (everything else stays as it is). Returns the StudentDto. */
export function movePickupPoint(parent, child, { latitude, longitude }) {
  return parent.put(`/api/parent/students/${child.id}`, {
    fullName: child.fullName,
    dateOfBirth: child.dateOfBirth,
    schoolId: child.school.id,
    grade: child.grade,
    pickupAddress: child.pickupAddress,
    pickupLatitude: latitude,
    pickupLongitude: longitude,
    emergencyContactName: child.emergencyContactName,
    emergencyContactPhone: child.emergencyContactPhone,
  });
}

// ---------------------------------------------------------------------------------------------
// What the driver's phone does during a trip
// ---------------------------------------------------------------------------------------------

/**
 * The trip session of a driver for today's morning or afternoon trip, as the driver app runs it.
 * Every request is sent with the driver's own token. Returns null when the server has no such
 * trip today (it plans trips on school days, for drivers who have students).
 *
 * The returned object: { id, status, detail(), start(), report(points), board(studentId),
 * dropOff(studentId), complete(), abandon() }.
 */
export async function driverTrip(driver, tripType) {
  // Asking for today's trips also makes the server create them.
  const trip = (await driver.get('/api/driver/trips/today')).find((candidate) => candidate.tripType === tripType);
  if (!trip) {
    return null;
  }
  const at = (rest = '') => `/api/driver/trips/${trip.id}${rest}`;
  return {
    id: trip.id,
    status: trip.status,
    detail: () => driver.get(at()),
    start: () => driver.post(at('/start')),
    /** Reports positions one after the other, as the phone does while driving. points: [[latitude, longitude], ...] */
    async report(points) {
      for (const [latitude, longitude] of points) {
        await driver.post(at('/location'), { latitude, longitude, speed: 7, accuracy: 5 });
      }
    },
    board: (studentId) => driver.post(at(`/students/${studentId}/board`)),
    dropOff: (studentId) => driver.post(at(`/students/${studentId}/drop-off`), {}),
    complete: () => driver.post(at('/complete')),
    /**
     * Ends the trip whatever state it is in, so that it does not stay on the road: a student
     * still waiting is marked as not present, a student on board as dropped off. Returns true
     * when the trip was running and is now ended.
     */
    async abandon() {
      const detail = await driver.get(at());
      if (detail.trip.status !== 'IN_PROGRESS') {
        return false;
      }
      for (const entry of detail.roster) {
        if (entry.status === 'EXPECTED') {
          await driver.post(at(`/students/${entry.studentId}/no-show`));
        } else if (entry.status === 'BOARDED') {
          await driver.post(at(`/students/${entry.studentId}/drop-off`), {});
        }
      }
      await driver.post(at('/complete'));
      return true;
    },
  };
}
