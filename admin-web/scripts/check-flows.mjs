// The flows of `npm run check:browser`: what an administrator does in the console, step by step,
// and what must be true afterwards on screen and on the server.
//
// Every flow is a function of `t` (see createTools in check-browser.mjs):
//   t.user      clicks, types and reads the page like a person (browser.mjs)
//   t.browser   the browser itself: keys, window size, the requests the page sent, downloads
//   t.admin     the administrator's reader of the API: get(path, query) and nothing else
//   t.records   the driver, parent, children and ticket of this run (created on first use)
//   t.note()    one line for the report;  t.check()  stops the flow when something is not so
//   t.picture() saves what the window shows as a PNG in check-screenshots/
//
// Administrator actions are only ever done in the page. The API is asked afterwards (GET) to
// confirm them. Requests by the run's own parent and drivers set the stage, as the mobile app would.

import { decodePolyline } from '../src/models/roadPath.js';
import { canSignIn, driverTrip, movePickupPoint, seatChild } from './check-backend.mjs';
import { apart, pictureWithMap, plannedLines, readMap, withoutRoadDirections } from './check-map.mjs';

const ADMIN_ONLY = 'This console is for NovaSys administrators only';
const TEST_ACCOUNT_REASON = 'Automated console check finished. This is a test account.';

// The two window sizes of the brief: a laptop, and a tablet (where the sidebar is behind a button).
const DESKTOP = { width: 1280, height: 860 };
const TABLET = { width: 820, height: 900 };

const sameList = (a, b) => a.length === b.length && a.every((value, index) => value === b[index]);

// ---------------------------------------------------------------------------------------------
// Sign in
// ---------------------------------------------------------------------------------------------

async function signInFlow(t) {
  const { user, browser, admin, records } = t;
  const parent = await records.parent();
  await user.see('Sign in to the admin console');

  // A wrong password: the server's message appears and nothing is stored.
  const wrongPassword = `Wrong-${records.tag}-0`;
  t.check(wrongPassword !== admin.password, 'the wrong password of the check happens to be the real one');
  t.expectProblem(/status of 401.*\/api\/auth\/login/);
  await t.submitSignIn({ email: admin.email, password: wrongPassword });
  const refusal = await user.alert('Incorrect');
  t.check((await user.valueOf('Password')) === '', 'the password field should be emptied after a refused sign-in');
  let stored = await t.storedSession();
  t.check(!stored.tab && !stored.device, 'a refused sign-in stored a session');
  t.note(`wrong password: the form shows the server's message "${refusal}", empties the password field and stores nothing`);

  // A parent: the right password, but the console is for administrators.
  await t.submitSignIn({ email: parent.email, password: records.password });
  await user.alert(ADMIN_ONLY);
  stored = await t.storedSession();
  t.check(!stored.tab && !stored.device, 'the token of a parent account was stored');
  t.check(await browser.evaluate("Boolean(document.querySelector('.login')) && !document.querySelector('.shell')"), 'the console opened for a parent account');
  t.note(`parent account ${parent.email}: refused with "${ADMIN_ONLY}…", still on the sign-in page, nothing in sessionStorage or localStorage`);

  // "Keep me signed in": the session goes to localStorage, and Sign out removes it.
  await t.signIn({ remember: true });
  stored = await t.storedSession();
  t.check(stored.device && !stored.tab, `with "Keep me signed in" the session should be in localStorage only (found ${JSON.stringify(stored)})`);
  await t.signOut();
  await t.toast('You have signed out.');
  stored = await t.storedSession();
  t.check(!stored.tab && !stored.device, 'Sign out left a session in the storage');
  t.note('"Keep me signed in": session in localStorage only; Sign out (account menu) returns to sign-in and clears it');

  // The usual sign-in: sessionStorage, the Overview page, live updates connected.
  await t.signIn();
  stored = await t.storedSession();
  t.check(stored.tab && !stored.device, `the session should be in sessionStorage only (found ${JSON.stringify(stored)})`);
  const screen = await user.screen();
  t.check(screen.page === 'Overview' && screen.address === '#/overview', `after signing in the page is ${screen.page} at ${screen.address}`);
  await user.waitFor(async () => (await browser.evaluate("document.querySelector('.connection__text')?.textContent")) === 'Live', 'the live connection', 15_000);
  t.note('correct password: Overview opens, session in sessionStorage only, the top bar shows "Live" (WebSocket connected)');
}

// ---------------------------------------------------------------------------------------------
// Notification bell: each notification opens the page it is about
// ---------------------------------------------------------------------------------------------

async function bellFlow(t) {
  const { user, browser, admin, records } = t;
  const ticket = await records.ticket();
  const driver = await records.driver();

  const follow = async (address) => {
    await user.click({ css: 'button.bell' });
    await user.dialog('Notifications');
    const link = { css: `a.notification__open[href="${address}"]`, nth: 0 };
    await user.waitFor(() => user.has(link), `a notification that links to ${address}`);
    const label = await browser.evaluate(`document.querySelector('a.notification__open[href="${address}"]').textContent`);
    await user.click(link);
    await user.waitFor(async () => (await user.screen()).address === address, `the address ${address}`);
    return label;
  };

  // The parent's complaint: straight to that ticket on the Support desk.
  let label = await follow(`#/support/${ticket.ref}`);
  await user.dialog(`Ticket ${ticket.ref}`);
  await user.see(ticket.subject);
  t.note(`"New complaint ${ticket.ref}" has the link "${label}": the notifications drawer closes and the Support desk opens with that ticket's drawer`);
  await browser.press('Escape');
  await user.dialog(null);

  // The driver who submitted documents: straight to that driver on the Verification page.
  label = await follow(`#/verification/${driver.id}`);
  await user.see(driver.email, { within: '.split__detail' });
  t.check((await user.screen()).page === 'Verification', 'the driver notification should open the Verification page');
  t.note(`"Driver awaiting verification" has the link "${label}": Verification opens on ${driver.fullName}`);

  // Following a link also marks the notification as read.
  await t.eventually(async () => {
    const mine = (await admin.get('/api/notifications')).filter((item) => (item.refType === 'COMPLAINT' && item.refId === ticket.id) || (item.refType === 'Driver' && item.refId === driver.id && item.title === 'Driver awaiting verification'));
    return mine.length >= 2 && mine.every((item) => item.read);
  }, 'that both notifications are marked as read');
  t.note('API: both notifications carry refType/refId (COMPLAINT, Driver) and are now read');
}

// ---------------------------------------------------------------------------------------------
// Verification
// ---------------------------------------------------------------------------------------------

/**
 * Opens one document in the viewer and checks it is shown from a temporary address that is
 * released on close. `whileOpen` runs while the viewer is on screen.
 */
async function viewDocument(t, driver, file, whileOpen = null) {
  const { user, browser } = t;
  const downloads = browser.downloads.length;
  const canRead = (address) => browser.evaluate(`fetch(${JSON.stringify(address)}).then((answer) => answer.ok, () => false)`);

  await user.click(`View ${file.label}`);
  await user.dialog(`${file.label}: ${driver.fullName}`);
  const selector = file.kind === 'pdf' ? 'iframe.viewer__frame' : 'img.viewer__image';
  const shown = await user.waitFor(
    () =>
      browser.evaluate(`(() => {
        const element = document.querySelector('[role="dialog"] ${selector}');
        if (!element || (element.tagName === 'IMG' && !(element.complete && element.naturalWidth > 0))) {
          return null;
        }
        const box = element.getBoundingClientRect();
        return { address: element.src, width: Math.round(box.width), height: Math.round(box.height), pixels: element.naturalWidth ?? null };
      })()`),
    `the ${file.kind} of "${file.label}" in the viewer`,
  );
  t.check(shown.address.startsWith('blob:'), `the viewer shows ${shown.address.slice(0, 30)}… instead of a temporary blob: address`);
  t.check(shown.width > 200 && shown.height > 100, `the document is drawn ${shown.width} x ${shown.height} px`);
  t.check(await canRead(shown.address), 'the temporary address cannot be read while the viewer is open');
  await whileOpen?.();
  await user.click({ css: '.modal__footer button', name: 'Close' });
  await user.dialog(null);
  t.check(!(await canRead(shown.address)), 'the temporary address still works after the viewer closed');
  t.check(browser.downloads.length === downloads, 'opening the viewer started a download');
  return shown;
}

/** Approves or rejects one document through its dialog. A rejection is first tried without a note. */
async function reviewDocument(t, driver, file, decision, note = '') {
  const { user } = t;
  const rejecting = decision === 'REJECTED';
  const confirm = rejecting ? 'Reject document' : 'Approve document';
  await user.click(`${rejecting ? 'Reject' : 'Approve'} ${file.label}`);
  await user.dialog(`${rejecting ? 'Reject' : 'Approve'} the ${file.label.toLowerCase()}?`);
  if (rejecting) {
    const mark = t.mark();
    await user.click(confirm);
    await user.fieldError('Say why the document is rejected so the driver can fix it');
    t.check(t.sent(mark, 'PUT', '/documents/').length === 0, 'a rejection without a note was sent to the server');
    await user.fill('Why is it rejected?', note);
  }
  await user.click(confirm);
  await t.toast(`${file.label} ${rejecting ? 'rejected' : 'approved'}.`);
  await user.dialog(null);
  const slot = (await t.admin.get(`/api/admin/drivers/${driver.id}`)).documents.find((candidate) => candidate.docType === file.docType);
  t.check(slot.document.status === decision, `API: ${file.label} is ${slot.document.status}, expected ${decision}`);
  t.check((slot.document.reviewNote ?? '') === note, `API: the review note of ${file.label} is "${slot.document.reviewNote ?? ''}"`);
}

async function approveDriver(t, driver) {
  const { user } = t;
  await user.click('Approve driver');
  await user.dialog(`Approve ${driver.fullName}?`);
  await user.click('Approve driver');
  await t.toast(`${driver.fullName} is approved.`);
  await user.dialog(null);
  await user.see('Approved on', { within: '.split__detail' });
  const detail = await t.admin.get(`/api/admin/drivers/${driver.id}`);
  t.check(detail.driver.verificationStatus === 'APPROVED', `API: ${driver.fullName} is ${detail.driver.verificationStatus}`);
  return detail;
}

async function verificationFlow(t) {
  const { user, records } = t;
  const driver = await records.driver();
  let relief = null;
  const queueItem = (person) => ({ css: `a.queue__item[href="#/verification/${person.id}"]` });
  const pdf = driver.documents.find((file) => file.kind === 'pdf');
  const image = driver.documents.find((file) => file.kind === 'image');

  await t.page('verification');
  await user.click(queueItem(driver));
  await user.see(driver.email, { within: '.split__detail' });
  t.note(`${driver.fullName} (registered through the API, four documents uploaded and submitted) is in the "Under review" queue; opening it shows the documents`);

  // The in-page viewer, with a PDF and with a picture.
  t.expectProblem(/ERR_FILE_NOT_FOUND|blob:/); // reading a released address fails, which is the point
  let liveMessage = null;
  const pdfShown = await viewDocument(t, driver, pdf, async () => {
    // A second driver submits documents now: the administrator is told at once, in a message
    // that must not lie over the buttons of the viewer (t.toast checks that).
    relief = await records.relief();
    liveMessage = await t.toast(`${relief.fullName} submitted documents`);
  });
  const imageShown = await viewDocument(t, driver, image);
  t.note(`viewer: ${pdf.label} (PDF) shown in a frame of ${pdfShown.width} x ${pdfShown.height} px and ${image.label} (PNG, ${imageShown.pixels} px wide) as a picture, both from blob: addresses that stop working when the viewer closes; no download started`);
  t.note(`a live message arrives while the viewer is open ("${liveMessage}", pushed over the WebSocket when the second driver submitted documents): it lies over none of the viewer's buttons`);

  // Approve one document, reject another (a note is required), then approve it after all.
  await reviewDocument(t, driver, pdf, 'APPROVED');
  const note = 'The photo is blurred, <b>retake</b> it in daylight.';
  await reviewDocument(t, driver, image, 'REJECTED', note);
  await user.see(`Review note: ${note}`, { within: '.split__detail' });
  t.note(`${pdf.label} approved; rejecting ${image.label} without a note is blocked in the dialog ("Say why the document is rejected…", nothing sent), with a note it is rejected and the note is shown as text; API agrees`);

  // The server refuses to approve a driver with a rejected required document; its message is shown.
  t.expectProblem(/status of 409.*\/approve/);
  await user.click('Approve driver');
  await user.dialog(`Approve ${driver.fullName}?`);
  await user.click('Approve driver');
  const refusal = await user.alert('rejected');
  await user.click('Cancel');
  await user.dialog(null);
  t.note(`Approve driver with a rejected document: the dialog stays open with the server's message "${refusal}"`);

  await reviewDocument(t, driver, image, 'APPROVED');
  const detail = await approveDriver(t, driver);
  t.check(detail.documents.every((slot) => !slot.document || slot.document.status === 'APPROVED'), 'API: a document is still not approved after the driver was approved');
  await user.waitFor(async () => !(await user.has(queueItem(driver))), 'the driver to leave the "Under review" queue');
  t.check((await driver.get('/api/notifications')).some((item) => item.title === "You're approved"), 'the driver was not notified of the approval');
  t.note(`${image.label} approved again, then Approve driver: toast, "Approved on …", the driver leaves the queue; API: APPROVED, every document approved, the driver got "You're approved"`);

  // The second driver in one step: approving a driver approves the documents still waiting.
  await user.click(queueItem(relief));
  await user.see(relief.email, { within: '.split__detail' });
  const second = await approveDriver(t, relief);
  t.check(second.documents.filter((slot) => slot.document).every((slot) => slot.document.status === 'APPROVED'), 'API: the waiting documents of the second driver were not approved');
  t.note(`${relief.fullName} approved in one step; API: its four waiting documents became approved`);
}

