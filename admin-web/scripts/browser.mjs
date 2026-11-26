// A small driver for headless Microsoft Edge, used by `npm run check:browser`.
//
// It is a development tool and is not part of the console. Nothing has to be installed for it:
// Edge is part of Windows, and Node brings fetch and WebSocket. The script starts Edge and talks
// to it over the Chrome DevTools Protocol (https://chromedevtools.github.io/devtools-protocol/).
//
// Edge runs headless, accepts the debugger on 127.0.0.1 only, and uses a temporary profile folder
// that is deleted when the browser is closed.
//
// The file has three parts:
//   1. serveStatic()  serves the built site (dist/) on localhost
//   2. launch()       starts Edge and returns the low-level controls (navigate, mouse, keyboard)
//   3. createUser()   finds things the way a person does, by their visible name, and uses them

import { spawn } from 'node:child_process';
import { existsSync } from 'node:fs';
import { mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import path from 'node:path';

const EDGE_PATHS = [
  process.env.EDGE_PATH,
  'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe',
].filter(Boolean);

const CONTENT_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript',
  '.css': 'text/css',
  '.json': 'application/json',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.woff2': 'font/woff2',
};

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// ---------------------------------------------------------------------------------------------
// 1. A static file server for dist/
// ---------------------------------------------------------------------------------------------

/**
 * Serves the files of `dir` on 127.0.0.1. Port 0 lets the system choose a free port; read it
 * from `server.address().port`. Unknown paths answer with index.html, like a static web host.
 */
export function serveStatic(dir, port = 0) {
  const root = path.resolve(dir);
  const server = createServer(async (request, response) => {
    const urlPath = decodeURIComponent(new URL(request.url, 'http://localhost').pathname);
    const file = path.resolve(root, `.${urlPath === '/' ? '/index.html' : urlPath}`);
    if (file !== root && !file.startsWith(root + path.sep)) {
      response.writeHead(403).end();
      return;
    }
    try {
      const data = await readFile(file);
      response.writeHead(200, { 'Content-Type': CONTENT_TYPES[path.extname(file)] ?? 'application/octet-stream' }).end(data);
    } catch {
      try {
        response.writeHead(200, { 'Content-Type': CONTENT_TYPES['.html'] }).end(await readFile(path.join(root, 'index.html')));
      } catch {
        response.writeHead(404).end();
      }
    }
  });
  return new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(port, '127.0.0.1', () => resolve(server));
  });
}

// ---------------------------------------------------------------------------------------------
// 2. Edge and the DevTools Protocol
// ---------------------------------------------------------------------------------------------

/** Keys the checks press. `text` is what the key types, when it types something. */
const KEYS = {
  Tab: { key: 'Tab', code: 'Tab', keyCode: 9 },
  Enter: { key: 'Enter', code: 'Enter', keyCode: 13, text: '\r' },
  Escape: { key: 'Escape', code: 'Escape', keyCode: 27 },
  Space: { key: ' ', code: 'Space', keyCode: 32, text: ' ' },
  Delete: { key: 'Delete', code: 'Delete', keyCode: 46 },
  a: { key: 'a', code: 'KeyA', keyCode: 65 },
};
const SHIFT = 8;
const CONTROL = 2;

/** Edge writes the debugging port it chose into its profile folder; wait for that file. */
async function readDebugPort(profileDir) {
  for (let attempt = 0; attempt < 100; attempt += 1) {
    try {
      const [port] = (await readFile(path.join(profileDir, 'DevToolsActivePort'), 'utf8')).split('\n');
      if (Number(port) > 0) {
        return Number(port);
      }
    } catch {
      // Not written yet.
    }
    await sleep(150);
  }
  throw new Error('Edge did not start its debugging port within 15 seconds');
}

