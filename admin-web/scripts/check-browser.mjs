// npm run check:browser
//
// Opens the built console (dist/) in headless Microsoft Edge and uses it the way an administrator
// does, by clicking and typing, against the real backend. After each action it asks the API
// whether the action really happened. The flows themselves are in check-flows.mjs.
//
//   npm run build
//   npm run check:browser                              every flow
//   npm run check:browser -- --list                    the names of the flows
//   npm run check:browser -- --only=reports,keyboard   some flows (and the flows they need)
//   npm run check:browser -- --skip=schools,notify     every flow but these
//
// What it changes on the server, and what it never does:
//   - It works on people it registers itself (two drivers, a parent, three children, a ticket).
//     The demo drivers, parents and students are never opened for a change.
//   - Its own driver drives today's morning trip of its own two children, as the driver app
//     would: start, positions along the planned road, boarding, drop-off at school, end. The
//     trip is always ended, also when the flow fails, so no trip of the check stays on the road.
//     Its parent pays the month's invoice in the demo checkout: once with the test card that is
//     declined (ending 0002) and once with the one that is approved (ending 4242).
//   - The administrator account is only used in the browser, and by this script to read (GET).
//     Its password is never changed: the change-password dialog is only tried with a wrong
//     current password, which the server refuses.
//   - Four actions reach beyond the check's own records, because that is what they are for:
//     "Generate invoices" and "Generate settlements" for the current month, the notification
//     sent to every driver (skip it with --skip=notify), and one school. The API has no way to
//     delete a school, so only the first run adds one; later runs fill in the Add form without
//     saving it and edit that same school.
//   - It ends by tidying up: the children's assignments are ended, the two drivers suspended and
//     the parent account disabled, so the records it leaves are not offered to anybody. A driver
//     of the check who is still waiting for verification (the Verification flow was left out or
//     did not pass, in this run or an earlier one) is rejected, so the queue stays clean, and a
//     settlement of a driver of the check that stayed "Scheduled" is marked as paid.
//   - Messages about what other people do on the server can appear at any moment. When one lies
//     over a control, the check closes it first, as a person would, and says so in its result.
//
// Edge runs headless, listens for the debugger on 127.0.0.1 only and uses a temporary profile
// that is deleted afterwards (see browser.mjs). Nothing has to be installed.
//
// Pictures: the Routes page, the running trip and its trip record are saved as PNG files in
// check-screenshots/ (replaced by every run), so a person can look at what the check saw.
//
// The exit code is 0 when every flow passed, 1 when one failed, 2 when the check could not start.