// ---------------------------------------------------------------------------------------------
// Drivers
// ---------------------------------------------------------------------------------------------

/** Finds a person on a list page with the search box and opens their drawer. */
async function openFromList(t, page, searchLabel, name, drawerTitle) {
  const { user } = t;
  await t.page(page);
  await user.fill(searchLabel, name);
  await user.click(`Open ${name}`);
  await user.dialog(drawerTitle);
  await user.settled();
}

/** A dialog with a required reason: tries it empty first, then with the reason. */
async function confirmWithReason(t, { confirm, field, reason, requestPart }) {
  const { user } = t;
  const mark = t.mark();
  await user.click(confirm);
  await user.fieldError('Enter a reason');
  t.check(t.sent(mark, 'POST', requestPart).length === 0, `"${confirm}" without a reason was sent to the server`);
  await user.fill(field, reason);
  await user.click(confirm);
}

async function driversFlow(t) {
  const { user, browser, admin, records } = t;
  const driver = await records.driver();
  const name = driver.fullName;
  const fromApi = async () => (await admin.get(`/api/admin/drivers/${driver.id}`)).driver;

  await openFromList(t, 'drivers', 'Search drivers', name, 'Driver');
  t.check((await user.screen()).address === `#/drivers/${driver.id}`, 'opening a driver should change the address to that driver');

  // Suspend (a reason is required) and reinstate.
  const reason = 'Check: licence under review <i>today</i>';
  await user.click('Suspend driver');
  await user.dialog(`Suspend ${name}?`);
  await confirmWithReason(t, { confirm: 'Suspend driver', field: 'Reason for the suspension', reason, requestPart: '/suspend' });
  await t.toast(`${name} is suspended.`);
  await user.dialog('Driver');
  await user.see('Suspended since');
  await user.see(`Reason: ${reason}`);
  let state = await fromApi();
  t.check(state.suspended === true && state.suspensionReason === reason, `API: suspended=${state.suspended}, reason="${state.suspensionReason}"`);
  t.note('suspend: an empty reason is blocked ("Enter a reason", nothing sent); with a reason the drawer shows the red "Suspended since …" banner with the reason as text and offers Reinstate; API: suspended with that reason');

  await user.click('Reinstate driver');
  await user.dialog(`Reinstate ${name}?`);
  await user.click('Reinstate driver');
  await t.toast(`${name} is reinstated.`);
  await user.dialog('Driver');
  await user.gone('Suspended since');
  state = await fromApi();
  t.check(state.suspended === false && !state.suspensionReason, 'API: the driver is still suspended after Reinstate');
  t.note('reinstate: the banner goes and Suspend driver is offered again; API: not suspended');

  // Standby on and off.
  await user.click('Mark as standby driver');
  await t.toast(`${name} is now a standby driver.`);
  await user.waitFor(() => user.has('Remove from standby'), 'the "Remove from standby" button');
  t.check((await fromApi()).standby === true, 'API: standby is not set');
  await user.click('Remove from standby');
  await t.toast(`${name} is no longer a standby driver.`);
  await user.waitFor(() => user.has('Mark as standby driver'), 'the "Mark as standby driver" button');
  t.check((await fromApi()).standby === false, 'API: standby is still set');
  t.note('standby on, then off: the "Standby" chip and the button follow; API agrees both times');

  // The vehicle the driver created through the API is edited by the administrator.
  await user.click('Edit vehicle');
  await user.dialog(`Edit the vehicle of ${name}`);
  t.check((await user.valueOf('Number plate')) === driver.plate && (await user.valueOf('Student seats')) === '8', 'the vehicle form does not start with the saved number plate and seats');
  await user.fill('Student seats', '0');
  await user.click('Save vehicle');
  await user.fieldError('Must be at least 1');
  await user.fill('Model', 'Nissan Caravan');
  await user.fill('Student seats', '10');
  await user.click({ css: 'label', name: 'Female attendant on board' });
  await user.click('Save vehicle');
  await t.toast(`Vehicle ${driver.plate} saved.`);
  await user.dialog('Driver');
  await user.see('Nissan Caravan');
  const { vehicle } = await fromApi();
  t.check(vehicle.model === 'Nissan Caravan' && vehicle.capacity === 10 && vehicle.femaleAttendant === true && vehicle.airConditioned === true && vehicle.registrationNo === driver.plate, `API: the vehicle is ${JSON.stringify(vehicle)}`);
  t.note(`edit vehicle: the form opens with the values the driver saved (${driver.plate}, 8 seats); 0 seats is blocked; model, 10 seats and female attendant are saved and shown; API agrees`);

  await browser.press('Escape');
  await user.dialog(null);
  t.check((await user.screen()).address === '#/drivers', 'closing the drawer should return the address to #/drivers');
  await user.see('Nissan Caravan');
}

// ---------------------------------------------------------------------------------------------
// Students and assignments
// ---------------------------------------------------------------------------------------------

async function studentsFlow(t) {
  const { user, browser, admin, records } = t;
  const driver = await records.driver();
  const relief = await records.relief();
  const child = await records.child('a');
  const name = child.fullName;
  const fromApi = () => admin.get(`/api/admin/students/${child.id}`);
  const audits = async () => (await admin.get('/api/admin/assignments/audits')).filter((entry) => entry.studentId === child.id);

  await openFromList(t, 'students', 'Search students', name, 'Student');
  await user.see('Not assigned to a driver');

  // Assign: the dialog blocks an empty reason.
  const firstReason = `Check ${records.tag}: the parent asked by phone <u>today</u>`;
  await user.click('Assign a driver');
  await user.dialog(`Assign a driver to ${name}?`);
  await user.choose('New driver', driver.fullName, { contains: true });
  await confirmWithReason(t, { confirm: 'Assign driver', field: 'Reason', reason: firstReason, requestPart: '/reassign' });
  await t.toast(`${name} now rides with ${driver.fullName}. The change is in the audit trail.`);
  await user.dialog('Student');
  await user.waitFor(() => user.has('Reassign to another driver'), 'the assignment in the drawer');
  let student = await fromApi();
  t.check(student.assignment?.driverId === driver.id, `API: the student rides with driver ${student.assignment?.driverId}`);
  t.note(`assign ${name} to ${driver.fullName}: the dialog blocks an empty reason ("Enter a reason", nothing sent); with a reason the drawer shows the driver; API agrees`);

  // Reassign to the second driver.
  const secondReason = `Check ${records.tag}: the first van is in the garage`;
  await user.click('Reassign to another driver');
  await user.dialog(`Reassign ${name}?`);
  await user.choose('New driver', relief.fullName, { contains: true });
  await confirmWithReason(t, { confirm: 'Reassign student', field: 'Reason', reason: secondReason, requestPart: '/reassign' });
  await t.toast(`${name} now rides with ${relief.fullName}. The change is in the audit trail.`);
  await user.dialog('Student');
  await user.see(relief.plate);
  student = await fromApi();
  t.check(student.assignment?.driverId === relief.id, `API: after the reassignment the student rides with driver ${student.assignment?.driverId}`);
  const trail = await audits();
  t.check(trail.length === 2, `API: the audit trail has ${trail.length} entries for the student, expected 2`);
  const [moved, assigned] = [trail.find((entry) => entry.fromDriverName), trail.find((entry) => !entry.fromDriverName)];
  t.check(assigned?.toDriverName === driver.fullName && assigned.reason === firstReason && assigned.performedByName === admin.fullName, `API: the first audit entry is ${JSON.stringify(assigned)}`);
  t.check(moved?.fromDriverName === driver.fullName && moved.toDriverName === relief.fullName && moved.reason === secondReason, `API: the second audit entry is ${JSON.stringify(moved)}`);
  t.note(`reassign to ${relief.fullName}: same dialog and rule; API: the student rides with the new driver and the audit trail has both entries with the reasons and "${admin.fullName}"`);

  // The audit trail on the Assignments page.
  await browser.press('Escape');
  await user.dialog(null);
  await t.page('assignments');
  await user.click('Audit trail');
  await user.settled();
  await user.fill('Search the audit trail', name);
  const panel = '.tabs__panel:not([hidden])';
  for (const text of ['Unassigned', driver.fullName, relief.fullName, firstReason, secondReason, admin.fullName]) {
    await user.see(text, { within: panel });
  }
  // The count line reads "2 entries", or "Showing 2 of N entries" when the trail holds more.
  await user.waitFor(async () => /(^|\s)2 (of \d+ )?entries/.test(await user.text(panel)), 'the count of two audit entries');
  const rows = await browser.evaluate(`document.querySelectorAll('${panel} tbody tr').length`);
  t.check(rows === 2, `the audit trail lists ${rows} rows for the student, expected 2`);
  t.note('Assignments > Audit trail: searching the student shows two entries, "Unassigned" to the first driver and the first to the second, each with its reason (markup shown as text) and the administrator');

  // The active assignment leads back to the student, where the assignment is ended.
  await user.click('Active assignments');
  await user.fill('Search assignments', name);
  await user.see(relief.fullName, { within: panel });
  await user.click(`Open ${name}`);
  await user.dialog('Student');
  t.check((await user.screen()).address === `#/students/${child.id}`, 'a row of Active assignments should open that student');
  await user.settled();
  const endReason = `Check ${records.tag}: the family moved`;
  await user.click('End assignment');
  await user.dialog(`End ${name}'s assignment?`);
  await confirmWithReason(t, { confirm: 'End assignment', field: 'Reason', reason: endReason, requestPart: '/end' });
  await t.toast(`${name}'s assignment has ended.`);
  await user.dialog('Student');
  await user.see('Not assigned to a driver');
  student = await fromApi();
  t.check(!student.assignment, 'API: the student still has an assignment');
  const ended = (await admin.get('/api/admin/assignments', { status: 'ENDED' })).filter((assignment) => assignment.studentId === child.id);
  t.check(ended.length === 2 && ended.every((assignment) => assignment.endDate === t.today), `API: expected two assignments ended today, found ${JSON.stringify(ended.map((assignment) => assignment.endDate))}`);
  t.note('end assignment (opened from Assignments > Active assignments): empty reason blocked; afterwards the drawer says "Not assigned to a driver"; API: no assignment, both earlier ones ended today');
  await browser.press('Escape');
  await user.dialog(null);
}

// ---------------------------------------------------------------------------------------------
// Schools
// ---------------------------------------------------------------------------------------------