/**
 * Starts headless Edge with one empty tab and returns its controls. Call close() when finished.
 *
 * Returned object:
 *   goto(url)                 opens an address
 *   reload()                  loads the page again
 *   evaluate(expression)      runs JavaScript in the page and returns its (JSON) value
 *   click(x, y)               a real mouse click at a point of the window
 *   type(text)                types text into the focused field
 *   press(key, { shift, control })  presses a key from KEYS
 *   setSize(width, height)    changes the window size
 *   screenshot(file)          saves a PNG
 *   changeAnswers(urlPart, change)  changes the JSON of answers before the page reads them
 *   problems                  errors and exceptions the page reported to the console
 *   requests                  every request the page sent: { method, url, status, at }
 *   downloads                 every download the page started: { fileName, state, file }
 *   close()                   closes Edge and deletes its temporary profile
 */
export async function launch({ width = 1280, height = 860 } = {}) {
  const edge = EDGE_PATHS.find((candidate) => existsSync(candidate));
  if (!edge) {
    throw new Error(`Microsoft Edge was not found. Set EDGE_PATH to msedge.exe. Looked in: ${EDGE_PATHS.join('; ')}`);
  }
  const profileDir = await mkdtemp(path.join(tmpdir(), 'novasys-edge-'));
  const downloadDir = path.join(profileDir, 'check-downloads');
  await mkdir(downloadDir);

  const child = spawn(
    edge,
    [
      '--headless=new',
      '--remote-debugging-port=0', // 0: Edge picks a free port, so two runs cannot collide
      '--remote-debugging-address=127.0.0.1',
      `--user-data-dir=${profileDir}`,
      `--window-size=${width},${height}`,
      '--no-first-run',
      '--no-default-browser-check',
      '--disable-extensions',
      'about:blank',
    ],
    { stdio: 'ignore' },
  );
  const exited = new Promise((resolve) => child.once('exit', resolve));

  async function removeProfile() {
    for (let attempt = 0; attempt < 20; attempt += 1) {
      try {
        await rm(profileDir, { recursive: true, force: true });
        return true;
      } catch {
        await sleep(250); // Edge is still letting go of its files
      }
    }
    return false;
  }

  let socket;
  try {
    const debugPort = await readDebugPort(profileDir);
    const targets = await (await fetch(`http://127.0.0.1:${debugPort}/json/list`)).json();
    const page = targets.find((target) => target.type === 'page');
    socket = new WebSocket(page.webSocketDebuggerUrl);
    await new Promise((resolve, reject) => {
      socket.onopen = resolve;
      socket.onerror = () => reject(new Error('Could not connect to the Edge debugger'));
    });
  } catch (error) {
    child.kill();
    await exited;
    await removeProfile();
    throw error;
  }

  // ---- protocol: numbered commands with answers, and events

  let nextId = 1;
  const waiting = new Map(); // command id -> { resolve, reject }
  const problems = [];
  const requests = [];
  const requestsById = new Map();
  const downloads = [];

  function onEvent(method, params) {
    if (method === 'Runtime.exceptionThrown') {
      const details = params.exceptionDetails;
      problems.push(`exception: ${(details.exception?.description ?? details.text).split('\n')[0]}`);
    } else if (method === 'Runtime.consoleAPICalled' && params.type === 'error') {
      problems.push(`console.error: ${params.args.map((arg) => arg.value ?? arg.description ?? '').join(' ').slice(0, 300)}`);
    } else if (method === 'Log.entryAdded' && params.entry.level === 'error') {
      problems.push(`log: ${params.entry.text} ${params.entry.url ?? ''}`.trim());
    } else if (method === 'Network.requestWillBeSent') {
      const entry = { method: params.request.method, url: params.request.url, status: null, at: Date.now() };
      requestsById.set(params.requestId, entry);
      requests.push(entry);
    } else if (method === 'Network.responseReceived') {
      const entry = requestsById.get(params.requestId);
      if (entry) {
        entry.status = params.response.status;
      }
    } else if (method === 'Network.loadingFailed') {
      const entry = requestsById.get(params.requestId);
      if (entry && entry.status === null) {
        entry.status = 'failed';
      }
    } else if (method === 'Page.downloadWillBegin' || method === 'Browser.downloadWillBegin') {
      if (!downloads.some((download) => download.guid === params.guid)) {
        downloads.push({ guid: params.guid, fileName: params.suggestedFilename, url: params.url, state: 'inProgress', file: path.join(downloadDir, params.suggestedFilename) });
      }
    } else if (method === 'Page.downloadProgress' || method === 'Browser.downloadProgress') {
      const download = downloads.find((candidate) => candidate.guid === params.guid);
      if (download) {
        download.state = params.state;
      }
    } else if (method === 'Fetch.requestPaused') {
      answerPaused(params);
    }
  }

  // ---- answers changed on their way to the page
  //
  // A check sometimes needs an answer the server only gives when something outside it is broken
  // (its routing server cannot be reached). The request of the page still goes to the real
  // server; the JSON of the answer is changed before the page reads it. See changeAnswers().
  const answerChanges = []; // { urlPart, change(json) -> json, used, problem }

  /** An answer is held back by Edge: change its JSON when a rule asks for it, then let it through. */
  async function answerPaused({ requestId, request, responseStatusCode, responseHeaders = [] }) {
    const rule = request.method === 'GET' && responseStatusCode === 200 ? answerChanges.find((candidate) => request.url.includes(candidate.urlPart)) : null;
    let changed = null;
    if (rule) {
      try {
        const answer = await send('Fetch.getResponseBody', { requestId });
        const text = answer.base64Encoded ? Buffer.from(answer.body, 'base64').toString('utf8') : answer.body;
        changed = JSON.stringify(rule.change(JSON.parse(text)));
        rule.used += 1;
      } catch (error) {
        rule.problem = String(error.message ?? error);
      }
    }
    try {
      if (changed === null) {
        await send('Fetch.continueRequest', { requestId });
      } else {
        await send('Fetch.fulfillRequest', {
          requestId,
          responseCode: responseStatusCode,
          // The other headers stay (the page needs the CORS ones); the length is that of the new text.
          responseHeaders: responseHeaders.filter((header) => !/^content-(length|encoding)$/i.test(header.name)),
          body: Buffer.from(changed, 'utf8').toString('base64'),
        });
      }
    } catch {
      // The page has left or cancelled the request: there is nobody to answer.
    }
  }

  /** Tells Edge which answers to hold back: those of the rules in use (none: stop holding back). */
  async function watchAnswers() {
    if (answerChanges.length === 0) {
      await send('Fetch.disable');
    } else {
      await send('Fetch.enable', { patterns: answerChanges.map((rule) => ({ urlPattern: `*${rule.urlPart}*`, requestStage: 'Response' })) });
    }
  }

  socket.onmessage = (event) => {
    const message = JSON.parse(event.data);
    if (message.id && waiting.has(message.id)) {
      const { resolve, reject } = waiting.get(message.id);
      waiting.delete(message.id);
      if (message.error) {
        reject(new Error(message.error.message));
      } else {
        resolve(message.result);
      }
    } else if (message.method) {
      onEvent(message.method, message.params);
    }
  };

  const send = (method, params = {}) =>
    new Promise((resolve, reject) => {
      const id = nextId;
      nextId += 1;
      waiting.set(id, { resolve, reject });
      socket.send(JSON.stringify({ id, method, params }));
    });

  const setSize = (nextWidth, nextHeight) => send('Emulation.setDeviceMetricsOverride', { width: nextWidth, height: nextHeight, deviceScaleFactor: 1, mobile: false });

  await send('Page.enable');
  await send('Runtime.enable');
  await send('Log.enable');
  await send('Network.enable');
  await send('Page.setDownloadBehavior', { behavior: 'allow', downloadPath: downloadDir });
  await setSize(width, height);

  async function evaluate(expression) {
    const answer = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
    if (answer.exceptionDetails) {
      throw new Error(answer.exceptionDetails.exception?.description ?? answer.exceptionDetails.text);
    }
    return answer.result.value;
  }

  async function press(name, { shift = false, control = false } = {}) {
    const key = KEYS[name];
    if (!key) {
      throw new Error(`Unknown key "${name}". Known keys: ${Object.keys(KEYS).join(', ')}`);
    }
    const modifiers = (shift ? SHIFT : 0) + (control ? CONTROL : 0);
    const common = { key: key.key, code: key.code, windowsVirtualKeyCode: key.keyCode, modifiers };
    const typed = key.text && !control ? { text: key.text } : {};
    // Ctrl+A is "select all"; the browser needs the command spelled out when the key is synthetic.
    const commands = control && name === 'a' ? { commands: ['selectAll'] } : {};
    await send('Input.dispatchKeyEvent', { type: typed.text ? 'keyDown' : 'rawKeyDown', ...common, ...typed, ...commands });
    await send('Input.dispatchKeyEvent', { type: 'keyUp', ...common });
  }

  return {
    problems,
    requests,
    downloads,
    sleep,
    send,
    evaluate,
    setSize,
    press,

    async goto(url, wait = 800) {
      await send('Page.navigate', { url });
      await sleep(wait);
    },

    /** Loads the page again, as the reload button does. */
    async reload(wait = 800) {
      await send('Page.reload');
      await sleep(wait);
    },

    async click(x, y) {
      await send('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
      await send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 });
      await send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 });
    },

    type: (text) => send('Input.insertText', { text }),

    async screenshot(file, fullPage = false) {
      const shot = await send('Page.captureScreenshot', { format: 'png', captureBeyondViewport: fullPage });
      await writeFile(file, Buffer.from(shot.data, 'base64'));
    },

    /**
     * From now on, changes the JSON of every successful GET answer whose address contains
     * `urlPart` before the page reads it: change(json) returns the JSON the page is given.
     * Returns { used(), stop() }: how many answers were changed so far, and the way to end it.
     */
    async changeAnswers(urlPart, change) {
      const rule = { urlPart, change, used: 0, problem: null };
      answerChanges.push(rule);
      await watchAnswers();
      return {
        used: () => rule.used,
        async stop() {
          answerChanges.splice(answerChanges.indexOf(rule), 1);
          await watchAnswers();
          if (rule.problem) {
            throw new Error(`An answer of ${urlPart} could not be changed: ${rule.problem}`);
          }
        },
      };
    },

    /** Closes Edge and deletes the temporary profile. Returns true when both worked. */
    async close() {
      try {
        await send('Browser.close');
      } catch {
        // Already closed.
      }
      const stopped = await Promise.race([exited.then(() => true), sleep(5000).then(() => false)]);
      if (!stopped) {
        child.kill();
        await exited;
      }
      try {
        socket.close();
      } catch {
        // Already closed.
      }
      return removeProfile();
    },
  };
}