import { existsSync } from 'node:fs';
import { mkdir, mkdtemp, readdir, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { createUser, launch, serveStatic } from './browser.mjs';
import { BackendProblem, addChild, canSignIn, createDriver, createParent, signInToRead } from './check-backend.mjs';
import { flows } from './check-flows.mjs';

const projectDir = fileURLToPath(new URL('..', import.meta.url));
const WINDOW = { width: 1280, height: 860 };

/** Vite reads .env.local and .env; plain Node does not, so load them here (real environment variables win). */
function loadEnvFiles() {
  for (const name of ['.env.local', '.env']) {
    try {
      process.loadEnvFile(`${projectDir}${name}`);
    } catch {
      // The file is optional.
    }
  }
}

function readOptions(args) {
  const options = { list: false, only: null, skip: [] };
  const names = (text) => text.split(',').map((name) => name.trim()).filter(Boolean);
  for (const arg of args) {
    if (arg === '--list') {
      options.list = true;
    } else if (arg.startsWith('--only=')) {
      options.only = names(arg.slice('--only='.length));
    } else if (arg.startsWith('--skip=')) {
      options.skip = names(arg.slice('--skip='.length));
    } else {
      throw new Error(`Unknown option "${arg}". Use --list, --only=name,name or --skip=name,name.`);
    }
  }
  const known = new Set(flows.map((flow) => flow.id));
  const unknown = [...(options.only ?? []), ...options.skip].filter((name) => !known.has(name));
  if (unknown.length > 0) {
    throw new Error(`There is no flow called ${unknown.join(', ')}. The flows are: ${[...known].join(', ')}.`);
  }
  return options;
}

/**
 * The flows to run, in their fixed order: the chosen ones and the flows those need. The tidy-up
 * always runs last (it does nothing when the run registered nobody), unless it is skipped by name.
 */
function chooseFlows(options) {
  const wanted = new Set([...(options.only ?? flows.map((flow) => flow.id)), 'tidy']);
  options.skip.forEach((name) => wanted.delete(name));
  for (let grown = true; grown; ) {
    grown = false;
    for (const flow of flows.filter((candidate) => wanted.has(candidate.id))) {
      for (const needed of flow.needs ?? []) {
        if (!wanted.has(needed) && !options.skip.includes(needed)) {
          wanted.add(needed);
          grown = true;
        }
      }
    }
  }
  return flows.filter((flow) => wanted.has(flow.id));
}

/** Today's date and month in Colombo, where the server keeps its calendar: "2026-11-25" and "2026-11". */
function colomboToday() {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Colombo', year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date());
}

/**
 * The records of this run. Each one is created the first time a flow asks for it, so a run of
 * `--only=reports` registers nobody. `left` lists what the run leaves on the server.
 */
function createRecords({ apiBase, admin, tag }) {
  const made = new Map();
  const once = (key, create) => {
    if (!made.has(key)) {
      made.set(key, create());
    }
    return made.get(key);
  };
  const seconds = String(Math.floor(Date.now() / 1000) % 1_000_000).padStart(6, '0');
  const phone = (index) => `+9479${seconds}${index}`;
  const password = `Check-${tag}-1a`;
  const mail = (who) => `check.${who}.${tag.toLowerCase()}@novasys.test`;
  const round = (value) => Math.round(value * 1e6) / 1e6;

  const records = {
    tag,
    password,
    left: [],
    /** The trip the check's driver is driving right now (see driverTrip), so that the tidy-up can end it. */
    runningTrip: null,
    has: (key) => made.has(key),

    /** A school that already exists; the check's people use it and never change it. */
    school: () =>
      once('school', async () => {
        const school = (await admin.get('/api/schools')).find((candidate) => !candidate.name.startsWith('Check School'));
        if (!school) {
          throw new Error('The server has no school the check could use');
        }
        return school;
      }),

    /**
     * A point near that school, moved north and east by fractions of a degree. The homes of the
     * check lie east of the school: the schools of Colombo stand near the coast, and a home in
     * the sea has no road to it.
     */
    async near(north, east) {
      const school = await records.school();
      return { latitude: round(school.latitude + north), longitude: round(school.longitude + east) };
    },

    driver: () => once('driver', () => newDriver('driver', `Check Driver ${tag}`, phone(0), `CHK-${tag}`, [-0.012, 0.022])),
    relief: () => once('relief', () => newDriver('relief', `Check Relief ${tag}`, phone(1), `CHR-${tag}`, [0.018, 0.02])),

    parent: () =>
      once('parent', async () => {
        const parent = await createParent(apiBase, { fullName: `Check Parent ${tag}`, phone: phone(2), email: mail('parent'), password });
        records.left.push(`Parent account "${parent.fullName}" (${parent.phone}, ${parent.email}, parent id ${parent.id})`);
        return parent;
      }),

    /** letter: 'a' (assigned by the administrator), 'b' and 'c' (seated by a request, for the route). */
    child: (letter) =>
      once(`child-${letter}`, async () => {
        const parent = await records.parent();
        const offsets = { a: [0.01, 0.004], b: [-0.008, 0.011], c: [0.006, 0.019] };
        const fullName = `Check Child ${letter.toUpperCase()} ${tag}`;
        const child = await addChild(parent, { fullName, school: await records.school(), ...(await records.near(...offsets[letter])), pickupAddress: `${10 + letter.charCodeAt(0)} Check Road, Colombo 05` });
        records.left.push(`Student "${child.fullName}" (student id ${child.id}) of that parent`);
        return child;
      }),

    /** A complaint from the parent. Its text contains markup, which the console must show as text. */
    ticket: () =>
      once('ticket', async () => {
        const parent = await records.parent();
        const ticket = await parent.post('/api/support/tickets', {
          kind: 'COMPLAINT',
          category: 'Punctuality',
          subject: `Check ticket ${tag}: the van was <b>late</b> twice`,
          message: `The van came twenty minutes late on Monday and on Tuesday. <img src=x onerror="window.checkMarkupRan = 1"><script>window.checkMarkupRan = 1</script> Opened by npm run check:browser.`,
        });
        records.left.push(`Support ticket ${ticket.ref} from that parent`);
        return ticket;
      }),
  };

  async function newDriver(key, fullName, number, plate, [north, east]) {
    const driver = await createDriver(apiBase, { fullName, phone: number, email: mail(key), password, plate, school: await records.school(), home: await records.near(north, east) });
    records.left.push(`Driver account "${driver.fullName}" (${driver.phone}, ${driver.email}, driver id ${driver.id}) with vehicle ${driver.plate} and ${driver.documents.length} uploaded documents`);
    return driver;
  }

  return records;
}

/**
 * Runs in the page. The controls that lie (even partly) under a toast message: the buttons, links
 * and fields of the dialog or drawer on top, or, when none is open, the controls of the top bar
 * and the links of the sidebar.
 */
function controlsUnderMessages() {
  const dialog = Array.from(document.querySelectorAll('[role="dialog"]')).at(-1);
  const controls = dialog
    ? dialog.querySelectorAll('button, a[href], input, select, textarea')
    : document.querySelectorAll('.topbar button, #sidebar a[href]');
  const toasts = Array.from(document.querySelectorAll('.toast'), (toast) => toast.getBoundingClientRect());
  const overlaps = (a, b) => a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;
  return Array.from(controls)
    .filter((control) => {
      const box = control.getBoundingClientRect();
      const shown = box.width > 0 && box.height > 0 && getComputedStyle(control).visibility !== 'hidden';
      return shown && toasts.some((toast) => overlaps(box, toast));
    })
    .map((control) => `"${(control.getAttribute('aria-label') ?? control.textContent ?? '').replace(/\s+/g, ' ').trim() || control.name || control.tagName.toLowerCase()}"`);
}

/**
 * What every flow is given: the browser, the user (see browser.mjs), the administrator's reader,
 * the records, and a few actions that many flows share.
 */
function createTools({ site, apiBase, browser, user, admin, records, picturesDir, pictures }) {
  const sessionKey = 'novasys.admin.session';
  const onSignInPage = () => browser.evaluate("Boolean(document.querySelector('.login'))");
  const inConsole = () => browser.evaluate("Boolean(document.querySelector('.shell'))");

  const tools = {
    site,
    apiBase,
    browser,
    user,
    admin,
    records,
    today: colomboToday(),
    month: colomboToday().slice(0, 7),

    /** Stops the flow with a message when the condition does not hold. */
    check(condition, message) {
      if (!condition) {
        throw new Error(message);
      }
    },

    /** Where the session is kept: { tab, device }. It looks at the storage, never at the token. */
    storedSession: () => browser.evaluate(`({ tab: sessionStorage.getItem('${sessionKey}') !== null, device: localStorage.getItem('${sessionKey}') !== null })`),

    /** Types the sign-in form and presses Sign in. What happens next is for the caller to check. */
    async submitSignIn({ email, password, remember = false }) {
      await user.fill('Email address', email);
      await user.fill('Password', password);
      if (remember) {
        await user.click({ css: 'label', name: 'Keep me signed in on this computer' });
      }
      await user.click('Sign in');
    },

    async signIn(options = {}) {
      await tools.submitSignIn({ email: admin.email, password: admin.password, ...options });
      await user.waitFor(inConsole, 'the console to open after signing in');
      await user.settled();
    },

    /** Signs out through the account menu when somebody is signed in. */
    async signOut() {
      if (await inConsole()) {
        await user.click({ css: '.account__button' });
        await user.click('Sign out');
      }
      await user.waitFor(onSignInPage, 'the sign-in page');
    },

    /** Makes sure the administrator is signed in and no dialog is open, whatever the last flow left. */
    async startSignedIn() {
      if ((await user.screen()).dialogs > 0) {
        await browser.reload();
      }
      if (await onSignInPage()) {
        await tools.signIn();
      }
      await user.waitFor(inConsole, 'the console');
    },

    /** Opens a page from the sidebar. At tablet width the sidebar is behind the menu button. */
    async page(name) {
      if (await user.has('Open menu')) {
        await user.click('Open menu');
      }
      await user.click({ css: `#sidebar a[href="#/${name}"]` });
      await user.settled();
    },

    /**
     * Waits for a toast and returns its text. While it is on screen, no control of the open dialog
     * or drawer (or of the top bar and sidebar when none is open) may lie under a message: what
     * does is kept in `covered`, and the flow fails at its end. The toasts are then closed, so
     * that a later message with the same words is not mistaken for this one.
     */
    async toast(text) {
      const shown = await user.toast(text);
      const under = await browser.evaluate(`(${controlsUnderMessages})()`);
      if (under.length > 0) {
        tools.covered.push(`${under.join(', ')} (under "${shown.replace(/Dismiss message$/, '').trim().slice(0, 60)}")`);
      }
      await browser.evaluate("document.querySelectorAll('.toast button[aria-label=\"Dismiss message\"]').forEach((button) => button.click())");
      return shown.replace(/Dismiss message$/, '').trim();
    },

    /** Controls that a message covered during the flow in progress. */
    covered: [],

    /**
     * Saves what the window shows as check-screenshots/<name>.png and returns the path. Messages
     * on screen are closed first. `height` makes the window that tall for the picture and shows
     * the page from its top, so that a long page fits on it; `ready` is awaited after the window
     * has its size (a map loads tiles). Afterwards the window is as it was.
     */
    async picture(name, { height = null, ready = null } = {}) {
      await mkdir(picturesDir, { recursive: true });
      const file = path.join(picturesDir, `${name}.png`);
      await browser.evaluate("document.querySelectorAll('.toast button[aria-label=\"Dismiss message\"]').forEach((button) => button.click())");
      let scrolled = 0;
      if (height) {
        scrolled = await browser.evaluate('window.scrollY');
        await browser.setSize(WINDOW.width, height);
        await browser.evaluate('window.scrollTo(0, 0)');
      }
      await browser.sleep(400);
      await ready?.();
      await browser.screenshot(file);
      if (height) {
        await browser.setSize(WINDOW.width, WINDOW.height);
        await browser.evaluate(`window.scrollTo(0, ${Number(scrolled) || 0})`);
        await browser.sleep(400);
      }
      if (!pictures.includes(file)) {
        pictures.push(file);
      }
      return file;
    },

    /** A place in the list of requests the page has sent; pass it to sent(). */
    mark: () => browser.requests.length,

    /** The requests the page sent since the mark with this method and this text in the address. */
    sent: (mark, method, addressPart) => browser.requests.slice(mark).filter((request) => request.method === method && request.url.includes(addressPart)),

    /** Turns the pages of a table until the control is on screen. */
    async pageTo(target) {
      for (let turned = 0; !(await user.has(target)); turned += 1) {
        if (turned > 40 || !(await user.has('Next')) || (await user.isDisabled('Next'))) {
          throw new Error(`${JSON.stringify(target)} is on no page of the table`);
        }
        await user.click('Next');
      }
    },

    /** Asks until the answer is truthy: for things the server finishes a moment after the page moved on. */
    async eventually(ask, what, timeout = 5000) {
      const deadline = Date.now() + timeout;
      for (;;) {
        const answer = await ask();
        if (answer) {
          return answer;
        }
        if (Date.now() > deadline) {
          throw new Error(`The API did not confirm ${what}`);
        }
        await browser.sleep(250);
      }
    },
  };
  return tools;
}

/** Runs one flow and returns { status, notes, seconds }. */
async function runFlow(flow, tools, shotsDir) {
  const { browser, user } = tools;
  const notes = [];
  const expected = [];
  const startedAt = Date.now();
  const seconds = () => Math.round((Date.now() - startedAt) / 100) / 10;
  browser.problems.length = 0;
  tools.covered.length = 0;
  user.messagesInTheWay.length = 0;
  // Messages about what other people are doing on the server can arrive at any moment. When one
  // lay over a control the flow wanted, the user closed it first; the result says so.
  const noteMessagesInTheWay = () => {
    for (const { text, over } of user.messagesInTheWay) {
      notes.push(`a message lay over ${over} and was closed first, as a person would: "${text.slice(0, 80)}"`);
    }
  };

  try {
    await browser.setSize(WINDOW.width, WINDOW.height);
    if (flow.signedOut) {
      await tools.signOut();
    } else {
      await tools.startSignedIn();
    }
    await flow.run({
      ...tools,
      note: (text) => notes.push(text),
      // An error the flow causes on purpose (a refused sign-in is reported by the browser as a failed request).
      expectProblem: (pattern) => expected.push(pattern),
    });

    const unexpected = browser.problems.filter((problem) => !expected.some((pattern) => pattern.test(problem)));
    if (unexpected.length > 0) {
      throw new Error(`the browser reported: ${[...new Set(unexpected)].join(' | ')}`);
    }
    if (await browser.evaluate("typeof window.checkMarkupRan !== 'undefined'")) {
      throw new Error('markup typed by a parent was run as code by the page');
    }
    if (tools.covered.length > 0) {
      throw new Error(`a message covered controls: ${[...new Set(tools.covered)].join('; ')}`);
    }
    noteMessagesInTheWay();
    return { status: 'PASS', notes, seconds: seconds() };
  } catch (error) {
    const message = error instanceof BackendProblem ? `setting up: ${error.message}` : String(error.message ?? error).split('\n')[0];
    noteMessagesInTheWay();
    notes.push(`FAILED: ${message}`);
    try {
      const shot = path.join(shotsDir, `${flow.id}.png`);
      await browser.screenshot(shot);
      notes.push(`screenshot: ${shot}`);
      // Start the next flow from a clean page: a reload closes every dialog and keeps the session.
      await browser.setSize(WINDOW.width, WINDOW.height);
      await browser.reload();
      await user.settled();
    } catch (recoveryError) {
      notes.push(`could not tidy the page afterwards: ${String(recoveryError.message).split('\n')[0]}`);
    }
    return { status: 'FAIL', notes, seconds: seconds() };
  }
}

function printResults(results) {
  const width = Math.max(...results.map((result) => result.flow.title.length)) + 2;
  console.log(`\n${'Flow'.padEnd(width)}Result   Seconds`);
  for (const { flow, status, notes, seconds } of results) {
    console.log(`${flow.title.padEnd(width)}${status.padEnd(9)}${seconds ?? ''}`);
    for (const note of notes) {
      console.log(`    - ${note}`);
    }
  }
}

async function main() {
  loadEnvFiles();
  const options = readOptions(process.argv.slice(2));
  if (options.list) {
    for (const flow of flows) {
      console.log(`${flow.id.padEnd(14)}${flow.title}${flow.needs ? `  (needs ${flow.needs.join(', ')})` : ''}`);
    }
    return 0;
  }

  const apiBase = (process.env.VITE_API_BASE_URL ?? 'http://localhost:8085').replace(/\/+$/, '');
  const email = process.env.NOVASYS_ADMIN_EMAIL ?? 'admin@novasys.lk';
  // The demo administrator of the development database (docs/CLIENT_GUIDE.md); never a real account's password.
  const password = process.env.NOVASYS_ADMIN_PASSWORD ?? 'Admin@123';

  console.log('NovaSys admin console: browser check');
  console.log(`Server:  ${apiBase}`);
  if (!existsSync(path.join(projectDir, 'dist', 'index.html'))) {
    console.log('\nThere is no build to check. Run "npm run build" first.');
    return 2;
  }

  // One sign-in attempt only: the server locks an account after repeated failures.
  let admin;
  try {
    admin = { ...(await signInToRead(apiBase, email, password)), email, password };
  } catch (error) {
    console.log(`\nCould not sign in as ${email}: ${error.message}`);
    console.log('Nothing was checked.');
    return 2;
  }
  if (admin.user.role !== 'ADMIN') {
    console.log(`\n${email} is not an administrator account. Nothing was checked.`);
    return 2;
  }
  admin.fullName = admin.user.fullName;
  console.log(`Account: ${admin.user.email ?? email} (${admin.user.role})`);

  const tag = Date.now().toString(36).slice(-5).toUpperCase();
  const records = createRecords({ apiBase, admin, tag });
  const chosen = chooseFlows(options);
  const shotsDir = await mkdtemp(path.join(tmpdir(), 'novasys-check-shots-'));
  // The backend accepts requests from http://localhost:<port>, so the page is opened by that name.
  const server = await serveStatic(path.join(projectDir, 'dist'));
  const site = `http://localhost:${server.address().port}/`;
  console.log(`Build:   dist/ served at ${site}`);
  console.log(`Run tag: ${tag} (in the name of every record this run creates)\n`);

  const results = [];
  const pictures = [];
  let browser = null;
  let profileRemoved = true;
  try {
    browser = await launch(WINDOW);
    const user = createUser(browser);
    const tools = createTools({ site, apiBase, browser, user, admin, records, picturesDir: path.join(projectDir, 'check-screenshots'), pictures });
    await browser.goto(site);
    await user.waitFor(() => browser.evaluate("Boolean(document.querySelector('.login, .shell'))"), 'the console to load');
    if (!browser.requests.some((request) => request.url.startsWith(`${apiBase}/api/`))) {
      console.log(`Warning: the build did not call ${apiBase}. It was built with another VITE_API_BASE_URL; build again.`);
    }

    const passed = new Set();
    for (const flow of chosen) {
      const missing = (flow.needs ?? []).filter((needed) => !passed.has(needed));
      if (missing.length > 0) {
        results.push({ flow, status: 'SKIPPED', notes: [`needs ${missing.join(', ')}, which did not pass`] });
        console.log(`SKIPPED  ${flow.title}`);
        continue;
      }
      const result = await runFlow(flow, tools, shotsDir);
      if (result.status === 'PASS') {
        passed.add(flow.id);
      }
      results.push({ flow, ...result });
      console.log(`${result.status.padEnd(9)}${flow.title} (${result.seconds} s)`);
    }
  } finally {
    profileRemoved = browser ? await browser.close() : true;
    server.closeAllConnections();
    await new Promise((resolve) => server.close(resolve));
    // A successful sign-in resets the server's count of failed attempts for the administrator,
    // which the sign-in flow raised by one on purpose. It also shows the password is unchanged.
    console.log(`\nAdministrator can still sign in with the same password: ${(await canSignIn(apiBase, email, password)) ? 'yes' : 'NO'}.`);
  }

  printResults(results);

  console.log('\nLeft on the server by this run:');
  for (const line of records.left.length > 0 ? records.left : ['nothing']) {
    console.log(`  - ${line}`);
  }
  if (['driver', 'relief', 'parent'].some((key) => records.has(key))) {
    console.log(`  The accounts of this run share the password ${records.password}`);
  }
  console.log(`\nEdge is closed; its temporary profile was ${profileRemoved ? 'deleted' : 'NOT deleted (remove the novasys-edge-* folder in the temp folder)'}.`);
  if (pictures.length > 0) {
    console.log('\nPictures of this run:');
    pictures.forEach((file) => console.log(`  - ${file}`));
  }
  // A flow that failed is photographed as well, in a folder of its own. Without one, that folder goes.
  if ((await readdir(shotsDir)).length === 0) {
    await rm(shotsDir, { recursive: true, force: true });
  } else {
    console.log(`Screenshots of the failed flows are in ${shotsDir}`);
  }

  const leftOut = flows.filter((flow) => !chosen.includes(flow));
  if (leftOut.length > 0) {
    console.log(`\nNot run, because of --only or --skip: ${leftOut.map((flow) => flow.title).join(', ')}.`);
  }
  const count = (status) => results.filter((result) => result.status === status).length;
  const ok = count('FAIL') === 0 && count('SKIPPED') === 0;
  console.log(`\nResult: ${ok ? 'PASS' : 'FAIL'}: ${count('PASS')} flows passed, ${count('FAIL')} failed, ${count('SKIPPED')} skipped${leftOut.length > 0 ? `, ${leftOut.length} not run` : ''}.`);
  return ok ? 0 : 1;
}

try {
  process.exitCode = await main();
} catch (error) {
  console.log(`\nThe check stopped: ${error.message}`);
  process.exitCode = 2;
}