async function schoolsFlow(t) {
  const { user, admin, records } = t;
  const name = `Check School ${records.tag}`;
  const map = { css: '.map--picker .map__canvas' };
  const position = async () => ({ latitude: Number(await user.valueOf('Latitude')), longitude: Number(await user.valueOf('Longitude')) });
  const schools = () => admin.get('/api/schools');
  const hours = (time) => String(time).slice(0, 5);
  // The API cannot delete a school. So that the check does not add one on every run, the school
  // an earlier run left is used again: the Add form is filled in but not saved, and that school is edited.
  const earlier = (await schools()).find((school) => school.name.startsWith('Check School '));

  await t.page('routes');
  await user.click('Schools');
  await user.settled();
  await user.click('Add school');
  await user.dialog('Add a school');

  // Nothing filled in: the name and the location are asked for.
  const mark = t.mark();
  await user.click('Add school');
  await user.fieldError('Enter the school name');
  await user.fieldError('Click the map to choose the location');
  t.check(t.sent(mark, 'POST', '/api/admin/schools').length === 0, 'an empty school form was sent to the server');

  // A click on the map sets the position.
  await user.click({ ...map, dx: 70, dy: -40 });
  await user.waitFor(async () => (await user.valueOf('Latitude')) !== '', 'the map click to fill in the latitude');
  const clicked = await position();
  t.check(clicked.latitude > 5 && clicked.latitude < 10 && clicked.longitude > 79 && clicked.longitude < 82, `the map click gave ${JSON.stringify(clicked)}, which is not in Sri Lanka`);
  t.check(await t.browser.evaluate("Boolean(document.querySelector('[role=\"dialog\"] .leaflet-marker-pane *'))"), 'no pin was placed on the map');
  await user.fill('School name', name);
  await user.fill('Address', '1 Check Avenue, Colombo 07');
  await user.setValue('Morning bell', '07:30');
  await user.setValue('Afternoon close', '13:30');
  const filledIn = `the empty form asks for the name and "Click the map to choose the location"; a click on the map fills latitude ${clicked.latitude} and longitude ${clicked.longitude} and places a pin`;

  let school;
  if (earlier) {
    await user.click('Cancel');
    await user.dialog(null);
    t.check(t.sent(mark, 'POST', '/api/admin/schools').length === 0, 'the cancelled school form was sent to the server');
    school = earlier;
    records.left.push(`School id ${school.id}, added by an earlier run of this check, is now called "${name}"; the API has no way to delete a school`);
    t.note(`add a school: ${filledIn}; not saved this time, because "${earlier.name}" from an earlier run is still on the server and cannot be deleted: Cancel sends nothing`);
  } else {
    await user.click('Add school');
    await t.toast(`${name} added.`);
    await user.dialog(null);
    school = (await schools()).find((candidate) => candidate.name === name);
    t.check(Boolean(school), 'API: the new school is not in the list of schools');
    records.left.push(`School "${name}" (school id ${school.id}); the API has no way to delete a school`);
    t.check(school.latitude === clicked.latitude && school.longitude === clicked.longitude, `API: the school is at ${school.latitude}, ${school.longitude}, the form said ${clicked.latitude}, ${clicked.longitude}`);
    t.check(hours(school.morningBell) === '07:30' && hours(school.afternoonClose) === '13:30', `API: the bell times are ${school.morningBell} and ${school.afternoonClose}`);
    t.note(`add a school: ${filledIn}; after saving the school is in the table; API has the same position and bell times`);
  }

  // Edit it: the name of this run, another address, another closing time, the pin moved by a click.
  const address = `Edited by check ${records.tag}, Check Avenue, Colombo 07`;
  const closing = hours(school.afternoonClose) === '14:00' ? '14:30' : '14:00';
  await t.pageTo(`Edit ${school.name}`);
  await user.click(`Edit ${school.name}`);
  await user.dialog(`Edit ${school.name}`);
  t.check((await user.valueOf('School name')) === school.name && (await user.valueOf('Morning bell')) === hours(school.morningBell), 'the edit form does not start with the saved values');
  const start = await position();
  t.check(start.latitude === school.latitude && start.longitude === school.longitude, `the edit form starts at ${JSON.stringify(start)}, the school is at ${school.latitude}, ${school.longitude}`);
  await user.click({ ...map, dx: -90, dy: 60 });
  await user.waitFor(async () => (await position()).latitude !== start.latitude, 'the map click to move the position');
  const moved = await position();
  await user.fill('School name', name);
  await user.fill('Address', address);
  await user.setValue('Afternoon close', closing);
  await user.click('Save school');
  await t.toast(`${name} saved.`);
  await user.dialog(null);
  const saved = (await schools()).find((candidate) => candidate.id === school.id);
  t.check(
    saved.name === name && saved.address === address && hours(saved.afternoonClose) === closing && saved.latitude === moved.latitude && saved.longitude === moved.longitude,
    `API: after the edit the school is ${JSON.stringify(saved)}`,
  );
  await t.pageTo(`Edit ${name}`);
  await user.see(address);
  t.note(`edit ${earlier ? 'that earlier school' : 'that school'}: the form opens with the saved values and position; a map click moves the pin; name, address and closing time (${closing}) change in the table; API agrees`);
}

// ---------------------------------------------------------------------------------------------
// Reading a route from the page (what the map has drawn is read by check-map.mjs)
// ---------------------------------------------------------------------------------------------

/** How the console writes the drive to a stop: "450 m · 2 min" below a kilometre, "3.4 km · 8 min" from there on. */
function driveText(km, minutes) {
  const metres = Math.round(km * 100) * 10;
  return `${metres < 1000 ? `${metres} m` : `${km.toFixed(1)} km`} · ${minutes} min`;
}

/** The label and value pairs on screen inside `within` ("Route length": "5.4 km by road"). */
const factsIn = (t, within) =>
  t.browser.evaluate(`Object.fromEntries(Array.from(document.querySelectorAll(${JSON.stringify(`${within} .details__item`)}), (item) => [item.querySelector('dt').textContent.trim(), item.querySelector('dd').textContent.trim()]))`);

/** The stops listed inside `within`, top to bottom: { number, name, meta, progress }. */
const stopsIn = (t, within) =>
  t.browser.evaluate(`Array.from(document.querySelectorAll(${JSON.stringify(`${within} .stops__item`)}), (item) => ({
    number: item.querySelector('.stops__order').textContent.trim(),
    name: item.querySelector('.stops__name').textContent,
    meta: item.querySelector('.stops__meta').textContent,
    progress: item.querySelector('.chip')?.textContent.trim() ?? '',
  }))`);

/** The headings of the phases listed inside `within` ("Phase 1: pick up at homes"). */
const phasesIn = (t, within) => t.browser.evaluate(`Array.from(document.querySelectorAll(${JSON.stringify(`${within} .phases__title`)}), (title) => title.firstChild.textContent.trim())`);

// ---------------------------------------------------------------------------------------------
// Routes
// ---------------------------------------------------------------------------------------------

async function routesFlow(t) {
  const { user, browser, admin, records } = t;
  const driver = await records.driver();
  const parent = await records.parent();
  const MAP = '.map--route';
  const LIST = '.split__list';
  const routeOf = async (tripType) => (await admin.get('/api/admin/routes')).find((route) => route.driverId === driver.id && route.tripType === tripType);
  const inOrder = (route) => [...route.stops].sort((a, b) => a.stopOrder - b.stopOrder);
  const stopNames = (route) => inOrder(route).map((stop) => stop.name);
  // The places of a list of stops for the map: "S" on the start, then the stops counted in driving order.
  const placesOf = (stops) => {
    let number = 0;
    return stops.map((stop) => {
      number += stop.stopType === 'START' ? 0 : 1;
      return { text: stop.stopType === 'START' ? 'S' : String(number), latitude: stop.latitude, longitude: stop.longitude };
    });
  };
  const numbersOf = (route) => placesOf(inOrder(route)).map((place) => place.text);
  const pathPoints = (route) => inOrder(route).reduce((sum, stop) => sum + decodePolyline(stop.path).length, 0);
  const onScreen = async () => (await stopsIn(t, LIST)).map((stop) => stop.name);

  /** The list shows the server's route: the order, the numbers, and the distance and minutes of every leg and of the route. */
  async function listShows(route, where) {
    const stops = inOrder(route);
    await user.waitFor(async () => sameList(await onScreen(), stopNames(route)), `${where}: the stops in the order of the server`);
    const listed = await stopsIn(t, LIST);
    t.check(sameList(listed.map((stop) => stop.number), numbersOf(route)), `${where}: the stops are numbered ${listed.map((stop) => stop.number).join(', ')}, expected ${numbersOf(route).join(', ')}`);
    stops.forEach((stop, index) => {
      if (index > 0) {
        const drive = `${driveText(stop.distanceFromPreviousKm, stop.minutesFromPrevious)} from ${stops[index - 1].stopType === 'START' ? 'the start' : 'the previous stop'}`;
        t.check(listed[index].meta.endsWith(drive), `${where}: stop ${listed[index].number} reads "${listed[index].meta}", the server says "${drive}"`);
      }
    });
    const facts = await factsIn(t, LIST);
    const length = `${route.totalDistanceKm.toFixed(1)} km ${route.roadBased ? 'by road' : 'in straight lines'}`;
    t.check(facts['Route length'] === length && facts['Estimated time'] === `${route.estimatedMinutes} min`, `${where}: the totals read "${facts['Route length']}" and "${facts['Estimated time']}", the server says "${length}" and "${route.estimatedMinutes} min"`);
  }

  // Two children get a seat the usual way: the parent asks, the driver accepts.
  await seatChild(parent, driver, await records.child('b'));
  await seatChild(parent, driver, await records.child('c'));
  const all = await admin.get('/api/admin/routes');
  const mine = all.filter((route) => route.driverId === driver.id).map((route) => route.tripType);
  t.check(sameList(mine, ['MORNING', 'AFTERNOON']), `API: the routes of the driver come as ${mine.join(', ')}, expected morning before afternoon`);
  const morning = await routeOf('MORNING');
  const saved = stopNames(morning);
  const stops = inOrder(morning);
  t.check(sameList(stops.map((stop) => stop.stopType), ['START', 'PICKUP', 'PICKUP', 'SCHOOL']), `the morning route should be the start, two pickups and the school, it is ${stops.map((stop) => stop.stopType).join(', ')}`);
  t.check(morning.roadBased === true, 'API: the server could not reach its routing server (roadBased is false), so a road path cannot be checked now');
  const places = placesOf(stops);
  const numbers = places.map((place) => place.text);

  // The route along the roads, stop by stop.
  await t.page('routes');
  await user.click('Refresh');
  await user.settled();
  await user.choose('Driver', driver.fullName, { contains: true });
  await listShows(morning, 'morning route');
  await user.see('Morning route: the driver goes to every home first, then to the schools.', { within: LIST });
  let phases = await phasesIn(t, LIST);
  t.check(sameList(phases, ['Start', 'Phase 1: pick up at homes', 'Phase 2: drop at schools']), `the morning route is headed ${phases.join(' | ')}`);
  const roads = await plannedLines(t, MAP, places, { roads: true, where: 'morning route' });
  t.note(`the route of ${driver.fullName} (two children seated through the API) shows ${saved.length} stops numbered ${numbers.join(', ')} under "${phases.join('", "')}", each with the server's distance and minutes, and the totals ${morning.totalDistanceKm.toFixed(1)} km by road and ${morning.estimatedMinutes} min; API returns the morning route before the afternoon one`);
  t.note(`road path: the map draws ${roads.legs.length} legs through ${roads.corners} points for ${places.length} places (the API sent ${pathPoints(morning)} road points; the map leaves out those too close together to see), every numbered marker on its own stop and every leg from one marker to the next (its ends at most ${roads.gap.toFixed(0)} px from the middle of a marker, where the road passes the house)`);
  const picture = await pictureWithMap(t, MAP, 'routes-page', { height: 1300 });
  t.note(`picture: ${picture.file}${picture.streetMap ? '' : ' (the street map behind the route did not load in this browser)'}`);

  // The same route while the server cannot reach its routing server. That cannot be arranged
  // on a server the check must not touch, so the answer is changed on its way to the page.
  const { averageSpeedKmh } = await admin.get('/api/settings');
  const straight = withoutRoadDirections(morning, averageSpeedKmh);
  const answers = await browser.changeAnswers('/api/admin/routes', (routes) => routes.map((route) => (route.id === morning.id ? straight : route)));
  try {
    await user.click('Refresh');
    await user.settled();
    await user.see('Road directions unavailable, showing straight lines.', { within: LIST });
    await user.see('The routing server could not be reached', { within: LIST });
    t.check(answers.used() > 0, 'the answer with the routes was not changed on its way to the page');
    await listShows(straight, 'route without road directions');
    const lines = await plannedLines(t, MAP, places, { roads: false, where: 'route without road directions' });
    await user.see('Straight line between stops', { within: '.split__detail' });
    t.note(`roadBased false (the answer of GET /api/admin/routes changed on its way to the page into what the server sends without its routing server): the notice "Road directions unavailable, showing straight lines." appears, the totals read "${straight.totalDistanceKm.toFixed(1)} km in straight lines", and the map draws ${lines.legs.length} dotted legs of exactly 2 points each, from the middle of one marker to the middle of the next (within ${lines.gap.toFixed(1)} px)`);
    const shot = await pictureWithMap(t, MAP, 'routes-page-straight-lines', { height: 1400 });
    t.note(`picture: ${shot.file}`);
  } finally {
    await answers.stop();
  }
  await user.click('Refresh');
  await user.settled();
  await user.gone('Road directions unavailable');
  await listShows(morning, 'morning route with the real answer again');
  await plannedLines(t, MAP, places, { roads: true, where: 'morning route with the real answer again' });

  // Swap the two pickups: straight lines while unsaved, the road path of the new order once saved.
  const [start, firstPickup, secondPickup, school] = stops;
  const swappedPlaces = placesOf([start, secondPickup, firstPickup, school]);
  const swapped = [start, secondPickup, firstPickup, school].map((stop) => stop.name);
  await user.click(`Move ${secondPickup.name} up`);
  await user.see('Unsaved order');
  t.check(sameList(await onScreen(), swapped), `after "Move up" the list reads ${(await onScreen()).join(' > ')}`);
  t.check((await stopsIn(t, LIST)).every((stop) => !stop.meta.includes(' from ')), 'the distances of the saved order are still shown beside an unsaved order');
  const unsaved = await plannedLines(t, MAP, swappedPlaces, { roads: false, where: 'unsaved order' });
  t.check((await user.isDisabled(`Move ${secondPickup.name} up`)) && (await user.isDisabled(`Move ${firstPickup.name} down`)) && (await user.isDisabled(`Move ${school.name} up`)), 'a pickup can be moved past the start or past the school');
  await user.click('Save order');
  await t.toast('Stop order saved.');
  await user.see('Set manually');
  const manual = await routeOf('MORNING');
  t.check(manual.manualOrder === true && manual.roadBased === true && sameList(stopNames(manual), swapped), `API: after saving the order is ${stopNames(manual).join(' > ')} (manual: ${manual.manualOrder})`);
  await listShows(manual, 'saved manual order');
  const redrawn = await plannedLines(t, MAP, swappedPlaces, { roads: true, where: 'saved manual order' });
  t.note(`reorder: "Move up" on the second pickup shows "Unsaved order", puts marker 1 on that pickup and joins the stops with ${unsaved.legs.length} dotted straight lines in the new order, without the old distances; a pickup cannot pass the start or the school (those buttons are disabled); Save order stores it ("Set manually") and the map draws the road path of the new order (${redrawn.corners} points, each leg from marker to marker) with the server's new distances (${manual.totalDistanceKm.toFixed(1)} km, ${manual.estimatedMinutes} min); API has the new order`);

  // Re-optimise.
  await user.click('Re-optimise');
  await user.dialog('Re-optimise this route?');
  await user.click('Re-optimise');
  await t.toast('Route re-optimised.');
  await user.dialog(null);
  await user.see('Optimised');
  let route = await routeOf('MORNING');
  t.check(route.manualOrder === false && sameList(stopNames(route), saved), `API: after Re-optimise the order is ${stopNames(route).join(' > ')} (manual: ${route.manualOrder}), expected the shortest order ${saved.join(' > ')}`);
  await listShows(route, 're-optimised route');
  const optimised = await plannedLines(t, MAP, places, { roads: true, where: 're-optimised route' });
  t.note(`re-optimise: confirmed in a dialog; the route is "Optimised" again in the order ${stopNames(route).join(' > ')} (${route.totalDistanceKm.toFixed(1)} km; the manual order was ${manual.totalDistanceKm.toFixed(1)} km) and the map draws the road path of that order again (${optimised.corners} points); API agrees`);

  // An order the server refuses. While the page shows the route, the parent moves a pickup point
  // in the app: the server plans the route anew, and the stops on the page are no longer its stops.
  const child = await records.child('c');
  const idsOf = (candidate) => candidate.stops.map((stop) => stop.id).sort((a, b) => a - b);
  await movePickupPoint(parent, child, { latitude: child.pickupLatitude + 0.0006, longitude: child.pickupLongitude + 0.0004 });
  const planned = await routeOf('MORNING');
  t.check(!sameList(idsOf(planned), idsOf(route)), 'API: the stops of the route kept their ids after the pickup point moved, so the page is not out of date');
  t.expectProblem(/status of 4\d\d.*\/order/);
  await user.click(`Move ${secondPickup.name} up`);
  await user.see('Unsaved order');
  await user.click('Save order');
  const refusal = await user.alert('');
  await user.see('Unsaved order');
  await user.click('Discard changes');
  await user.gone('Unsaved order');
  route = await routeOf('MORNING');
  t.check(route.manualOrder === false && sameList(stopNames(route), stopNames(planned)), 'a refused order changed the route');
  await user.click('Refresh');
  await user.settled();
  await listShows(route, 'route after the pickup point moved');
  await plannedLines(t, MAP, placesOf(inOrder(route)), { roads: true, where: 'route after the pickup point moved' });
  t.note(`an order for a route that changed meanwhile (the parent moved a pickup point through the API, so the server planned the route anew): Save order is refused and the server's message is shown above the stops ("${refusal}"); the edit stays until Discard changes; API unchanged; Refresh shows the new plan with its road path`);

  // The afternoon route of the same driver: schools first, then homes.
  await user.click('Afternoon');
  const afternoon = await routeOf('AFTERNOON');
  await listShows(afternoon, 'afternoon route');
  await user.see('Afternoon route: the driver collects at the schools first, then goes to every home.', { within: LIST });
  phases = await phasesIn(t, LIST);
  t.check(sameList(phases, ['Start', 'Phase 1: collect at schools', 'Phase 2: drop at homes']), `the afternoon route is headed ${phases.join(' | ')}`);
  const back = await plannedLines(t, MAP, placesOf(inOrder(afternoon)), { roads: true, where: 'afternoon route' });
  t.note(`Afternoon: "${phases.join('", "')}" with ${stopNames(afternoon).join(' > ')}, as the API has it (${afternoon.totalDistanceKm.toFixed(1)} km by road, ${afternoon.estimatedMinutes} min), drawn along the roads through ${back.corners} points`);
}