// ---------------------------------------------------------------------------------------------
// 3. A user: finds controls by the name a person reads, then uses the real mouse and keyboard
// ---------------------------------------------------------------------------------------------

/**
 * These functions run inside the page (they are sent there as text), so they can only use what
 * a browser page has. Each returns plain data. They look, they never change the application.
 */
function pageTools() {
  const clean = (text) => String(text ?? '').replace(/\s+/g, ' ').trim();

  const isVisible = (element) => {
    const box = element.getBoundingClientRect();
    return box.width > 0 && box.height > 0 && getComputedStyle(element).visibility !== 'hidden';
  };

  const openDialogs = () => Array.from(document.querySelectorAll('[role="dialog"], [role="alertdialog"]')).filter(isVisible);

  /** What a person can reach: the dialog on top while one is open, otherwise the page. */
  const reachable = (within) => (within ? document.querySelector(within) : openDialogs().at(-1) ?? document.body);

  const nameOf = (element) => clean(element.getAttribute('aria-label') ?? element.textContent);

  const middleOf = (element) => {
    const box = element?.getBoundingClientRect();
    return box ? { x: box.left + box.width / 2, y: box.top + box.height / 2 } : null;
  };

  /**
   * The middle of an element (moved by dx, dy pixels when given), after scrolling it into view,
   * and whether something lies on top of that point.
   */
  function pointOn(element, dx = 0, dy = 0) {
    element.scrollIntoView({ block: 'center', inline: 'center', behavior: 'instant' });
    // A table row is clicked in its first cell: the middle of a row may be a button of its own.
    const target = element.tagName === 'TR' ? element.cells[0] : element;
    const box = target.getBoundingClientRect();
    const x = box.left + box.width / 2 + dx;
    const y = box.top + box.height / 2 + dy;
    const hit = document.elementFromPoint(x, y);
    const label = element.tagName === 'INPUT' && element.id ? document.querySelector(`label[for="${element.id}"]`) : null;
    const covered = !(hit && (element === hit || element.contains(hit) || hit.contains(element) || label?.contains(hit)));
    const toast = covered && hit ? hit.closest('.toast') : null;
    return {
      x,
      y,
      covered,
      coveredBy: covered && hit ? `${hit.tagName.toLowerCase()}.${hit.className}` : null,
      // A message lies on top: where its close button is, and what it says.
      toast: toast ? { text: clean(toast.querySelector('.toast__message')?.textContent), close: middleOf(toast.querySelector('[aria-label="Dismiss message"]')) } : null,
    };
  }

  const CLICKABLE = 'button, a[href], [role="tab"], tr[tabindex], summary, label';

  /** The controls that match a target: { name, css, within, contains }. */
  function matching({ name = null, css = null, within = null, contains = false }) {
    const scope = reachable(within);
    if (!scope) {
      return [];
    }
    const matches = Array.from(scope.querySelectorAll(css ?? CLICKABLE)).filter(isVisible);
    if (name === null) {
      return matches;
    }
    return matches.filter((element) => (contains ? nameOf(element).includes(name) : nameOf(element) === name));
  }

  return {
    /** Finds what to click. target: { name, css, within, contains, nth, dx, dy } */
    locate(target) {
      const { nth = null, dx = 0, dy = 0 } = target;
      const matches = matching(target);
      const element = matches[nth ?? 0];
      if (!element || (matches.length > 1 && nth === null)) {
        return { count: matches.length, names: matches.slice(0, 6).map(nameOf) };
      }
      return { count: 1, name: nameOf(element), disabled: element.disabled === true || element.getAttribute('aria-disabled') === 'true', ...pointOn(element, dx, dy) };
    },

    /**
     * Gives a control the keyboard focus, which a person does by pressing Tab until it is reached.
     * Returns how many controls matched; the focus moves only when exactly one did.
     */
    focusOn(target) {
      const matches = matching(target);
      if (matches.length === 1) {
        matches[0].focus();
      }
      return { count: matches.length, focused: matches.length === 1 && document.activeElement === matches[0] };
    },

    /** Finds the input, select or textarea with a label. */
    locateField({ label, within = null }) {
      const scope = reachable(within);
      if (!scope) {
        return { count: 0 };
      }
      const controls = Array.from(scope.querySelectorAll('input, select, textarea')).filter((control) => {
        const labels = Array.from(control.labels ?? [], (element) => clean(element.textContent).replace(/ \*$/, ''));
        return isVisible(control) && (labels.includes(label) || control.getAttribute('aria-label') === label);
      });
      if (controls.length !== 1) {
        return { count: controls.length };
      }
      const [control] = controls;
      window.__checkedField = control;
      return { count: 1, tag: control.tagName.toLowerCase(), type: control.type, value: control.value, disabled: control.disabled, ...pointOn(control) };
    },

    /** The field found by locateField: its value now, whether it has the focus, and its error line. */
    fieldState() {
      const control = window.__checkedField;
      const error = control?.closest('.field')?.querySelector('.field__error:not([hidden])');
      return { value: control?.value ?? null, focused: document.activeElement === control, error: error ? clean(error.textContent) : null };
    },

    /** Sets a field that cannot be typed into reliably (a drop-down, a date) and tells the page. */
    setField({ value, optionLabel = null }) {
      const control = window.__checkedField;
      let next = value;
      if (optionLabel !== null) {
        const option = Array.from(control.options).find((candidate) => (optionLabel.contains ? clean(candidate.textContent).includes(optionLabel.text) : clean(candidate.textContent) === optionLabel.text));
        if (!option) {
          return { ok: false, options: Array.from(control.options, (candidate) => clean(candidate.textContent)) };
        }
        next = option.value;
      }
      control.focus();
      control.value = next;
      control.dispatchEvent(new Event('input', { bubbles: true }));
      control.dispatchEvent(new Event('change', { bubbles: true }));
      return { ok: control.value === next, value: control.value };
    },

    /** The text a person can read in the reachable part of the page (or in `within`). */
    text({ within = null } = {}) {
      const scope = reachable(within);
      return scope ? clean(scope.innerText) : null;
    },

    /** A summary of the screen, for messages when a check fails. */
    screen() {
      const dialog = openDialogs().at(-1);
      const active = document.activeElement;
      return {
        address: window.location.hash,
        page: clean(document.querySelector('.topbar__title')?.textContent) || clean(document.querySelector('h1')?.textContent),
        dialog: dialog ? clean(dialog.querySelector('h2')?.textContent) : null,
        dialogs: openDialogs().length,
        toasts: Array.from(document.querySelectorAll('.toast'), (toast) => clean(toast.textContent)),
        alerts: Array.from(document.querySelectorAll('[role="alert"]')).filter(isVisible).map((alert) => clean(alert.textContent)),
        fieldErrors: Array.from(document.querySelectorAll('.field__error:not([hidden])')).filter(isVisible).map((error) => clean(error.textContent)),
        busy: document.querySelectorAll('[aria-busy="true"]').length,
        focus: active && active !== document.body
          ? { tag: active.tagName.toLowerCase(), name: nameOf(active).slice(0, 80) || active.getAttribute('name') || '', inDialog: Boolean(dialog?.contains(active)) }
          : null,
      };
    },
  };
}

