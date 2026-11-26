// NovaSys end-to-end API smoke test.
//
// Drives the running backend through the main parent, driver and admin flows, including the
// access-control rules and the WebSocket feed. Requires Node 22 or newer.
//
//   node scripts/smoke-test.mjs                 (backend on http://localhost:8085)
//   node scripts/smoke-test.mjs http://host:port
//
// It expects FRESH demo data and it changes that data (it pays invoices, runs today's trips and so
// on). Reset afterwards with scripts/reset-demo-data.ps1 and restart the backend.

const BASE = (process.argv[2] || process.env.NOVASYS_API || 'http://localhost:8085').replace(/\/$/, '');
const WS_URL = BASE.replace(/^http/, 'ws') + '/ws';

let passed = 0;
const failures = [];

function check(name, condition, detail = '') {
  if (condition) {
    passed++;
    console.log(`  ok   ${name}`);
  } else {
    failures.push(name);
    console.log(`  FAIL ${name} ${detail}`);
  }
}

async function api(method, path, { token, body, form } = {}) {
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  let payload;
  if (form) {
    payload = form;
  } else if (body !== undefined) {
    headers['Content-Type'] = 'application/json';
    payload = JSON.stringify(body);
  }
  const res = await fetch(BASE + path, { method, headers, body: payload });
  const text = await res.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = text;
  }
  return { status: res.status, data, headers: res.headers };
}

async function login(identifier, password) {
  const res = await api('POST', '/api/auth/login', { body: { identifier, password } });
  if (res.status !== 200) throw new Error(`Login failed for ${identifier}: ${res.status} ${JSON.stringify(res.data)}`);
  return res.data;
}

// ---- minimal STOMP-over-WebSocket client (enough for subscribe and receive)
function stompConnect(token) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(WS_URL, ['v12.stomp']);
    const messages = [];
    const errors = [];
    let connected = false;
    const timer = setTimeout(() => reject(new Error('STOMP connect timed out')), 8000);
    ws.onopen = () => ws.send(`CONNECT\naccept-version:1.2\nhost:novasys\nAuthorization:Bearer ${token}\n\n\0`);
    ws.onmessage = (event) => {
      for (const frame of String(event.data).split('\0')) {
        const trimmed = frame.replace(/^\n+/, '');
        if (!trimmed) continue;
        const command = trimmed.split('\n')[0];
        const bodyStart = trimmed.indexOf('\n\n');
        const body = bodyStart >= 0 ? trimmed.slice(bodyStart + 2) : '';
        if (command === 'CONNECTED') {
          connected = true;
          clearTimeout(timer);
          resolve(client);
        } else if (command === 'MESSAGE') {
          try {
            messages.push(JSON.parse(body));
          } catch {
            messages.push(body);
          }
        } else if (command === 'ERROR') {
          errors.push(trimmed);
          if (!connected) {
            clearTimeout(timer);
            reject(new Error('STOMP connection refused'));
          }
        }
      }
    };
    ws.onerror = () => {
      if (!connected) {
        clearTimeout(timer);
        reject(new Error('WebSocket error'));
      }
    };
    let nextId = 0;
    const client = {
      messages,
      errors,
      subscribe: (destination) => ws.send(`SUBSCRIBE\nid:sub-${nextId++}\ndestination:${destination}\n\n\0`),
      close: () => ws.close(),
    };
  });
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function tomorrowIso() {
  // The backend works in Asia/Colombo; build "tomorrow" in that zone.
  const now = new Date();
  const colombo = new Date(now.toLocaleString('en-US', { timeZone: 'Asia/Colombo' }));
  colombo.setDate(colombo.getDate() + 1);
  const pad = (n) => String(n).padStart(2, '0');
  return `${colombo.getFullYear()}-${pad(colombo.getMonth() + 1)}-${pad(colombo.getDate())}`;
}