// ---------------------------------------------------------------------------------------------
// A running trip: the planned road path, the moving vehicle, stops done and the next stop
// ---------------------------------------------------------------------------------------------

/** `count` positions spread evenly along a line of points, the last point included. */
function along(points, count) {
  const picked = [];
  for (let step = 1; step <= count; step += 1) {
    picked.push(points[Math.round((step * (points.length - 1)) / count)]);
  }
  return picked;
}

async function liveTripFlow(t) {
  const { user, browser, admin, records } = t;
  const driver = await records.driver();
  const MAP = '.map--live';
  const SELECTED = '.live__selected';
  const card = { css: '.trip-card', name: driver.fullName, contains: true };
  const vehicleOf = (drawn) => drawn?.vehicles.find((vehicle) => vehicle.name.startsWith(driver.fullName));
  const legStates = (found) => found.legs.map((leg) => leg.state ?? 'to do');
  const rosterOnScreen = () =>
    browser.evaluate(`Object.fromEntries(Array.from(document.querySelectorAll('${SELECTED} .roster__item'), (item) => [item.querySelector('.roster__name').textContent, item.querySelector('.roster__status').textContent.trim()]))`);

  // Today's morning trip of the check's driver, with the two children seated in the Routes flow.
  const trip = await driverTrip(driver, 'MORNING');
  t.check(Boolean(trip), 'the server has no morning trip today for the driver of the check (it plans trips on school days), so a running trip cannot be shown');
  t.check(trip.status === 'SCHEDULED', `the morning trip of the check's driver is already ${trip.status}`);

  await t.page('live');
  await user.settled();
  t.check(!(await user.has(card)), 'the trip is listed as on the road before the driver started it');

  // The driver starts the trip in the app: the page shows it without being refreshed.
  records.runningTrip = trip;
  const plan = await trip.start();
  const { stops } = plan;
  t.check(plan.trip.status === 'IN_PROGRESS' && plan.roadBased === true && sameList(stops.map((stop) => stop.stopType), ['PICKUP', 'PICKUP', 'SCHOOL']), `API: the started trip is ${plan.trip.status}, road based ${plan.roadBased}, with the stops ${stops.map((stop) => stop.stopType).join(', ')}`);
  const places = [{ text: 'S', latitude: plan.startLatitude, longitude: plan.startLongitude }, ...stops.map((stop) => ({ text: String(stop.order), latitude: stop.latitude, longitude: stop.longitude }))];
  const childAt = (stop) => plan.roster.find((entry) => entry.studentId === stop.studentIds[0]);
  const drawnTrip = (where) => plannedLines(t, MAP, places, { roads: true, where });
  await user.waitFor(() => user.has(card), 'the started trip to appear under "On the road now" by itself', 30_000);
  await user.click(card);
  await user.see(`${driver.fullName}: morning trip`, { within: SELECTED });
  await user.settled();
  await user.see(`${plan.totalDistanceKm.toFixed(1)} km by road`, { within: SELECTED });
  await user.see(`0 of 3 stops done · next stop: ${stops[0].name}`, { within: SELECTED });

  // The planned road path, before the vehicle has reported a position.
  let found = await drawnTrip('running trip');
  t.check(sameList(legStates(found), ['next', 'to do', 'to do']), `the legs are drawn as ${legStates(found).join(', ')}, expected the first as the path to the next stop`);
  t.check(found.drawn.markers.every((marker) => !marker.done && marker.next === (marker.text === '1')), 'before any boarding, stop 1 should be the emphasised next stop and no stop done');
  t.check(!vehicleOf(found.drawn), 'a vehicle marker is shown before the vehicle reported a position');
  let listed = await stopsIn(t, SELECTED);
  t.check(sameList(listed.map((stop) => stop.progress), ['Next stop', 'To do', 'To do']) && sameList(listed.map((stop) => stop.name), stops.map((stop) => stop.name)), `the stop list reads ${listed.map((stop) => `${stop.name}: ${stop.progress}`).join(' | ')}`);
  stops.forEach((stop, index) => {
    const drive = `${driveText(stop.distanceFromPreviousKm, stop.minutesFromPrevious)} from ${index === 0 ? 'the start' : 'the previous stop'}`;
    t.check(listed[index].meta.endsWith(drive), `stop ${index + 1} of the running trip reads "${listed[index].meta}", the server says "${drive}"`);
  });
  const phases = await phasesIn(t, SELECTED);
  t.check(sameList(phases, ['Phase 1: pick up at homes', 'Phase 2: drop at schools']), `the stops of the running trip are headed ${phases.join(' | ')}`);
  t.note(`${driver.fullName} starts today's morning trip through the API: it appears under "On the road now" by itself; selecting it draws the planned road path from the start (S) to the stops 1, 2 and 3 through ${found.corners} points, every marker on its stop, the leg to stop 1 as the path to the next stop and marker 1 emphasised; the stop list has the two phases, "Next stop" on stop 1 and the server's distance and minutes on every leg; totals "${plan.totalDistanceKm.toFixed(1)} km by road", "0 of 3 stops done"`);

  // The vehicle drives the first leg and the first child boards.
  const firstLeg = along(decodePolyline(stops[0].path), 12);
  await trip.report(firstLeg);
  await user.waitFor(async () => {
    found = await drawnTrip('running trip with the vehicle on its way');
    const vehicle = vehicleOf(found.drawn);
    return vehicle && apart(vehicle, found.legs[0].to) < 3;
  }, 'the vehicle marker to stand at the last reported position, the end of the first leg', 15_000);
  await user.waitFor(async () => (await user.text('.live__trips')).includes('Updated'), 'the trip card to say when the position was updated');
  const first = childAt(stops[0]);
  await trip.board(first.studentId);
  await user.waitFor(async () => (await rosterOnScreen())[first.studentName] === 'Boarded', `${first.studentName} to be shown as boarded`, 15_000);
  await user.waitFor(async () => {
    listed = await stopsIn(t, SELECTED);
    return sameList(listed.map((stop) => stop.progress), ['Done', 'Next stop', 'To do']);
  }, 'the stop list to show stop 1 as done and stop 2 as the next stop', 15_000);
  await user.see(`1 of 3 stops done · next stop: ${stops[1].name}`, { within: SELECTED });
  await user.waitFor(async () => {
    found = await drawnTrip('running trip after the first boarding');
    return sameList(legStates(found), ['done', 'next', 'to do']);
  }, 'the map to draw the first leg as driven and the second as the path to the next stop');
  const marker = (text) => found.drawn.markers.find((candidate) => candidate.text === text);
  t.check(marker('1').done && !marker('1').next && marker('2').next && !marker('2').done && !marker('3').done && !marker('3').next, 'after the first boarding, marker 1 should be marked done and marker 2 emphasised as the next stop');
  t.check(Boolean(vehicleOf(found.drawn)), 'the vehicle marker disappeared after the boarding');
  let onServer = await admin.get(`/api/admin/trips/${trip.id}`);
  const [lastLatitude, lastLongitude] = firstLeg.at(-1);
  t.check(
    onServer.trip.boarded === 1 && onServer.stops[0].done === true && onServer.stops[1].done === false && onServer.trip.lastLatitude === lastLatitude && onServer.trip.lastLongitude === lastLongitude,
    `API: the trip has ${onServer.trip.boarded} boarded, stop 1 done ${onServer.stops[0].done}, last position ${onServer.trip.lastLatitude}, ${onServer.trip.lastLongitude}`,
  );
  t.note(`the driver's phone reports ${firstLeg.length} positions along the first leg and ${first.studentName} boards (API): without a refresh the vehicle marker stands at the last reported position (the end of the first leg), the roster says "Boarded", the stop list says "Done" on stop 1 and "Next stop" on stop 2, the totals say "1 of 3 stops done · next stop: ${stops[1].name}", and on the map marker 1 is marked done, marker 2 is the emphasised next stop, the first leg is drawn as driven and the second as the path to the next stop; API agrees`);

  // The vehicle drives on, a third of the way to stop 2: the marker follows it along the road.
  const second = childAt(stops[1]);
  const secondLeg = along(decodePolyline(stops[1].path), 12);
  const lastLeg = along(decodePolyline(stops[2].path), 12);
  await trip.report(secondLeg.slice(0, 4));
  await user.waitFor(async () => {
    found = await drawnTrip('running trip on the way to stop 2');
    const vehicle = vehicleOf(found.drawn);
    return vehicle && apart(vehicle, found.legs[0].to) > 15;
  }, 'the vehicle marker to leave stop 1 for stop 2', 15_000);
  const picture = await pictureWithMap(t, MAP, 'live-trip', { height: 1650 });
  t.note(`the vehicle drives on (4 more positions): its marker leaves stop 1 along the path to stop 2. picture: ${picture.file}${picture.streetMap ? '' : ' (the street map behind the route did not load in this browser)'}`);

  // The rest of the trip: the second child boards, both are dropped at the school, the trip ends.
  await trip.report(secondLeg.slice(4));
  await trip.board(second.studentId);
  await trip.report(lastLeg);
  for (const studentId of stops[2].studentIds) {
    await trip.dropOff(studentId);
  }
  await user.see('3 of 3 stops done', { within: SELECTED });
  await user.waitFor(async () => Object.values(await rosterOnScreen()).every((status) => status === 'Dropped off'), 'both children to be shown as dropped off', 15_000);
  await user.waitFor(async () => {
    found = await drawnTrip('running trip with every stop done');
    return found.legs.every((leg) => leg.state === 'done') && found.drawn.markers.every((candidate) => candidate.text === 'S' || (candidate.done && !candidate.next));
  }, 'the map to mark every stop as done and every leg as driven');
  await trip.complete();
  records.runningTrip = null;
  await user.waitFor(async () => !(await user.has(card)), 'the finished trip to leave "On the road now" by itself', 30_000);
  await user.waitFor(async () => (await readMap(t, MAP)).lines.length === 0, 'the route of the finished trip to leave the map');
  t.note(`the rest of the trip through the API (${second.studentName} boards, both children are dropped at the school, the driver ends the trip): the page follows without a refresh: "3 of 3 stops done", both children "Dropped off", every marker done and every leg driven; when the trip ends it leaves "On the road now" and its route leaves the map`);

  // The trip record: the planned road path beside the recorded GPS path.
  const positions = firstLeg.length + secondLeg.length + lastLeg.length;
  const record = { name: `Open Morning trip of ${driver.fullName}`, contains: true };
  const DRAWER = '.map--drawer';
  async function tripRecord(tab) {
    await user.click(tab);
    await user.settled();
    await t.pageTo(record);
    await user.click(record);
    await user.dialog('Trip record');
    await user.settled();
    await user.see(`Recorded GPS path: ${positions} positions covering`);
    const facts = await factsIn(t, '[role="dialog"]');
    t.check(
      facts.Status === 'Completed' && facts['Planned distance'] === `${plan.totalDistanceKm.toFixed(1)} km by road` && facts['Stops done'] === '3 of 3' && facts['Planned duration'] === `${plan.estimatedMinutes} min`,
      `the trip record opened from ${tab} reads ${JSON.stringify(facts)}`,
    );
    const drawn = await plannedLines(t, DRAWER, places, { roads: true, where: `trip record opened from ${tab}` });
    // In the record the plan is one line of one colour (it is compared with the recorded path); the markers say what was done.
    t.check(drawn.legs.every((leg) => leg.state === null) && drawn.drawn.markers.every((candidate) => candidate.text === 'S' || candidate.done), `the trip record opened from ${tab} draws the legs as ${legStates(drawn).join(', ')} and the markers ${drawn.drawn.markers.filter((candidate) => candidate.done).map((candidate) => candidate.text).join(', ')} as done`);
    t.check(drawn.drawn.track > 3, `the trip record opened from ${tab} draws the recorded path through ${drawn.drawn.track} points`);
    return drawn;
  }
  const today = await tripRecord('Today\'s trips');
  const recorded = /covering ([\d.]+ km)/.exec(await user.text())?.[1];
  listed = await stopsIn(t, '[role="dialog"]');
  t.check(sameList(listed.map((stop) => stop.progress), ['Done', 'Done', 'Done']), `the stops of the trip record read ${listed.map((stop) => stop.progress).join(', ')}`);
  onServer = await admin.get(`/api/admin/trips/${trip.id}`);
  const path = await admin.get(`/api/admin/trips/${trip.id}/path`);
  t.check(onServer.trip.status === 'COMPLETED' && onServer.trip.droppedOff === 2 && path.length === positions, `API: the trip is ${onServer.trip.status} with ${onServer.trip.droppedOff} dropped off and ${path.length} recorded positions`);
  const shot = await pictureWithMap(t, DRAWER, 'trip-record', { height: 1250 });
  await browser.press('Escape');
  await user.dialog(null);
  await tripRecord('History');
  await browser.press('Escape');
  await user.dialog(null);
  t.note(`trip record (opened from Today's trips and again from History): "Completed", "Planned distance ${plan.totalDistanceKm.toFixed(1)} km by road", "Planned duration ${plan.estimatedMinutes} min", "Stops done 3 of 3", every stop "Done" with its leg; the map draws the planned road path (${today.corners} points) and over it the recorded GPS path (${positions} positions covering ${recorded}, drawn through ${today.drawn.track} points); API: COMPLETED, ${path.length} positions`);
  t.note(`picture: ${shot.file}`);
  records.left.push(`Today's morning trip of ${driver.fullName} (trip id ${trip.id}): completed, two children dropped at school, ${positions} recorded positions. The server also planned an afternoon trip for today, which stays "Scheduled" and is not driven`);
}