/**
 * Wraps a browser from launch() in the actions of a person at the keyboard and mouse.
 * Every action waits (up to `patience` ms) for its target to appear, so no sleeps are needed.
 */
export function createUser(browser, { patience = 8000 } = {}) {
  const inPage = (tool, argument = {}) => browser.evaluate(`(${pageTools})().${tool}(${JSON.stringify(argument)})`);

  /** Waits until check() returns something truthy and returns it; fails with `what` otherwise. */
  async function waitFor(check, what, timeout = patience) {
    const deadline = Date.now() + timeout;
    for (;;) {
      const result = await check();
      if (result) {
        return result;
      }
      if (Date.now() > deadline) {
        throw new Error(`Timed out waiting for ${what}. Screen: ${JSON.stringify(await inPage('screen'))}`);
      }
      await sleep(100);
    }
  }

  const asTarget = (target) => (typeof target === 'string' ? { name: target } : target);
  const describe = (target) => (target.name ? `"${target.name}"` : target.css) + (target.within ? ` in ${target.within}` : '');

  // Messages that lay on top of something the user wanted to press: { text, over }.
  const messagesInTheWay = [];

  /** A person closes a message that covers what they want to press; the check keeps count. */
  async function closeMessageOver(found, what) {
    if (found.toast?.close) {
      messagesInTheWay.push({ text: found.toast.text, over: what });
      await browser.click(found.toast.close.x, found.toast.close.y);
    }
  }

  async function find(target) {
    const wanted = asTarget(target);
    let last = null;
    return waitFor(async () => {
      last = await inPage('locate', wanted);
      if (last.count > 1) {
        throw new Error(`${describe(wanted)} matches ${last.count} controls (${last.names.join(' | ')}): say which with "within" or "nth"`);
      }
      if (last.count === 1 && last.covered) {
        await closeMessageOver(last, describe(wanted));
      }
      return last.count === 1 && !last.covered ? last : null;
    }, `${describe(wanted)} to be on screen and not covered${last?.coveredBy ? ` (covered by ${last.coveredBy})` : ''}`);
  }

  async function findField(label, within) {
    return waitFor(async () => {
      const field = await inPage('locateField', { label, within });
      if (field.count > 1) {
        throw new Error(`The label "${label}" matches ${field.count} fields: say which with "within"`);
      }
      if (field.count === 1 && field.covered) {
        await closeMessageOver(field, `the field "${label}"`);
      }
      return field.count === 1 && !field.covered ? field : null;
    }, `the field "${label}"`);
  }

  const user = {
    waitFor,
    messagesInTheWay,
    screen: () => inPage('screen'),
    text: (within = null) => inPage('text', { within }),

    /** True when the control exists right now (no waiting). */
    async has(target) {
      return (await inPage('locate', asTarget(target))).count > 0;
    },

    /** Clicks a button, link, tab or table row with the mouse. */
    async click(target) {
      const found = await find(target);
      if (found.disabled) {
        throw new Error(`${describe(asTarget(target))} is disabled`);
      }
      await browser.click(found.x, found.y);
    },

    /** True when the control is on screen but disabled. */
    async isDisabled(target) {
      return (await find(target)).disabled;
    },

    /** Clicks into a text field, replaces what is there, and types the value on the keyboard. */
    async fill(label, value, { within = null } = {}) {
      const field = await findField(label, within);
      await browser.click(field.x, field.y);
      await waitFor(async () => (await inPage('fieldState')).focused, `the field "${label}" to take the focus`);
      await browser.press('a', { control: true });
      if (value === '') {
        await browser.press('Delete');
      } else {
        await browser.type(value);
      }
      const state = await inPage('fieldState');
      if (state.value !== value) {
        // What was typed into a password field is never repeated in a message.
        throw new Error(field.type === 'password' ? `The field "${label}" does not hold what was typed` : `Typed "${value}" into "${label}" but the field holds "${state.value}"`);
      }
    },

    /** Moves the keyboard focus to a control (standing in for pressing Tab until it is reached). */
    async focus(target) {
      const wanted = asTarget(target);
      await waitFor(async () => (await inPage('focusOn', wanted)).focused, `${describe(wanted)} to take the keyboard focus`);
    },

    /**
     * Chooses an option of a drop-down by its text. A native drop-down list is drawn by the
     * operating system, outside the page, so the value is set directly and the page is told with
     * the same `change` event a real choice sends.
     */
    async choose(label, optionText, { within = null, contains = false } = {}) {
      await findField(label, within);
      const result = await inPage('setField', { optionLabel: { text: optionText, contains } });
      if (!result.ok) {
        throw new Error(`"${label}" has no option "${optionText}". Options: ${(result.options ?? []).join(' | ')}`);
      }
      return result.value;
    },

    /** Sets a date, month or time field (their keyboard format depends on the Windows language). */
    async setValue(label, value, { within = null } = {}) {
      await findField(label, within);
      const result = await inPage('setField', { value });
      if (!result.ok) {
        throw new Error(`"${label}" did not accept "${value}" (it holds "${result.value}")`);
      }
    },

    /** The current value of a field. */
    async valueOf(label, { within = null } = {}) {
      return (await findField(label, within)).value;
    },

    /** Waits until the text is readable on screen (in the top dialog when one is open). */
    async see(text, { within = null, timeout = patience } = {}) {
      await waitFor(async () => (await inPage('text', { within }))?.includes(text), `the text "${text}"${within ? ` in ${within}` : ''}`, timeout);
    },

    /** Waits until the text is no longer on screen. */
    async gone(text, { within = null } = {}) {
      await waitFor(async () => !(await inPage('text', { within }))?.includes(text), `the text "${text}" to disappear`);
    },

    /** Waits for a toast message containing the text (or matching the pattern) and returns its full text. */
    toast(text) {
      const matches = (toast) => (text instanceof RegExp ? text.test(toast) : toast.includes(text));
      return waitFor(async () => (await inPage('screen')).toasts.find(matches), `a toast saying "${text}"`);
    },

    /** Waits for a message under a form field ("Enter a reason"). */
    async fieldError(text) {
      await waitFor(async () => (await inPage('screen')).fieldErrors.includes(text), `the field message "${text}"`);
    },

    /** Waits for an alert (the banner of a form, a failed panel) containing the text and returns its full text. */
    alert(text) {
      return waitFor(async () => (await inPage('screen')).alerts.find((alert) => alert.includes(text)), `an alert saying "${text}"`);
    },

    /** Waits for a dialog with this title to be on top (null: no dialog open). */
    async dialog(title) {
      await waitFor(async () => (await inPage('screen')).dialog === title, title === null ? 'every dialog to close' : `the dialog "${title}"`);
    },

    /** Waits until the page and its dialogs have finished loading. */
    async settled() {
      await sleep(150);
      await waitFor(async () => (await inPage('screen')).busy === 0, 'loading to finish', 15_000);
    },
  };
  return user;
}