async function main() {
  console.log(`NovaSys smoke test against ${BASE}\n`);

  console.log('Health and sign-in');
  const health = await api('GET', '/api/health');
  check('health endpoint is up', health.status === 200 && health.data.status === 'UP');
  const admin = await login('admin@novasys.lk', 'Admin@123');
  const parent = await login('+94771234567', 'Parent@123');
  const parentLocal = await login('0771234567', 'Parent@123');
  const otherParent = await login('+94771234568', 'Parent@123');
  const newParent = await login('+94771234570', 'Parent@123');
  const driver = await login('+94712345001', 'Driver@123');
  check('admin, parent and driver can sign in', admin.user.role === 'ADMIN' && parent.user.role === 'PARENT' && driver.user.role === 'DRIVER');
  check('local phone format 077... signs in the same account', parentLocal.user.id === parent.user.id);
  const badLogin = await api('POST', '/api/auth/login', { body: { identifier: '+94771234567', password: 'wrong-password' } });
  check('wrong password is rejected with 401', badLogin.status === 401);
  const weak = await api('POST', '/api/auth/register', { body: { role: 'PARENT', fullName: 'Weak Pass', phone: '+94770000001', password: 'short' } });
  check('weak password is rejected with field errors', weak.status === 400 && weak.data.fieldErrors && weak.data.fieldErrors.password);
  const adminSignup = await api('POST', '/api/auth/register', { body: { role: 'ADMIN', fullName: 'Sneaky Admin', phone: '+94770000002', password: 'Password1' } });
  check('nobody can self-register as ADMIN', adminSignup.status === 400);

  console.log('\nAccess control');
  check('no token -> 401', (await api('GET', '/api/parent/students')).status === 401);
  check('forged token -> 401', (await api('GET', '/api/parent/students', { token: 'abc.def.ghi' })).status === 401);
  check('parent cannot open admin API -> 403', (await api('GET', '/api/admin/dashboard', { token: parent.token })).status === 403);
  check('driver cannot open parent API -> 403', (await api('GET', '/api/parent/students', { token: driver.token })).status === 403);
  check('parent cannot open driver API -> 403', (await api('GET', '/api/driver/trips/today', { token: parent.token })).status === 403);

  console.log('\nParent: children, driver search, absences');
  const students = (await api('GET', '/api/parent/students', { token: parent.token })).data;
  const sanuli = students.find((s) => s.fullName.startsWith('Sanuli'));
  const kavin = students.find((s) => s.fullName.startsWith('Kavin'));
  check('parent sees her two children with their assignment', students.length === 2 && sanuli.assignment && sanuli.assignment.driverName === 'Ruwan Jayasinghe');
  check('student records carry no PIN and profiles no language', !/pin"/i.test(JSON.stringify(students)) && !('language' in parent.user));
  check("another parent cannot read this child (404)", (await api('GET', `/api/parent/students/${sanuli.id}`, { token: otherParent.token })).status === 404);
  check("another parent cannot track this child (404)", (await api('GET', `/api/parent/students/${sanuli.id}/tracking`, { token: otherParent.token })).status === 404);

  const amaya = (await api('GET', '/api/parent/students', { token: newParent.token })).data[0];
  const search = await api('GET', `/api/parent/drivers?studentId=${amaya.id}&sort=NEAREST`, { token: newParent.token });
  const names = search.data.map((d) => d.fullName);
  check('search lists verified drivers that serve the school', search.status === 200 && names.includes('Ruwan Jayasinghe'));
  check('search hides suspended, unverified and standby drivers', !names.includes('Saman Kumara') && !names.includes('Kumari Wickramasinghe') && !names.includes('Nimal Silva'));
  check('search shows seats left and an estimated monthly fee', search.data[0].seatsLeft > 0 && Number(search.data[0].estimatedMonthlyFee) > 0);
  const duplicateRequest = await api('POST', '/api/parent/requests', { token: newParent.token, body: { studentId: amaya.id, driverId: search.data.find((d) => d.fullName === 'Ruwan Jayasinghe').id, plan: 'BOTH' } });
  check('duplicate seat request is refused (409)', duplicateRequest.status === 409);

  const tomorrow = tomorrowIso();
  const absence = await api('POST', '/api/parent/absences', { token: parent.token, body: { studentId: kavin.id, date: tomorrow, scope: 'MORNING', reason: 'Medical appointment' } });
  check('absence can be reported for tomorrow morning', absence.status === 201 && absence.data.canCancel === true, JSON.stringify(absence.data));
  const absenceAgain = await api('POST', '/api/parent/absences', { token: parent.token, body: { studentId: kavin.id, date: tomorrow, scope: 'BOTH' } });
  check('overlapping absence is refused (409)', absenceAgain.status === 409);
  const pastAbsence = await api('POST', '/api/parent/absences', { token: parent.token, body: { studentId: kavin.id, date: '2020-01-01', scope: 'BOTH' } });
  check('absence for a past date is refused (400)', pastAbsence.status === 400);
  const foreignAbsence = await api('POST', '/api/parent/absences', { token: otherParent.token, body: { studentId: kavin.id, date: tomorrow, scope: 'AFTERNOON' } });
  check("a parent cannot report another family's child absent (404)", foreignAbsence.status === 404);
  if (absence.status === 201) {
    const cancelled = await api('DELETE', `/api/parent/absences/${absence.data.id}`, { token: parent.token });
    check('absence can be withdrawn before the cutoff', cancelled.status === 200 && cancelled.data.status === 'CANCELLED');
  }

  console.log('\nDriver: seat request and permanent assignment');
  const requests = (await api('GET', '/api/driver/requests', { token: driver.token })).data;
  const pending = requests.requests.find((r) => r.status === 'PENDING');
  check('driver sees the pending request and seat usage', !!pending && requests.seats.capacity === 14);
  const approved = await api('POST', `/api/driver/requests/${pending.id}/approve`, { token: driver.token, body: {} });
  check('driver approves the request', approved.status === 200 && approved.data.status === 'APPROVED', JSON.stringify(approved.data));
  check('approving twice is refused (409)', (await api('POST', `/api/driver/requests/${pending.id}/approve`, { token: driver.token, body: {} })).status === 409);
  const amayaAfter = (await api('GET', `/api/parent/students/${amaya.id}`, { token: newParent.token })).data;
  check('the child now holds a permanent seat', amayaAfter.assignment && amayaAfter.assignment.driverName === 'Ruwan Jayasinghe');
  const newInvoices = (await api('GET', '/api/parent/invoices', { token: newParent.token })).data;
  check('an invoice was created for the new seat', newInvoices.length === 1 && Number(newInvoices[0].amount) > 0);

  console.log('\nPayments (simulated)');
  const invoices = (await api('GET', '/api/parent/invoices', { token: parent.token })).data;
  const unpaid = invoices.find((i) => i.status === 'UNPAID');
  check('parent has an unpaid invoice with one line per child', !!unpaid && unpaid.lines.length === 2);
  check("another parent cannot pay this invoice (404)", (await api('POST', `/api/parent/invoices/${unpaid.id}/pay`, { token: otherParent.token, body: { method: 'CARD', cardLast4: '4242' } })).status === 404);
  const pay = (body, token = parent.token) => api('POST', `/api/parent/invoices/${unpaid.id}/pay`, { token, body });
  const options = (await api('GET', '/api/parent/payment-options', { token: parent.token })).data;
  check('checkout offers card, online banking and mobile wallet with banks, wallets and test cards',
    options.demo === true && options.methods.map((m) => m.method).join() === 'CARD,ONLINE_BANKING,MOBILE_WALLET'
    && options.methods[1].providers.length >= 4 && options.methods[2].providers.length >= 2 && options.testCards.length === 2);
  check('a card payment without a card number is refused (400)', (await pay({ method: 'CARD' })).status === 400);
  check('an unknown bank is refused (400)', (await pay({ method: 'ONLINE_BANKING', provider: 'Bank of Nowhere' })).status === 400);
  check('a wallet payment without a wallet is refused (400)', (await pay({ method: 'MOBILE_WALLET' })).status === 400);
  const testDecline = await pay({ method: 'CARD', cardLast4: options.testCards.find((c) => c.outcome === 'FAILED').number.slice(-4) });
  check('the declined test card returns FAILED', testDecline.status === 200 && testDecline.data.status === 'FAILED' && testDecline.data.methodDetail === 'Card ending 0002');
  const declined = await pay({ method: 'ONLINE_BANKING', provider: options.methods[1].providers[0], simulateFailure: true });
  check('a simulated failure returns FAILED and leaves the invoice unpaid', declined.status === 200 && declined.data.status === 'FAILED');
  const paid = await pay({ method: 'CARD', cardLast4: '4242' });
  check('the receipt line says which card was used', paid.data.methodDetail === 'Card ending 4242');
  check('payment succeeds with a receipt number', paid.status === 200 && paid.data.status === 'SUCCESS' && /^RCP-\d+$/.test(paid.data.receiptNo));
  check('paying twice is refused (409)', (await pay({ method: 'MOBILE_WALLET', provider: options.methods[2].providers[0] })).status === 409);
  const receipt = await api('GET', `/api/parent/payments/${paid.data.id}/receipt`, { token: parent.token });
  check('receipt is available to the payer', receipt.status === 200 && receipt.data.receiptNo === paid.data.receiptNo);
  check("receipt is hidden from other parents (404)", (await api('GET', `/api/parent/payments/${paid.data.id}/receipt`, { token: otherParent.token })).status === 404);

  console.log('\nDriver: morning trip with live tracking');
  const today = (await api('GET', '/api/driver/trips/today', { token: driver.token })).data;
  const morning = today.find((t) => t.tripType === 'MORNING');
  const afternoon = today.find((t) => t.tripType === 'AFTERNOON');
  check("today's morning and afternoon trips exist", !!morning && !!afternoon, JSON.stringify(today));
  check('attendance is refused before the trip starts (409)', (await api('POST', `/api/driver/trips/${morning.id}/students/${sanuli.id}/board`, { token: driver.token })).status === 409);
  const otherDriver = await login('+94712345002', 'Driver@123');
  check("another driver cannot open this trip (404)", (await api('GET', `/api/driver/trips/${morning.id}`, { token: otherDriver.token })).status === 404);

  const started = await api('POST', `/api/driver/trips/${morning.id}/start`, { token: driver.token });
  check('driver starts the morning trip', started.status === 200 && started.data.trip.status === 'IN_PROGRESS', JSON.stringify(started.data));
  check('a second trip cannot start while one is running (409)', (await api('POST', `/api/driver/trips/${afternoon.id}/start`, { token: driver.token })).status === 409);
  const stops = started.data.stops;
  const kinds = stops.map((s) => s.stopType);
  check('morning route: every home pickup first, then the schools', stops.length >= 4 && kinds.lastIndexOf('PICKUP') < kinds.indexOf('SCHOOL') && kinds.every((k) => k === 'PICKUP' || k === 'SCHOOL'));
  check('every leg of the route has a path, a distance and a driving time', stops.every((s) => typeof s.path === 'string' && s.path.length > 3 && s.distanceFromPreviousKm > 0 && s.minutesFromPrevious >= 1));
  if (started.data.roadBased) {
    check('legs follow the roads (many points per leg)', stops.every((s) => s.path.length > 40));
  } else {
    console.log('  note Road routing was not reachable: the route is a straight-line estimate, so road checks are skipped.');
  }
  const directions = await api('GET', `/api/driver/trips/${morning.id}/directions?lat=${started.data.startLatitude}&lng=${started.data.startLongitude}`, { token: driver.token });
  check('driver gets directions to the first stop', directions.status === 200 && directions.data.target.key === stops[0].key && directions.data.steps.length >= 2 && directions.data.distanceMeters > 0 && /^Pick up at /.test(directions.data.summary));
  check('directions use roads exactly when the trip plan does', directions.data.roadBased === started.data.roadBased);
  check("a parent cannot ask for the driver's directions (403)", (await api('GET', `/api/driver/trips/${morning.id}/directions`, { token: parent.token })).status === 403);
  check("another driver cannot ask for this trip's directions (404)", (await api('GET', `/api/driver/trips/${morning.id}/directions`, { token: otherDriver.token })).status === 404);

  // WebSocket: the parent listens to the trip, an unrelated parent must be refused.
  const parentSocket = await stompConnect(parent.token);
  parentSocket.subscribe(`/topic/trips/${morning.id}`);
  parentSocket.subscribe('/user/queue/notifications');
  const strangerParent = await login('+94771234571', 'Parent@123');
  const strangerSocket = await stompConnect(strangerParent.token);
  strangerSocket.subscribe(`/topic/trips/${morning.id}`);
  const adminFeedAsParent = await stompConnect(parent.token);
  adminFeedAsParent.subscribe('/topic/admin/live');
  let refusedAnonymous = false;
  try {
    await stompConnect('not-a-token');
  } catch {
    refusedAnonymous = true;
  }
  check('WebSocket refuses a connection without a valid token', refusedAnonymous);
  await sleep(700);

  const sanuliStop = stops.find((s) => s.studentIds.includes(sanuli.id) && s.stopType === 'PICKUP');
  const far = await api('POST', `/api/driver/trips/${morning.id}/location`, { token: driver.token, body: { latitude: sanuliStop.latitude + 0.004, longitude: sanuliStop.longitude, speed: 28, heading: 180 } });
  check('location fix is accepted (approach zone)', far.status === 200 && far.data.prompts.length === 0);
  const near = await api('POST', `/api/driver/trips/${morning.id}/location`, { token: driver.token, body: { latitude: sanuliStop.latitude + 0.0002, longitude: sanuliStop.longitude, speed: 8, heading: 180 } });
  check('entering the pickup geofence prompts the driver', near.status === 200 && near.data.prompts.length >= 1, JSON.stringify(near.data));
  check('invalid coordinates are refused (400)', (await api('POST', `/api/driver/trips/${morning.id}/location`, { token: driver.token, body: { latitude: 123, longitude: 500 } })).status === 400);
  await sleep(900);
  check('parent receives live LOCATION events over WebSocket', parentSocket.messages.some((m) => m.type === 'LOCATION'));
  check('parent receives personal notifications over WebSocket', parentSocket.messages.some((m) => m.title && /minute|arrived/i.test(m.title)));
  check('an unrelated parent receives nothing from this trip', strangerSocket.messages.length === 0);
  check('a parent receives nothing from the admin feed', adminFeedAsParent.messages.length === 0);
  parentSocket.close();
  strangerSocket.close();
  adminFeedAsParent.close();

  const tracking = (await api('GET', `/api/parent/students/${sanuli.id}/tracking`, { token: parent.token })).data;
  check('parent tracking shows a live position and ETA', tracking.live === true && tracking.lastLocation && tracking.etaMinutes >= 1);
  check("tracking only exposes the parent's own stops", tracking.stops.every((s) => s.studentIds.length === 1 && s.studentIds[0] === sanuli.id));

  const roster = started.data.roster;
  const boarded = await api('POST', `/api/driver/trips/${morning.id}/students/${sanuli.id}/board`, { token: driver.token });
  check('driver marks a student boarded', boarded.status === 200 && boarded.data.roster.find((r) => r.studentId === sanuli.id).status === 'BOARDED');
  check('boarding twice is refused (409)', (await api('POST', `/api/driver/trips/${morning.id}/students/${sanuli.id}/board`, { token: driver.token })).status === 409);
  check('the stop order stays as it was when the trip started', boarded.data.stops.map((s) => s.key).join() === stops.map((s) => s.key).join());
  check('trip cannot end while students are waiting or on board (409)', (await api('POST', `/api/driver/trips/${morning.id}/complete`, { token: driver.token })).status === 409);

  const noShowStudent = roster.find((r) => r.studentId !== sanuli.id && r.status === 'EXPECTED');
  const noShow = await api('POST', `/api/driver/trips/${morning.id}/students/${noShowStudent.studentId}/no-show`, { token: driver.token });
  check('driver marks a student as not present', noShow.status === 200);
  const undone = await api('POST', `/api/driver/trips/${morning.id}/students/${noShowStudent.studentId}/undo`, { token: driver.token });
  check('driver can undo a wrong tap', undone.status === 200 && undone.data.roster.find((r) => r.studentId === noShowStudent.studentId).status === 'EXPECTED');

  console.log('\nEmergency SOS');
  const sos = await api('POST', `/api/driver/trips/${morning.id}/sos`, { token: driver.token, body: { sosType: 'BREAKDOWN', message: 'Flat tyre near Nawala junction' } });
  check('driver raises an SOS during the trip', sos.status === 200 && sos.data.status === 'ACTIVE' && sos.data.studentsOnBoard === 1, JSON.stringify(sos.data));
  const sosAgain = await api('POST', `/api/driver/trips/${morning.id}/sos`, { token: driver.token, body: { sosType: 'BREAKDOWN' } });
  check('pressing SOS twice returns the same incident', sosAgain.data.id === sos.data.id);
  check('parent cannot acknowledge an SOS (403)', (await api('POST', `/api/admin/sos/${sos.data.id}/acknowledge`, { token: parent.token })).status === 403);
  const ack = await api('POST', `/api/admin/sos/${sos.data.id}/acknowledge`, { token: admin.token });
  check('admin acknowledges the SOS', ack.status === 200 && ack.data.status === 'ACKNOWLEDGED' && ack.data.parentsNotified === true);
  const resolved = await api('POST', `/api/admin/sos/${sos.data.id}/resolve`, { token: admin.token, body: { resolution: 'Standby van sent. All students safe.' } });
  check('admin resolves the SOS with a note', resolved.status === 200 && resolved.data.status === 'RESOLVED');

  console.log('\nDriver: finishing the morning trip');
  let detail = (await api('GET', `/api/driver/trips/${morning.id}`, { token: driver.token })).data;
  for (const entry of detail.roster.filter((r) => r.status === 'EXPECTED')) {
    await api('POST', `/api/driver/trips/${morning.id}/students/${entry.studentId}/board`, { token: driver.token });
  }
  detail = (await api('GET', `/api/driver/trips/${morning.id}`, { token: driver.token })).data;
  for (const entry of detail.roster.filter((r) => r.status === 'BOARDED')) {
    await api('POST', `/api/driver/trips/${morning.id}/students/${entry.studentId}/drop-off`, { token: driver.token, body: {} });
  }
  const completed = await api('POST', `/api/driver/trips/${morning.id}/complete`, { token: driver.token });
  check('trip completes once every student is dropped off', completed.status === 200 && completed.data.trip.status === 'COMPLETED', JSON.stringify(completed.data));
  check('location is refused after the trip ended (409)', (await api('POST', `/api/driver/trips/${morning.id}/location`, { token: driver.token, body: { latitude: 6.9, longitude: 79.86 } })).status === 409);

  check('directions are refused after the trip ended (409)', (await api('GET', `/api/driver/trips/${morning.id}/directions`, { token: driver.token })).status === 409);

  console.log('\nDriver: afternoon trip with handover at home');
  const startedPm = await api('POST', `/api/driver/trips/${afternoon.id}/start`, { token: driver.token });
  check('driver starts the afternoon trip', startedPm.status === 200 && startedPm.data.stops[0].stopType === 'SCHOOL');
  await api('POST', `/api/driver/trips/${afternoon.id}/students/${sanuli.id}/board`, { token: driver.token });
  const pmKinds = startedPm.data.stops.map((s) => s.stopType);
  check('afternoon route: every school first, then the home drop-offs', pmKinds.lastIndexOf('SCHOOL') < pmKinds.indexOf('DROPOFF') && pmKinds.every((k) => k === 'SCHOOL' || k === 'DROPOFF'));
  const toHome = await api('GET', `/api/driver/trips/${afternoon.id}/directions`, { token: driver.token });
  check('directions lead to the next stop that still has students', toHome.status === 200 && toHome.data.target && toHome.data.target.done === false);
  const issue = await api('POST', `/api/driver/trips/${afternoon.id}/students/${sanuli.id}/handover-issue`, { token: driver.token });
  check('driver can report that nobody was home', issue.status === 200 && issue.data.roster.find((r) => r.studentId === sanuli.id).handoverIssue === true);
  const handover = await api('POST', `/api/driver/trips/${afternoon.id}/students/${sanuli.id}/drop-off`, { token: driver.token, body: { receivedBy: 'Kamala Dissanayake' } });
  const handedOver = handover.status === 200 ? handover.data.roster.find((r) => r.studentId === sanuli.id) : {};
  check('home drop-off records who received the child, with no PIN', handedOver.status === 'DROPPED_OFF' && handedOver.receivedBy === 'Kamala Dissanayake' && handedOver.handoverIssue === false);
  const month = (await api('GET', `/api/parent/students/${sanuli.id}/attendance`, { token: parent.token })).data;
  check('attendance history shows today and past days', month.entries.length >= 2 && month.daysTravelled >= 1);

  console.log('\nRatings and support');
  const rated = await api('POST', '/api/parent/ratings', { token: parent.token, body: { driverId: sanuli.assignment.driverId, stars: 5, feedback: 'Great service this month.' } });
  check('parent rates her own driver', rated.status === 200 && rated.data.stars === 5);
  const otherDriverId = (await api('GET', '/api/driver/profile', { token: otherDriver.token })).data.id;
  check("parent cannot rate a driver who does not carry her child (403)", (await api('POST', '/api/parent/ratings', { token: parent.token, body: { driverId: otherDriverId, stars: 1 } })).status === 403);
  const ticket = await api('POST', '/api/support/tickets', { token: parent.token, body: { kind: 'COMPLAINT', category: 'Payment', subject: 'Charged twice?', message: 'I think I was charged twice for this month.' } });
  check('parent opens a complaint', ticket.status === 201 && ticket.data.ref.startsWith('C-'));
  const chat = await api('POST', '/api/support/chat', { token: parent.token, body: { message: 'How do I mark my child absent?' } });
  check('help chatbot answers', chat.status === 200 && /absent/i.test(chat.data.reply));
  const reply = await api('PUT', `/api/admin/tickets/COMPLAINT/${ticket.data.id}`, { token: admin.token, body: { status: 'RESOLVED', response: 'Only one payment was taken. Receipt attached in the app.' } });
  check('admin resolves the ticket with a response', reply.status === 200 && reply.data.status === 'RESOLVED');
  check('resolving without a response is refused (400)', (await api('PUT', `/api/admin/tickets/COMPLAINT/${ticket.data.id}`, { token: admin.token, body: { status: 'RESOLVED' } })).status === 400);
  const notifications = (await api('GET', '/api/notifications', { token: parent.token })).data;
  check('parent has notifications for boarding, payment and support', ['ATTENDANCE', 'PAYMENT', 'SUPPORT', 'EMERGENCY'].every((t) => notifications.some((n) => n.type === t)));

  console.log('\nAdmin: verification, suspension, reassignment');
  const dashboard = (await api('GET', '/api/admin/dashboard', { token: admin.token })).data;
  check('dashboard reports users, trips and money', dashboard.parents === 5 && dashboard.tripsInProgress === 1 && dashboard.tripsLast7Days.length === 7);
  const allDrivers = (await api('GET', '/api/admin/drivers', { token: admin.token })).data;
  const kumari = allDrivers.find((d) => d.fullName.startsWith('Kumari'));
  const tharindu = allDrivers.find((d) => d.fullName.startsWith('Tharindu'));
  const dilshan = allDrivers.find((d) => d.fullName.startsWith('Dilshan'));
  const kumariDetail = (await api('GET', `/api/admin/drivers/${kumari.id}`, { token: admin.token })).data;
  const firstDoc = kumariDetail.documents.find((d) => d.document);
  const file = await fetch(`${BASE}/api/admin/drivers/${kumari.id}/documents/${firstDoc.document.id}/file`, { headers: { Authorization: `Bearer ${admin.token}` } });
  check('admin can open a verification document', file.status === 200 && file.headers.get('content-type').includes('pdf'));
  const fileAsParent = await fetch(`${BASE}/api/admin/drivers/${kumari.id}/documents/${firstDoc.document.id}/file`, { headers: { Authorization: `Bearer ${parent.token}` } });
  check('documents are not readable by parents (403)', fileAsParent.status === 403);
  check('approval is refused while documents are missing (409)', (await api('POST', `/api/admin/drivers/${tharindu.id}/approve`, { token: admin.token })).status === 409);
  const approvedDriver = await api('POST', `/api/admin/drivers/${kumari.id}/approve`, { token: admin.token });
  check('admin approves a driver under review', approvedDriver.status === 200 && approvedDriver.data.verificationStatus === 'APPROVED');

  const suspended = await api('POST', `/api/admin/drivers/${dilshan.id}/suspend`, { token: admin.token, body: { reason: 'Insurance document expired.' } });
  check('admin suspends a driver', suspended.status === 200 && suspended.data.suspended === true);
  const dilshanTrips = (await api('GET', '/api/driver/trips/today', { token: otherDriver.token })).data;
  const blocked = await api('POST', `/api/driver/trips/${dilshanTrips[0].id}/start`, { token: otherDriver.token });
  check('a suspended driver cannot start a trip (403)', blocked.status === 403);
  const reinstated = await api('POST', `/api/admin/drivers/${dilshan.id}/reinstate`, { token: admin.token });
  check('admin reinstates the driver', reinstated.status === 200 && reinstated.data.suspended === false);

  const allStudents = (await api('GET', '/api/admin/students', { token: admin.token })).data;
  const nethmi = allStudents.find((s) => s.fullName.startsWith('Nethmi'));
  check('reassignment without a reason is refused (400)', (await api('POST', '/api/admin/assignments/reassign', { token: admin.token, body: { studentId: nethmi.id, newDriverId: sanuli.assignment.driverId, reason: '' } })).status === 400);
  const moved = await api('POST', '/api/admin/assignments/reassign', { token: admin.token, body: { studentId: nethmi.id, newDriverId: sanuli.assignment.driverId, reason: 'Parent moved house; closer to the Rajagiriya route.' } });
  check('admin reassigns a student to another driver', moved.status === 200 && moved.data.driverName === 'Ruwan Jayasinghe', JSON.stringify(moved.data));
  const audits = (await api('GET', '/api/admin/assignments/audits', { token: admin.token })).data;
  check('the reassignment is written to the audit trail', audits.length === 1 && audits[0].fromDriverName === 'Dilshan Fernando' && audits[0].toDriverName === 'Ruwan Jayasinghe');
  check('a driver cannot reassign students (403)', (await api('POST', '/api/admin/assignments/reassign', { token: driver.token, body: { studentId: nethmi.id, newDriverId: dilshan.id, reason: 'x' } })).status === 403);
  const active = (await api('GET', '/api/admin/assignments?status=ACTIVE', { token: admin.token })).data;
  check('each student holds exactly one active seat', new Set(active.map((a) => a.studentId)).size === active.length);

  console.log('\nAdmin: routes, payments, reports');
  const routes = (await api('GET', '/api/admin/routes', { token: admin.token })).data;
  const ruwanMorning = routes.find((r) => r.driverName === 'Ruwan Jayasinghe' && r.tripType === 'MORNING');
  check('stored route includes the newly assigned students', ruwanMorning.stops.filter((s) => s.stopType === 'PICKUP').length === 6, `pickups=${ruwanMorning.stops.filter((s) => s.stopType === 'PICKUP').length}`);
  const movable = ruwanMorning.stops.filter((s) => s.stopType !== 'START');
  const schoolFirst = [...movable].reverse().map((s) => s.id);
  check('a stop order that reaches school before pickup is refused (400)', (await api('PUT', `/api/admin/routes/${ruwanMorning.id}/order`, { token: admin.token, body: { stopIds: schoolFirst } })).status === 400);
  const pickups = movable.filter((s) => s.stopType === 'PICKUP').map((s) => s.id).reverse();
  const schools = movable.filter((s) => s.stopType === 'SCHOOL').map((s) => s.id);
  const reordered = await api('PUT', `/api/admin/routes/${ruwanMorning.id}/order`, { token: admin.token, body: { stopIds: [...pickups, ...schools] } });
  check('admin can set a manual stop order', reordered.status === 200 && reordered.data.manualOrder === true);
  const optimised = await api('POST', `/api/admin/routes/${ruwanMorning.id}/optimise`, { token: admin.token });
  check('admin can re-optimise the route', optimised.status === 200 && optimised.data.manualOrder === false);

  const summary = (await api('GET', '/api/admin/billing/summary', { token: admin.token })).data;
  check('billing summary shows collected and overdue amounts', Number(summary.collected) > 0 && summary.overdueCount === 1);
  check('admin sends overdue notices', (await api('POST', '/api/admin/invoices/remind-overdue', { token: admin.token })).data.count === 1);
  check('admin generates driver settlements', (await api('POST', '/api/admin/payouts/generate', { token: admin.token })).data.count >= 1);
  const earnings = (await api('GET', '/api/driver/earnings', { token: driver.token })).data;
  check('driver sees earnings with commission deducted', Number(earnings.collected) > 0 && Number(earnings.netPayout) < Number(earnings.collected));
  check('driver bank account is masked in payout history', earnings.payouts.every((p) => !p.bankAccountNo || p.bankAccountNo.startsWith('*')));

  const report = await api('GET', '/api/admin/reports/ATTENDANCE', { token: admin.token });
  check('attendance report has rows', report.status === 200 && report.data.rows.length > 10);
  const csv = await fetch(`${BASE}/api/admin/reports/TRIPS/export`, { headers: { Authorization: `Bearer ${admin.token}` } });
  const csvText = await csv.text();
  check('report exports as CSV', csv.status === 200 && csv.headers.get('content-type').includes('text/csv') && csvText.includes('"Date","Trip","Status"'));
  check('unknown report type is refused (400)', (await api('GET', '/api/admin/reports/NOPE', { token: admin.token })).status === 400);
  const broadcast = await api('POST', '/api/admin/notifications/broadcast', { token: admin.token, body: { audience: 'PARENTS', title: 'No transport on Poya day', message: 'There is no school transport this Thursday.' } });
  check('admin broadcasts a notification to all parents', broadcast.status === 200 && broadcast.data.count === 5);
  const log = (await api('GET', '/api/admin/activity', { token: admin.token })).data;
  check('activity log recorded the important actions', ['REASSIGN_STUDENT', 'SUSPEND_DRIVER', 'APPROVE_DRIVER', 'SOS_RESOLVED'].every((a) => log.some((l) => l.action === a)));

  console.log('\nPrivacy and sessions');
  check('the old handover PIN endpoint is gone (404)', (await api('POST', `/api/parent/students/${sanuli.id}/handover-pin`, { token: parent.token })).status === 404);
  check('a support alert points at its ticket', notifications.some((n) => n.type === 'SUPPORT' && n.refType === 'COMPLAINT' && n.refId === ticket.data.id));
  const pwPhone = `+9475${String(Date.now()).slice(-7)}`;
  const fresh = await api('POST', '/api/auth/register', { body: { role: 'PARENT', fullName: 'Password Tester', phone: pwPhone, email: `pw.${Date.now()}@example.com`, password: 'FirstPass1' } });
  const keptEmail = await api('PUT', '/api/auth/me', { token: fresh.data.token, body: { fullName: 'Password Tester' } });
  check('profile update without an email keeps the email', keptEmail.status === 200 && keptEmail.data.email === fresh.data.user.email);
  const changed = await api('PUT', '/api/auth/password', { token: fresh.data.token, body: { currentPassword: 'FirstPass1', newPassword: 'SecondPass2' } });
  check('password change returns a fresh token', changed.status === 200 && typeof changed.data.token === 'string');
  check('the old token stops working after a password change (401)', (await api('GET', '/api/auth/me', { token: fresh.data.token })).status === 401);
  check('the new token works', (await api('GET', '/api/auth/me', { token: changed.data.token })).status === 200);

  console.log('\nAccount safety');
  const parents = (await api('GET', '/api/admin/parents', { token: admin.token })).data;
  const roshan = parents.find((p) => p.fullName.startsWith('Roshan'));
  await api('PUT', `/api/admin/parents/${roshan.id}/status`, { token: admin.token, body: { status: 'DISABLED' } });
  check('a disabled account loses access immediately (401)', (await api('GET', '/api/parent/students', { token: strangerParent.token })).status === 401);
  check('a disabled account cannot sign in (403)', (await api('POST', '/api/auth/login', { body: { identifier: '+94771234571', password: 'Parent@123' } })).status === 403);
  await api('PUT', `/api/admin/parents/${roshan.id}/status`, { token: admin.token, body: { status: 'ACTIVE' } });
  let locked = null;
  for (let i = 0; i < 6; i++) {
    locked = await api('POST', '/api/auth/login', { body: { identifier: 'lockout-test@example.com', password: 'wrong' } });
  }
  check('repeated failed sign-ins are locked out (429)', locked.status === 429);

  console.log(`\n${passed} passed, ${failures.length} failed`);
  if (failures.length) {
    console.log('Failed checks:\n  - ' + failures.join('\n  - '));
    process.exit(1);
  }
}

main().catch((error) => {
  console.error('\nSmoke test aborted:', error.message);
  process.exit(2);
});