// ---------------------------------------------------------------------------------------------
// Support desk
// ---------------------------------------------------------------------------------------------

async function supportFlow(t) {
  const { user, browser, admin, records } = t;
  const parent = await records.parent();
  const ticket = await records.ticket();
  const fromApi = async () => (await admin.get('/api/admin/tickets', { kind: 'COMPLAINT' })).find((candidate) => candidate.id === ticket.id);

  await t.page('support');
  await user.fill('Search tickets', ticket.ref);
  await user.click(`Open ticket ${ticket.ref}`);
  await user.dialog(`Ticket ${ticket.ref}`);
  await user.settled();
  t.check((await user.screen()).address === `#/support/${ticket.ref}`, 'opening a ticket should put its reference in the address');
  await user.see(ticket.subject);
  await user.see('<img src=x onerror=');
  t.check(await browser.evaluate("document.querySelectorAll('[role=\"dialog\"] .ticket img, [role=\"dialog\"] .ticket script, [role=\"dialog\"] .ticket b').length === 0"), 'markup in the ticket became elements of the page');
  t.note(`the ticket of ${parent.fullName} opens from the list at #/support/${ticket.ref}; the <b>, <img onerror> and <script> typed in it are shown as text and nothing ran`);

  // Resolving needs a response.
  await user.choose('Status', 'Resolved');
  const mark = t.mark();
  await user.click('Save update');
  await user.fieldError('Write a response so the sender knows the outcome');
  t.check(t.sent(mark, 'PUT', '/api/admin/tickets/').length === 0, 'resolving without a response was sent to the server');
  t.check((await fromApi()).status === 'OPEN', 'API: the ticket is no longer open');
  t.note('resolve without a response: blocked under the field ("Write a response so the sender knows the outcome"), nothing sent, API still OPEN');

  // Reply.
  const reply = `Check ${records.tag}: we are asking the driver about both days.`;
  await user.choose('Status', 'In progress');
  await user.fill('Response to the sender', reply);
  await user.click('Save update');
  await t.toast(`Ticket ${ticket.ref} is now in progress. The sender has been notified.`);
  await user.see(`Answered by ${admin.fullName}`);
  let saved = await fromApi();
  t.check(saved.status === 'IN_PROGRESS' && saved.response === reply && saved.respondedByName === admin.fullName, `API: the ticket is ${saved.status} with the response "${saved.response}"`);
  const seenByParent = (await parent.get('/api/support/tickets')).find((candidate) => candidate.id === ticket.id);
  t.check(seenByParent?.status === 'IN_PROGRESS' && seenByParent.response === reply, 'the parent does not see the reply through the API');
  t.note('reply with status "In progress": toast, the drawer shows the response and who answered; API agrees and the parent reads the same reply');

  // Resolve.
  const outcome = `Check ${records.tag}: the driver now leaves ten minutes earlier.`;
  await user.choose('Status', 'Resolved');
  await user.fill('Response to the sender', outcome);
  await user.click('Save update');
  await t.toast(`Ticket ${ticket.ref} is now resolved. The sender has been notified.`);
  saved = await fromApi();
  t.check(saved.status === 'RESOLVED' && saved.response === outcome, `API: the ticket is ${saved.status}`);
  const notified = (await parent.get('/api/notifications')).filter((item) => item.refType === 'COMPLAINT' && item.refId === ticket.id);
  t.check(notified.length >= 2, `the parent has ${notified.length} notifications about the ticket, expected one per update`);
  await browser.press('Escape');
  await user.dialog(null);
  t.check((await user.screen()).address === '#/support', 'closing the ticket should return the address to #/support');
  await user.see('Resolved', { within: '.tabs__panel:not([hidden]) table' });
  t.note('resolve with a response: toast; the list row shows "Resolved"; API: RESOLVED, and the parent was notified of both updates');
}

// ---------------------------------------------------------------------------------------------
// Payments
// ---------------------------------------------------------------------------------------------

async function paymentsFlow(t) {
  const { user, browser, admin, records, month, today } = t;
  const driver = await records.driver();
  const parent = await records.parent();
  const panel = '.tabs__panel:not([hidden])';
  const activity = async (action, since) => (await admin.get('/api/admin/activity')).filter((entry) => entry.action === action && entry.actorName === admin.fullName && Date.parse(entry.createdAt) >= since - 2000);
  const invoiceOfParent = async () => (await admin.get('/api/admin/invoices', { month })).find((invoice) => invoice.parentId === parent.id);

  let invoice = await invoiceOfParent();
  t.check(invoice?.status === 'UNPAID', `the parent of the check should have an unpaid invoice for ${month}, found ${invoice?.status ?? 'none'}`);

  // Generate invoices for the current month.
  await t.page('payments');
  let startedAt = Date.now();
  await user.click('Generate invoices');
  await user.dialog('Generate invoices');
  t.check((await user.valueOf('Month')) === month, `the dialog should start on the current month ${month}`);
  await user.click('Generate invoices');
  const billed = await t.toast(/billed for|Nothing new to bill for/);
  await user.dialog(null);
  const [generated] = await activity('GENERATE_INVOICES', startedAt);
  t.check(Boolean(generated) && generated.details.startsWith(`${month}:`), `API: the activity log has no GENERATE_INVOICES entry for ${month}`);
  const lines = Number(/^(\d+) fee line/.exec(billed)?.[1] ?? 0);
  t.check(generated.details.includes(`${lines} fee line`), `the toast said ${lines} fee lines, the activity log says "${generated.details}"`);
  t.note(`generate invoices for ${month}: the dialog starts on the current month; toast "${billed}"; API activity log: "${generated.details}"`);

  // A reminder for the unpaid invoice of the check's parent.
  await user.choose('Status', 'Unpaid');
  await user.setValue('Month', month);
  await user.settled();
  const remind = `Send a reminder for invoice ${invoice.invoiceNo} to ${parent.fullName}`;
  await t.pageTo(remind);
  await user.click(remind);
  await t.toast(`Reminder sent to ${parent.fullName} for invoice ${invoice.invoiceNo}.`);
  await user.see('Reminded', { within: panel });
  invoice = await invoiceOfParent();
  t.check(invoice.lastReminderOn === today, `API: the invoice was last reminded on ${invoice.lastReminderOn}, expected ${today}`);
  t.check((await parent.get('/api/notifications')).some((item) => item.title === 'Payment reminder' && item.refType === 'Invoice' && item.refId === invoice.id), 'the parent did not receive the payment reminder');
  t.note(`remind: invoice ${invoice.invoiceNo} (found with the filters Unpaid and ${month}) gets "Reminded …" in its row; API: lastReminderOn ${today}; the parent received "Payment reminder"`);

  // The parent pays in the app's demo checkout: first with the test card that is declined, then
  // with the one that is approved. The Transactions tab shows both, each with how it was paid.
  const pay = (cardLast4) => parent.post(`/api/parent/invoices/${invoice.id}/pay`, { method: 'CARD', cardLast4 });
  const declined = await pay('0002');
  const payment = await pay('4242');
  t.check(declined.status === 'FAILED' && declined.methodDetail === 'Card ending 0002', `API: the payment with the declined test card is ${declined.status} with the method detail "${declined.methodDetail}"`);
  t.check(payment.status === 'SUCCESS' && payment.methodDetail === 'Card ending 4242', `API: the payment is ${payment.status} with the method detail "${payment.methodDetail}"`);
  // The cells of the Transactions rows, by the heading of their column.
  const transactions = () =>
    browser.evaluate(`(() => {
      const table = document.querySelector('${panel} table');
      const headings = Array.from(table.querySelectorAll('thead th'), (cell) => cell.textContent.trim().replace(/ [▲▼]$/, ''));
      return Array.from(table.querySelectorAll('tbody tr'), (row) => Object.fromEntries(headings.map((heading, index) => [heading, row.cells[index]?.innerText.replace(/\\s+/g, ' ').trim() ?? ''])));
    })()`);
  await user.click('Transactions');
  await user.settled();
  await user.fill('Search transactions', invoice.invoiceNo);
  await user.waitFor(async () => (await transactions()).length === 2, 'the two payments of the invoice in the Transactions tab');
  let rows = await transactions();
  const methods = rows.map((row) => `${row.Result}: ${row.Method}`).sort();
  t.check(sameList(methods, ['Failed: Card Card ending 0002', 'Successful: Card Card ending 4242']), `Transactions shows the payments of the invoice as ${methods.join(' | ')}`);
  t.check(rows.every((row) => Object.values(row).some((cell) => cell.includes(parent.fullName))), 'Transactions does not name the parent of the payments');
  await user.see(declined.failureReason, { within: panel });
  // The method detail can be searched for as well.
  await user.fill('Search transactions', 'ending 4242');
  await user.waitFor(async () => (rows = await transactions()).length > 0 && rows.every((row) => row.Method.includes('Card ending 4242')), 'the search for "ending 4242" to keep only payments made with that card');
  t.check(rows.some((row) => Object.values(row).some((cell) => cell.includes(invoice.invoiceNo))), 'the search for "ending 4242" lost the payment of the check');
  await user.fill('Search transactions', '');
  t.note(`the parent pays through the API as the app's demo checkout does: the test card ending 0002 is declined, the card ending 4242 is approved (receipt ${payment.receiptNo ?? 'none'}). Transactions lists both for invoice ${invoice.invoiceNo}: "Failed" with "Card" and "Card ending 0002" and the reason "${declined.failureReason}", and "Successful" with "Card" and "Card ending 4242"; searching "ending 4242" finds the payment by its method detail`);

  // Generate settlements: the check's driver is owed the paid fees minus the service fee.
  await user.click('Driver settlements');
  await user.settled();
  startedAt = Date.now();
  await user.click('Generate settlements');
  await user.dialog('Generate driver settlements');
  t.check((await user.valueOf('Month')) === month, `the dialog should start on the current month ${month}`);
  await user.click('Generate settlements');
  const settled = await t.toast(/calculated for|No settlements for/);
  await user.dialog(null);
  const payoutOfDriver = async () => (await admin.get('/api/admin/payouts')).find((payout) => payout.driverId === driver.id && payout.payoutMonth === month);
  let payout = await payoutOfDriver();
  const gross = invoice.lines.filter((line) => line.driverId === driver.id).reduce((sum, line) => sum + Number(line.amount), 0);
  const { commissionRate } = await admin.get('/api/settings');
  const commission = Math.round(gross * Number(commissionRate) * 100) / 100;
  t.check(Boolean(payout), 'API: there is no settlement for the driver of the check');
  t.check(payout.status === 'SCHEDULED' && Number(payout.grossAmount) === gross && Math.abs(Number(payout.commission) - commission) < 0.011, `API: the settlement is ${JSON.stringify(payout)}, expected ${gross} collected and ${commission} service fee`);
  const [calculated] = await activity('GENERATE_PAYOUTS', startedAt);
  t.check(Boolean(calculated), 'API: the activity log has no GENERATE_PAYOUTS entry');
  t.note(`generate settlements for ${month}: toast "${settled}"; API: ${driver.fullName} is owed ${payout.netAmount} (collected ${gross} minus ${Number(commissionRate) * 100}% service fee ${payout.commission}), status SCHEDULED; activity log "${calculated.details}"`);

  // Mark that one settlement as paid.
  const markPaid = { name: `settlement of ${driver.fullName} as paid`, contains: true };
  await t.pageTo(markPaid);
  await user.click(markPaid);
  await user.dialog(`Mark the settlement of ${driver.fullName} as paid?`);
  await user.click('Mark as paid');
  const paid = await t.toast(`Settlement of ${driver.fullName} marked as paid`);
  await user.dialog(null);
  payout = await payoutOfDriver();
  t.check(payout.status === 'PAID' && Boolean(payout.reference), `API: the settlement is ${payout.status}`);
  t.check((await driver.get('/api/notifications')).some((item) => item.title === 'Payout sent'), 'the driver was not told about the payout');
  t.note(`mark as paid (only the settlement of the check's driver): toast "${paid}"; API: PAID with reference ${payout.reference}; the driver received "Payout sent"`);
  records.left.push(`Invoice ${invoice.invoiceNo} of the parent (paid, simulated) and settlement ${payout.reference} of ${driver.fullName} (paid)`);
}

// ---------------------------------------------------------------------------------------------
// Reports
// ---------------------------------------------------------------------------------------------

async function reportsFlow(t) {
  const { user, browser, admin } = t;
  const startedAt = Date.now();
  let mark = t.mark();

  // The preview loads by itself.
  const heading = () => browser.evaluate("document.querySelector('.report__head .card__title')?.textContent ?? null");
  await t.page('reports');
  await user.waitFor(heading, 'the heading of the preview');
  const from = await user.valueOf('From');
  const to = await user.valueOf('To');
  const trips = await admin.get('/api/admin/reports/TRIPS', { from, to });
  t.check((await heading()) === trips.title, `the preview is headed "${await heading()}"; the API calls it "${trips.title}"`);
  t.check(t.sent(mark, 'GET', '/api/admin/reports/TRIPS').length === 1, 'opening the page should ask for the Trips preview once');
  t.note(`the preview "${trips.title}" is on screen as soon as the page opens, without pressing a button`);

  // It follows the choice of report, and shows what the API returns for the same dates.
  async function choose(type) {
    const expected = await admin.get(`/api/admin/reports/${type}`, { from, to });
    await user.click({ css: `label.choice:has(input[value="${type}"])` });
    await user.waitFor(async () => (await heading()) === expected.title, `the heading "${expected.title}"`);
    await user.settled();
    await user.see(`${expected.rows.length} row`);
    if (expected.rows.length === 0) {
      await user.see('No rows in this period');
    } else {
      const headings = await browser.evaluate("Array.from(document.querySelectorAll('.table thead th'), (cell) => cell.textContent.trim().replace(/ [▲▼]$/, ''))");
      t.check(sameList(headings, expected.columns), `the preview has the columns ${headings.join(', ')}; the API has ${expected.columns.join(', ')}`);
    }
    return expected;
  }
  const payments = await choose('PAYMENTS');
  const preview = await choose('DRIVERS');
  t.check(preview.rows.length > 0, 'the Driver report should have rows: the check needs a preview with a table');
  t.note(
    `choosing a type reloads the preview with the API's title, columns and rows for ${from} to ${to}: "${payments.title}" (${payments.rows.length} rows${payments.rows.length === 0 ? ', shown as "No rows in this period"' : ''}), ` +
      `then "${preview.title}" (${preview.columns.length} columns, ${preview.rows.length} rows)`,
  );

  // A start date after the end date: explained, and nothing is requested or exported.
  const dayAfter = new Date(Date.parse(`${to}T00:00:00Z`) + 86_400_000).toISOString().slice(0, 10);
  mark = t.mark();
  await user.setValue('From', dayAfter);
  await user.alert('The start date must be on or before the end date.');
  t.check((await user.isDisabled('Export CSV')) && (await user.isDisabled('Refresh')), 'Export CSV and Refresh should be disabled while the dates are wrong');
  t.check(t.sent(mark, 'GET', '/api/admin/reports/').length === 0, 'a report was requested for a start date after the end date');
  await user.setValue('From', from);
  await user.waitFor(async () => !(await user.isDisabled('Export CSV')), 'Export CSV to be enabled again');
  await user.settled();
  t.note('start date after end date: "The start date must be on or before the end date." is shown, both buttons are disabled and nothing is requested');

  // Export: a file with the server's name is downloaded.
  const fileName = `novasys-drivers-${from}-to-${to}.csv`;
  const before = browser.downloads.length;
  await user.click('Export CSV');
  await t.toast(`Report exported as ${fileName}.`);
  const download = await user.waitFor(() => browser.downloads.slice(before).find((candidate) => candidate.state === 'completed'), 'the download to finish', 15_000);
  t.check(download.fileName === fileName, `the downloaded file is called ${download.fileName}, expected ${fileName}`);
  t.check(download.url.startsWith('blob:'), 'the file should be downloaded from a temporary blob: address');
  const { readFile } = await import('node:fs/promises');
  const csv = (await readFile(download.file, 'utf8')).replace(/^\uFEFF/, '');
  const firstLine = csv.split(/\r?\n/)[0];
  t.check(preview.columns.every((column) => firstLine.includes(column)), `the first line of the file is "${firstLine}"`);
  const missing = preview.rows.map((row) => String(row[0])).filter((name) => !csv.includes(name));
  t.check(missing.length === 0, `the file should name every driver of the preview; it lacks ${missing.join(', ')}`);
  const exports = (await admin.get('/api/admin/activity')).filter((entry) => entry.actorName === admin.fullName && Date.parse(entry.createdAt) >= startedAt - 2000 && /REPORT/.test(entry.action));
  t.check(exports.length === 1 && exports[0].action === 'EXPORT_REPORT', `API: the activity log has ${exports.map((entry) => entry.action).join(', ') || 'no report entries'}; expected exactly one EXPORT_REPORT`);
  t.note(`Export CSV: toast, and the browser downloads "${download.fileName}" (${csv.length} characters, first line "${firstLine}"); API activity log: exactly one EXPORT_REPORT ("${exports[0].details}") and nothing for the previews`);
}

// ---------------------------------------------------------------------------------------------
// Send notification
// ---------------------------------------------------------------------------------------------

async function notifyFlow(t) {
  const { user, admin, records } = t;
  const driver = await records.driver();
  const parent = await records.parent();
  const title = `Console check ${records.tag}`;
  const message = 'An automated check of the administrator console sent this. No action is needed.';
  const startedAt = Date.now();

  await t.page('notify');
  await user.choose('Audience', 'Drivers (', { contains: true });
  const reach = await user.waitFor(async () => /Goes to: Drivers — (\d+) active accounts?\./.exec((await user.text('.message-preview__reach')) ?? ''), 'the number of driver accounts');
  const count = Number(reach[1]);
  const active = (await admin.get('/api/admin/drivers')).filter((candidate) => candidate.accountStatus === 'ACTIVE').length;
  t.check(count === active, `the page says ${count} active driver accounts, the API has ${active}`);

  await user.click('Review and send');
  await user.fieldError('Enter a title');
  await user.fieldError('Enter a message');
  await user.fill('Title', title);
  await user.fill('Message', message);
  await user.see(title, { within: '.message-preview' });
  await user.click('Review and send');
  await user.dialog('Send this notification?');
  await user.see(`This goes to ${count} people (drivers) now and cannot be recalled.`);
  await user.click('Send notification');
  await t.toast(`Notification sent to ${count} people.`);
  await user.dialog(null);
  await user.see(`Sent to ${count} people`);
  await user.see(`Sent "${title}" to ${count} drivers`);

  const [logged] = (await admin.get('/api/admin/activity')).filter((entry) => entry.action === 'BROADCAST_NOTIFICATION' && Date.parse(entry.createdAt) >= startedAt - 2000);
  t.check(logged?.details === `Sent "${title}" to ${count} drivers`, `API: the activity log says "${logged?.details}"`);
  t.check((await driver.get('/api/notifications')).some((item) => item.title === title && item.message === message), 'the driver of the check did not receive the notification');
  t.check(!(await parent.get('/api/notifications')).some((item) => item.title === title), 'the parent of the check received a notification sent to drivers only');
  records.left.push(`Notification "${title}" in the list of every active driver account (${count})`);
  t.note(`audience Drivers: the page says "Goes to: Drivers — ${count} active accounts" (API: ${active} active driver accounts); an empty form is blocked; the confirmation says ${count} people; after sending the toast, the green banner and "Recently sent" all say ${count}; API: the activity log agrees, the check's driver received it and the check's parent did not`);
}

// ---------------------------------------------------------------------------------------------
// Change password dialog (the password is never changed)
// ---------------------------------------------------------------------------------------------

async function passwordFlow(t) {
  const { user, admin, records, apiBase } = t;
  const wrongCurrent = `Wrong-${records.tag}-0`;
  t.check(wrongCurrent !== admin.password, 'the wrong current password of the check happens to be the real one');
  const mark = t.mark();
  const submit = async (current, next, repeat) => {
    await user.fill('Current password', current);
    await user.fill('New password', next);
    await user.fill('Repeat the new password', repeat);
    await user.click('Change password');
  };

  await user.click({ css: '.account__button' });
  await user.click('Change password');
  await user.dialog('Change password');

  // The rules the page checks itself.
  await user.click('Change password');
  await user.fieldError('Enter your current password');
  await user.fieldError('Enter a new password');
  await user.fieldError('Repeat the new password');
  await submit(wrongCurrent, 'short1', 'short1');
  await user.fieldError('Password must be 8 to 72 characters');
  await submit(wrongCurrent, 'onlyletters', 'onlyletters');
  await user.fieldError('Password must contain at least one letter and one number');
  await submit(wrongCurrent, `New-${records.tag}-9x`, `New-${records.tag}-9y`);
  await user.fieldError('The two new passwords do not match');
  await submit(wrongCurrent, wrongCurrent, wrongCurrent);
  await user.fieldError('Choose a password different from the current one');
  t.check(t.sent(mark, 'PUT', '/api/auth/password').length === 0, 'a password the page should have refused was sent to the server');
  t.note('the dialog checks by itself: three required fields, 8 to 72 characters, a letter and a number, the repeat must match, the new one must differ; none of these is sent');

  // A wrong current password: the server refuses and says why.
  t.expectProblem(/status of 400.*\/api\/auth\/password/);
  await submit(wrongCurrent, `New-${records.tag}-9x`, `New-${records.tag}-9x`);
  const refusal = await user.alert('current password');
  const requests = t.sent(mark, 'PUT', '/api/auth/password');
  t.check(requests.length === 1 && requests[0].status === 400, `expected one refused request, found ${requests.map((request) => request.status).join(', ')}`);
  t.check((await user.screen()).dialog === 'Change password', 'the dialog should stay open after the refusal');
  await user.click('Cancel');
  await user.dialog(null);

  // Nothing changed: the same password still signs in, and this session still works.
  t.check(await canSignIn(apiBase, admin.email, admin.password), 'the administrator can no longer sign in with the password from before the check');
  await t.page('activity');
  t.check((await user.screen()).page === 'Activity log', 'the session should still work after the refused change');
  t.note(`wrong current password: one request, answered 400, and the dialog stays open with the server's message "${refusal}"; the administrator still signs in with the unchanged password and stays signed in here`);
}

// ---------------------------------------------------------------------------------------------
// Session expiry
// ---------------------------------------------------------------------------------------------

async function sessionFlow(t) {
  const { user, browser } = t;
  const key = 'novasys.admin.session';
  const signedOutWithNotice = async (what) => {
    await user.see('Your session has expired');
    const screen = await user.screen();
    const stored = await t.storedSession();
    t.check(await browser.evaluate("Boolean(document.querySelector('.login')) && !document.querySelector('.shell')"), `${what}: the console is still on screen`);
    t.check(screen.dialogs === 0, `${what}: a dialog is still open over the sign-in page`);
    t.check(!stored.tab && !stored.device, `${what}: a session is still stored`);
  };
  t.expectProblem(/status of 401/);

  // 1. The stored token is removed and a request is triggered (the bell loads the notifications).
  await t.page('assignments');
  await user.click('Audit trail');
  await user.settled();
  const address = (await user.screen()).address;
  await browser.evaluate(`sessionStorage.removeItem('${key}')`);
  await user.click({ css: 'button.bell' });
  await signedOutWithNotice('token removed, then a request');
  await t.signIn();
  let screen = await user.screen();
  t.check(screen.address === address, `after signing in again the address is ${screen.address}, expected ${address}`);
  t.check(await browser.evaluate("document.querySelector('[role=\"tab\"][aria-selected=\"true\"]')?.textContent === 'Audit trail'"), 'the Audit trail tab should be open again');
  t.note(`token removed from sessionStorage, then the bell pressed: the request is answered 401, the drawer closes, the sign-in page shows "Your session has expired"; signing in returns to ${address}`);

  // 2. The server refuses the token (what an expired token looks like): the token is damaged.
  await t.page('payments');
  await browser.evaluate(`(() => {
    const stored = JSON.parse(sessionStorage.getItem('${key}'));
    stored.token = stored.token.slice(0, -6) + (stored.token.endsWith('AAAAAA') ? 'BBBBBB' : 'AAAAAA');
    sessionStorage.setItem('${key}', JSON.stringify(stored));
    return true;
  })()`);
  await user.click('Driver settlements');
  await signedOutWithNotice('token refused by the server');
  await t.signIn();
  screen = await user.screen();
  t.check(screen.address === '#/payments?tab=settlements', `after signing in again the address is ${screen.address}, expected #/payments?tab=settlements`);
  t.note('token damaged so that the server refuses it, then a tab opened: same notice, and signing in returns to #/payments?tab=settlements');

  // 3. The stored token is removed and the administrator goes to another page.
  await t.page('students');
  await browser.evaluate(`sessionStorage.removeItem('${key}')`);
  await user.click({ css: '#sidebar a[href="#/drivers"]' });
  await signedOutWithNotice('token removed, then another page');
  await t.signIn();
  screen = await user.screen();
  t.check(screen.address === '#/drivers', `after signing in again the address is ${screen.address}, expected #/drivers`);
  t.note('token removed, then a sidebar link pressed: same notice, and signing in opens the page that was asked for (#/drivers)');
}

// ---------------------------------------------------------------------------------------------
// Keyboard
// ---------------------------------------------------------------------------------------------

/** Presses Tab and then Shift+Tab more often than the dialog has controls; the focus must stay inside. */
async function tabStaysInside(t, what, presses = 12) {
  const { user, browser } = t;
  const stops = new Set();
  for (const shift of [false, true]) {
    for (let press = 1; press <= presses; press += 1) {
      await browser.press('Tab', { shift });
      const { focus } = await user.screen();
      t.check(Boolean(focus?.inDialog), `${what}: after ${press} x ${shift ? 'Shift+Tab' : 'Tab'} the focus is on ${focus ? `${focus.tag} "${focus.name}"` : 'nothing'}, outside the dialog`);
      stops.add(`${focus.tag} ${focus.name}`);
    }
  }
  return stops.size;
}

async function focusIs(t, what, tag, name) {
  const { focus } = await t.user.screen();
  t.check(focus?.tag === tag && focus.name === name, `${what}: the focus is on ${focus ? `${focus.tag} "${focus.name}"` : 'nothing'}, expected ${tag} "${name}"`);
}

async function keyboardFlow(t) {
  const { user, browser, records } = t;
  const driver = await records.driver();

  // 1. A dialog opened from a button of the page.
  await t.page('payments');
  await user.focus('Generate invoices');
  await browser.press('Enter');
  await user.dialog('Generate invoices');
  await focusIs(t, 'Generate invoices dialog', 'input', 'month');
  let stops = await tabStaysInside(t, 'Generate invoices dialog');
  await browser.press('Escape');
  await user.dialog(null);
  await focusIs(t, 'after Escape', 'button', 'Generate invoices');
  t.note(`dialog from a page button (Payments > Generate invoices, opened with Enter): focus starts in the Month field, 12 x Tab and 12 x Shift+Tab stay inside (${stops} stops), Escape closes it and the focus is back on "Generate invoices"`);

  // 2. A dialog opened from the account menu, whose item disappears when the menu closes.
  await user.focus({ css: '.account__button' });
  await browser.press('Enter');
  await user.focus('Change password');
  await browser.press('Enter');
  await user.dialog('Change password');
  await focusIs(t, 'Change password dialog', 'input', 'currentPassword');
  stops = await tabStaysInside(t, 'Change password dialog');
  await browser.press('Escape');
  await user.dialog(null);
  const afterMenu = (await user.screen()).focus;
  t.check(afterMenu?.tag === 'button' && afterMenu.name.includes('Administrator'), `after closing the Change password dialog the focus is on ${afterMenu ? `${afterMenu.tag} "${afterMenu.name}"` : 'nothing'}, expected the account button`);
  t.note(`dialog from the account menu (Change password): focus starts in "Current password", Tab stays inside (${stops} stops), Escape closes it and the focus returns to the account button, the visible control that led to it`);

  // 3. A drawer opened from a table row, and a dialog on top of it.
  await t.page('drivers');
  await user.fill('Search drivers', driver.fullName);
  await user.focus(`Open ${driver.fullName}`);
  await browser.press('Enter');
  await user.dialog('Driver');
  await user.settled();
  t.check(Boolean((await user.screen()).focus?.inDialog), 'the focus should be inside the driver drawer when it opens');
  stops = await tabStaysInside(t, 'Driver drawer', 16);
  await user.focus('Suspend driver');
  await browser.press('Enter');
  await user.dialog(`Suspend ${driver.fullName}?`);
  await focusIs(t, 'Suspend dialog', 'textarea', 'reason');
  await tabStaysInside(t, 'Suspend dialog over the drawer', 8);
  await browser.press('Escape');
  await user.dialog('Driver');
  await focusIs(t, 'after closing the Suspend dialog', 'button', 'Suspend driver');
  await browser.press('Escape');
  await user.dialog(null);
  await focusIs(t, 'after closing the drawer', 'tr', `Open ${driver.fullName}`);
  t.note(`drawer from a table row (Enter on the driver's row) with the Suspend dialog on top: Tab stays inside each (${stops} stops in the drawer); the first Escape closes only the dialog and the focus returns to "Suspend driver", the second closes the drawer and the focus returns to the row; nothing was sent`);

  // 4. The notifications drawer.
  await user.focus({ css: 'button.bell' });
  await browser.press('Enter');
  await user.dialog('Notifications');
  await user.settled();
  await tabStaysInside(t, 'Notifications drawer', 8);
  await browser.press('Escape');
  await user.dialog(null);
  const afterBell = (await user.screen()).focus;
  t.check(afterBell?.tag === 'button' && afterBell.name.startsWith('Notifications'), `after closing the notifications the focus is on ${afterBell ? `${afterBell.tag} "${afterBell.name}"` : 'nothing'}, expected the bell`);
  t.note('notifications drawer (Enter on the bell): Tab stays inside, Escape closes it and the focus returns to the bell');
}

// ---------------------------------------------------------------------------------------------
// Layout: no word is broken in the middle, nothing spills out of the window
// ---------------------------------------------------------------------------------------------

/** Runs in the page. Finds words drawn on more than one line, and content wider than the window. */
function layoutProblems() {
  const visible = (element) => {
    const box = element.getBoundingClientRect();
    return box.width > 0 && box.height > 0;
  };
  const range = document.createRange();
  const brokenInTables = [];
  const brokenElsewhere = [];
  const roots = [document.getElementById('app'), ...document.querySelectorAll('[role="dialog"]')].filter(Boolean);
  for (const root of roots) {
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      const parent = node.parentElement;
      if (!parent || !visible(parent) || parent.closest('.visually-hidden, .leaflet-container')) {
        continue;
      }
      // A word: letters and digits in a row. A line may end between words and after a hyphen.
      for (const word of node.textContent.matchAll(/[\p{L}\p{N}]{2,}/gu)) {
        range.setStart(node, word.index);
        range.setEnd(node, word.index + word[0].length);
        const tops = Array.from(range.getClientRects()).filter((rect) => rect.width > 0).map((rect) => rect.top);
        if (tops.length > 1 && Math.max(...tops) - Math.min(...tops) > 4) {
          (parent.closest('table') ? brokenInTables : brokenElsewhere).push(word[0]);
        }
      }
    }
  }
  const page = document.documentElement;
  const tables = Array.from(document.querySelectorAll('.table-wrap')).filter(visible);
  const scrolling = tables.filter((wrap) => wrap.scrollWidth > wrap.clientWidth + 1);
  return {
    overflow: Math.max(0, page.scrollWidth - page.clientWidth),
    brokenInTables,
    brokenElsewhere,
    tables: tables.length,
    scrolling: scrolling.length,
    scrollingWithoutKeyboard: scrolling.filter((wrap) => wrap.tabIndex !== 0 || wrap.getAttribute('role') !== 'region').length,
  };
}

async function layoutFlow(t) {
  const { user, browser, records, site } = t;
  const driver = await records.driver();
  const parent = await records.parent();
  const child = await records.child('a');
  const ticket = await records.ticket();
  const addresses = [
    'overview', 'live', 'live?tab=today', 'live?tab=history', 'students', 'parents', 'drivers', 'verification', 'routes', 'routes?tab=schools',
    'assignments', 'assignments?tab=audit', 'payments', 'payments?tab=transactions', 'payments?tab=settlements', 'support', 'support?tab=ratings',
    'reports', 'notify', 'activity',
    // Drawers and the detail pane, opened by their address.
    `drivers/${driver.id}`, `students/${child.id}`, `parents/${parent.id}`, `support/${ticket.ref}`, `verification/${driver.id}`,
  ];
  const reportTypes = ['ATTENDANCE', 'PAYMENTS', 'DRIVERS', 'STUDENTS', 'INCIDENTS'];

  for (const width of [820, 1280, 1366]) {
    await browser.setSize(width, 900);
    const found = [];
    let tables = 0;
    let scrolling = 0;
    const inspect = async (where) => {
      await user.settled();
      await browser.sleep(150);
      const result = await browser.evaluate(`(${layoutProblems})()`);
      tables += result.tables;
      scrolling += result.scrolling;
      if (result.overflow > 0) {
        found.push(`${where}: the page is ${result.overflow} px wider than the window`);
      }
      if (result.brokenInTables.length > 0) {
        found.push(`${where}: words broken inside a table: ${[...new Set(result.brokenInTables)].slice(0, 6).join(', ')}`);
      }
      if (result.brokenElsewhere.length > 0) {
        found.push(`${where}: words broken outside tables: ${[...new Set(result.brokenElsewhere)].slice(0, 6).join(', ')}`);
      }
      if (result.scrollingWithoutKeyboard > 0) {
        found.push(`${where}: a table scrolls sideways but cannot be reached with the keyboard`);
      }
    };

    // The menu button belongs to tablet width; beside a docked sidebar it would open nothing.
    await browser.goto(`${site}#/overview`, 250);
    await user.settled();
    const menuButtonShown = await user.has('Open menu');
    if (menuButtonShown !== width <= 1024) {
      found.push(width <= 1024 ? 'the menu button is missing although the sidebar is hidden' : 'the menu button is shown although the sidebar is docked, where it opens nothing');
    }

    for (const address of addresses) {
      await browser.goto(`${site}#/${address}`, 250);
      await inspect(`#/${address}`);
      if (address === 'reports') {
        for (const type of reportTypes) {
          await user.click({ css: `label.choice:has(input[value="${type}"])` });
          await inspect(`#/reports (${type})`);
        }
      }
    }
    t.check(found.length === 0, `at ${width} px: ${found.join('; ')}`);
    t.note(`${width} px wide: ${addresses.length + reportTypes.length} views (every page and tab, six report types, four drawers) with ${tables} tables: no word is broken across lines, in a table or elsewhere; no page is wider than the window; ${scrolling} tables scroll sideways inside their card and those can be reached with Tab; the menu button is ${width <= 1024 ? 'shown (the sidebar is behind it)' : 'not shown (the sidebar is docked)'}`);
  }
  await browser.setSize(DESKTOP.width, DESKTOP.height);
  await browser.goto(`${site}#/overview`, 250);
  await user.settled();
}

// ---------------------------------------------------------------------------------------------
// Tidy up: the records of the run are left where nobody is offered them
// ---------------------------------------------------------------------------------------------

async function tidyFlow(t) {
  const { user, browser, admin, records, apiBase } = t;
  const done = [];

  // A trip of the check's driver that is still on the road (the running-trip flow stopped half
  // way) is ended as the driver would end it, so that nothing of the check stays on the live map.
  if (records.runningTrip) {
    if (await records.runningTrip.abandon()) {
      done.push('the trip the check had started was ended through the API (children still waiting marked as not present, children on board as dropped off)');
    }
    records.runningTrip = null;
  }

  // End the assignments that are still active (the two children seated for the route flow).
  for (const letter of ['a', 'b', 'c']) {
    if (!records.has(`child-${letter}`)) {
      continue;
    }
    const child = await records.child(letter);
    if (!(await admin.get(`/api/admin/students/${child.id}`)).assignment) {
      continue;
    }
    await openFromList(t, 'students', 'Search students', child.fullName, 'Student');
    await user.click('End assignment');
    await user.dialog(`End ${child.fullName}'s assignment?`);
    await user.fill('Reason', TEST_ACCOUNT_REASON);
    await user.click('End assignment');
    await t.toast(`${child.fullName}'s assignment has ended.`);
    await browser.press('Escape');
    await user.dialog(null);
    t.check(!(await admin.get(`/api/admin/students/${child.id}`)).assignment, `API: ${child.fullName} still has an assignment`);
    done.push(`assignment of ${child.fullName} ended`);
  }

  // Reject the check's drivers who are still waiting in the verification queue, so the queue
  // holds real applicants only: the drivers of this run when the Verification flow was left out
  // or did not pass, and those an earlier run left there. They are told apart from real drivers
  // by the name and the e-mail address only this check gives.
  const isCheckDriver = (candidate) => /^Check (Driver|Relief) /.test(candidate.fullName ?? '') && /^check\.(driver|relief)\.[a-z0-9]+@novasys\.test$/.test(candidate.email ?? '');
  for (const driver of (await admin.get('/api/admin/drivers', { status: 'UNDER_REVIEW' })).filter(isCheckDriver)) {
    const inQueue = { css: `a.queue__item[href="#/verification/${driver.id}"]` };
    await t.page('verification');
    await user.click(inQueue);
    await user.see(driver.email, { within: '.split__detail' });
    await user.click('Reject driver');
    await user.dialog(`Reject ${driver.fullName}?`);
    await confirmWithReason(t, { confirm: 'Reject driver', field: 'Reason for the rejection', reason: TEST_ACCOUNT_REASON, requestPart: '/reject' });
    await t.toast(`${driver.fullName} is rejected and has been sent the reason.`);
    await user.dialog(null);
    await user.waitFor(async () => !(await user.has(inQueue)), `${driver.fullName} to leave the "Under review" queue`);
    const state = (await admin.get(`/api/admin/drivers/${driver.id}`)).driver;
    t.check(state.verificationStatus === 'REJECTED' && state.reviewNote === TEST_ACCOUNT_REASON, `API: ${driver.fullName} is ${state.verificationStatus} with the note "${state.reviewNote ?? ''}"`);
    done.push(`${driver.fullName} rejected on the Verification page (an empty reason is blocked; with one the driver leaves the queue; API: REJECTED with the reason)`);
  }

  // Settle what is still shown as owed to a driver of the check: a settlement that stayed
  // "Scheduled" because the Payments flow, of this run or an earlier one, stopped before
  // "Mark as paid". Nothing is owed to a demo driver here, so only these are touched.
  const checkDriverIds = new Set((await admin.get('/api/admin/drivers')).filter(isCheckDriver).map((driver) => driver.id));
  const owedToCheck = (await admin.get('/api/admin/payouts')).filter((payout) => payout.status === 'SCHEDULED' && checkDriverIds.has(payout.driverId));
  for (const payout of owedToCheck) {
    const markPaid = { name: `settlement of ${payout.driverName} as paid`, contains: true };
    await t.page('payments');
    await user.click('Driver settlements');
    await user.settled();
    await t.pageTo(markPaid);
    await user.click(markPaid);
    await user.dialog(`Mark the settlement of ${payout.driverName} as paid?`);
    await user.click('Mark as paid');
    await t.toast(`Settlement of ${payout.driverName} marked as paid`);
    await user.dialog(null);
    const state = (await admin.get('/api/admin/payouts')).find((candidate) => candidate.id === payout.id);
    t.check(state?.status === 'PAID', `API: the settlement of ${payout.driverName} is ${state?.status ?? 'gone'}`);
    done.push(`settlement of ${payout.driverName} for ${payout.payoutMonth} marked as paid (${state.reference})`);
  }

  // Suspend the two drivers, so they are not offered to parents or in the Reassign dialog.
  for (const key of ['driver', 'relief']) {
    if (!records.has(key)) {
      continue;
    }
    const driver = await records[key]();
    if ((await admin.get(`/api/admin/drivers/${driver.id}`)).driver.suspended) {
      continue;
    }
    await openFromList(t, 'drivers', 'Search drivers', driver.fullName, 'Driver');
    await user.click('Suspend driver');
    await user.dialog(`Suspend ${driver.fullName}?`);
    await user.fill('Reason for the suspension', TEST_ACCOUNT_REASON);
    await user.click('Suspend driver');
    await t.toast(`${driver.fullName} is suspended.`);
    await browser.press('Escape');
    await user.dialog(null);
    t.check((await admin.get(`/api/admin/drivers/${driver.id}`)).driver.suspended === true, `API: ${driver.fullName} is not suspended`);
    done.push(`${driver.fullName} suspended`);
  }

  // Disable the parent account (and try Enable on the way). This part is done at tablet width,
  // where the sidebar is opened with the menu button and a drawer leaves little room beside it.
  if (records.has('parent')) {
    await browser.setSize(TABLET.width, TABLET.height);
    const parent = await records.parent();
    const status = async () => (await admin.get(`/api/admin/parents/${parent.id}`)).parent.status;
    const setStatus = async (action, expected) => {
      await user.click(`${action} account`);
      await user.dialog(`${action} ${parent.fullName}'s account?`);
      await user.click(`${action} account`);
      await t.toast(`${parent.fullName}'s account is ${action.toLowerCase()}d.`);
      await user.dialog('Parent');
      t.check((await status()) === expected, `API: the parent account is ${await status()}, expected ${expected}`);
    };
    await openFromList(t, 'parents', 'Search parents', parent.fullName, 'Parent');
    await setStatus('Disable', 'DISABLED');
    t.check(!(await canSignIn(apiBase, parent.phone, records.password)), 'the disabled parent can still sign in');
    await setStatus('Enable', 'ACTIVE');
    await setStatus('Disable', 'DISABLED');
    await browser.press('Escape');
    await user.dialog(null);
    await browser.setSize(DESKTOP.width, DESKTOP.height);
    done.push(`account of ${parent.fullName} disabled (at ${TABLET.width} px wide, with the sidebar opened from the menu button: Disable, Enable and Disable again all confirmed by the API; while disabled its sign-in is refused)`);
  }

  if (done.length > 0) {
    records.left.push(`State after tidying: ${done.join('; ')}`);
  }
  t.note(done.length > 0 ? `through the console: ${done.join('; ')}` : 'nothing to tidy: this run created no people and no earlier run left a driver to reject or a settlement to pay');
}

// ---------------------------------------------------------------------------------------------

/**
 * The flows in the order they run. `needs` names flows whose result a flow builds on (a driver
 * must be approved before a student can be assigned to them). `signedOut` flows start on the
 * sign-in page; every other flow starts signed in.
 */
export const flows = [
  { id: 'signin', title: 'Sign in', signedOut: true, run: signInFlow },
  { id: 'bell', title: 'Notification links', run: bellFlow },
  { id: 'verification', title: 'Verification', run: verificationFlow },
  { id: 'drivers', title: 'Drivers', needs: ['verification'], run: driversFlow },
  { id: 'students', title: 'Students and assignments', needs: ['verification'], run: studentsFlow },
  { id: 'schools', title: 'Schools', run: schoolsFlow },
  { id: 'routes', title: 'Routes', needs: ['verification'], run: routesFlow },
  { id: 'livetrip', title: 'A running trip', needs: ['routes'], run: liveTripFlow },
  { id: 'support', title: 'Support desk', run: supportFlow },
  { id: 'payments', title: 'Payments', needs: ['routes'], run: paymentsFlow },
  { id: 'reports', title: 'Reports', run: reportsFlow },
  { id: 'notify', title: 'Send notification', run: notifyFlow },
  { id: 'password', title: 'Change password dialog', run: passwordFlow },
  { id: 'session', title: 'Session expiry', run: sessionFlow },
  { id: 'keyboard', title: 'Keyboard', run: keyboardFlow },
  { id: 'layout', title: 'Layout at 820, 1280 and 1366 px', run: layoutFlow },
  { id: 'tidy', title: 'Tidy up', run: tidyFlow },
];
