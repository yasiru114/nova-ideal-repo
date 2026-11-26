# NovaSys admin console

The administrator web dashboard of NovaSys, the Smart School Transport Management System.
Administrators use it to watch trips live, answer SOS alerts, verify drivers, manage students,
parents, routes, payments and support tickets, and to produce reports.

It is written in plain JavaScript (ES modules) with hand-written CSS and follows the
**Model-View-Controller** pattern. There is no UI framework. The only libraries that run in the
browser are [Leaflet](https://leafletjs.com) (the map) and
[@stomp/stompjs](https://github.com/stomp-js/stompjs) (live updates over WebSocket).

## Run it

You need Node.js 22.12 or newer (24 and 26 also work) and the NovaSys backend running (by default
at `http://localhost:8085`).

```powershell
cd admin-web
npm install
npm run dev
```

Open <http://localhost:5173> and sign in with an administrator account. The demo database has
`admin@novasys.lk` / `Admin@123` (see `docs/CLIENT_GUIDE.md`). Parent and driver accounts are
refused: the console is for administrators only.

## Configure it

There is one setting, the address of the backend.

1. Copy `.env.example` to `.env`.
2. Set `VITE_API_BASE_URL`, for example `VITE_API_BASE_URL=http://192.168.1.20:8085`.
3. Restart `npm run dev` (or build again). The value is read at start-up or build time.

The WebSocket address is derived from it (`http://host:8085` becomes `ws://host:8085/ws`).
The backend accepts requests from `http://localhost:<any port>`, so no proxy is needed in
development. For another origin, that origin must be added to the backend's CORS setting.

## Build it

```powershell
npm run build      # writes the static site to dist/
npm run preview    # serves dist/ at http://localhost:4173 to try the build
```

`dist/` is a folder of static files and can be put on any web server. Addresses use the part
after `#` (`/#/drivers/3`), so the server needs no rewrite rules. Fonts, Leaflet's stylesheet and
its marker images are bundled; nothing is loaded from a CDN. The only outside requests are the map
tiles from OpenStreetMap, shown with the attribution OpenStreetMap requires.

When the site is deployed, a Content-Security-Policy header on `index.html` is a good second line
of defence. This one lists what the console needs (the backend for requests and the WebSocket,
OpenStreetMap for tiles, `blob:` for the document viewer). Replace the backend address with the
real one and try every page in the browser before relying on it; it has not been tried on a
deployed copy.

```
Content-Security-Policy: default-src 'self'; connect-src 'self' http://localhost:8085 ws://localhost:8085; img-src 'self' blob: data: https://tile.openstreetmap.org; frame-src blob:; object-src 'none'; base-uri 'none'
```

## Test it

| Command | What it does | Needs the backend |
| --- | --- | --- |
| `npm test` | Unit tests and page tests in a simulated browser with a fake backend. | No |
| `npm run check:api` | Signs in and calls every read method of every model on the real backend; checks the fields the pages read. | Yes |
| `npm run check:pages` | Starts the real application in a simulated browser, signs in through the form and opens every page with the real data. | Yes |
| `npm run check:browser` | Opens the build (`dist/`) in headless Microsoft Edge and does the administrator's work by clicking and typing; asks the API whether each action happened. **Changes data**, see below. | Yes, and `npm run build` first |
| `npm run test:watch` | Runs the unit tests again whenever a file changes. | No |

`npm test` covers:

- `tests/core` – HTML escaping and the DOM builder, formatters (Colombo dates, LKR money), the
  router (parameters, not-found fallback), the HTTP client (error mapping, 401 handling), the
  session store, file downloads and the real-time client.
- `tests/models` – every model against a fake `fetch`: the request it sends and how it shapes the
  answer. `tests/models/roadPath.test.js` tests the road path decoder, starting with the
  reference example of the format.
- `tests/controllers`, `tests/views` – the base controller, sign-in, verification, the shared
  components, the map widget (what it draws for a route, a running trip and a recorded path) and
  the route parts (phases, leg texts, the straight-line notice).
- `tests/app.test.js` – the whole application: sign-in, admin-only rule, expired session, 404,
  access denied, sign-out, the "Something went wrong" panel.
- `tests/pages.test.js` – every page in four situations: with data, with no data, with a failing
  server and with no server. Sample data contains markup typed by a "parent"; the tests check it
  appears as text.
- `tests/actions.test.js` – every button and dialog: the request it sends, the required-field
  checks, where the server's message appears, and what live events change on screen.
- `tests/architecture.test.js` – the MVC and security rules below, checked against the source.
- `tests/fixtures.test.js` – the sample data has exactly the fields of the backend's API
  description (`docs/openapi.json`).

`check:api` and `check:pages` are **read-only**: after the sign-in they refuse to send anything
but GET requests. That includes the preview of a report, which the server no longer records;
only a CSV export is written to the activity log, and neither check exports. Both read
`VITE_API_BASE_URL`, and `NOVASYS_ADMIN_EMAIL` / `NOVASYS_ADMIN_PASSWORD` when the demo
administrator is not the account to use. They sign in once and never retry, because the server
locks an account after five wrong passwords.

### The browser check

`npm run check:browser` is the only check that uses a real browser and the only one that writes.
It needs Microsoft Edge (part of Windows) and nothing else: `scripts/browser.mjs` starts Edge
headless with a temporary profile, talks to it over the DevTools Protocol on 127.0.0.1, and
closes it and deletes the profile at the end. No package is installed for it.

```powershell
npm run build
npm run check:browser                              # every flow, about two minutes
npm run check:browser -- --list                    # the names of the flows
npm run check:browser -- --only=reports,keyboard   # some flows (and the flows they need)
npm run check:browser -- --skip=notify             # every flow but these
```

The flows are in `scripts/check-flows.mjs`, one function each, written as the steps a person
takes: sign-in (wrong password, a parent account, "Keep me signed in"), notification links,
verification (document viewer, approve and reject a document, approve the driver), drivers
(suspend, reinstate, standby, edit vehicle), students (assign, reassign, end, audit trail),
schools (add by clicking the map, edit), routes (the road path, straight lines without road
directions, reorder, re-optimise, a refused order, the afternoon route), a running trip (the
planned path, the moving vehicle, a boarding, the trip record), support desk, payments (generate
invoices, remind, a card payment and its method detail, settlements), reports (preview, CSV
download), send notification, the change-password dialog, session expiry, keyboard use of
dialogs, and the layout at 820, 1280 and 1366 px (no word broken across lines, nothing wider
than the window).

How it looks at a map. The route is drawn as SVG, so the check reads the drawing itself
(`scripts/check-map.mjs`): every numbered marker must stand on the coordinates the API gives for
its stop, and there must be one line from each marker to the next. With road directions every
line has many more corners than two and ends on the road beside its stop; without them every
line has exactly two points, the middles of the two markers. The demo server always has road
directions, so for the second case the check changes the answer of `GET /api/admin/routes` on
its way into the page (in the browser only, with the DevTools Protocol) into the answer the
server gives when its routing server cannot be reached: `roadBased` false and straight paths.

For the running trip the check plays the driver's phone through the API: it starts today's
morning trip of its own driver, reports positions along the planned road, boards and drops the
two children and ends the trip, and after each step looks at the Live trips page, which must
follow without a refresh.

Pictures of the Routes page, the running trip and the trip record are saved in
`check-screenshots/` (not committed); the result lists them.

What it does to the server:

- It registers its own people through the API, as the mobile app would (two drivers, a parent,
  three children, a ticket; all named "Check ... " with the tag of the run), and only changes
  those. The demo people are never changed. The administrator's password is never changed.
- Its driver drives one morning trip (about 36 recorded positions), which stays in the trip
  history as completed; the afternoon trip the server plans for the same day stays "Scheduled".
  Its parent makes two demo card payments for an invoice of its own: one that the demo bank
  declines and one that succeeds.
- Four actions reach further, because that is what they do: Generate invoices and Generate
  settlements for the current month, the notification to every driver (`--skip=notify` leaves it
  out), and one school. The API cannot delete a school, so only the first run adds one; later
  runs edit that same school.
- It ends by tidying up through the console: assignments ended, the two drivers suspended, the
  parent account disabled. A driver of the check who is still waiting for verification (because
  the verification flow was left out or failed, in this run or an earlier one) is rejected with
  a reason, so the queue only holds real applicants, and a settlement of a driver of the check
  that stayed "Scheduled" is marked as paid. The accounts stay on the server (the API cannot
  delete them); the result lists them.

The exit code is 0 when every flow passed. When a flow fails, the result says what was on screen
and where a screenshot was saved.

## Architecture

### The MVC split

```
                    address changes (#/verification/3)
                                  |
                                  v
                       +---------------------+
                       |  core/router.js     |   finds the route in routes.js,
                       +---------------------+   creates its controller
                                  |
                                  v
  +-----------+  data   +---------------------+  callbacks  +-----------+
  |  MODEL    | <------ |     CONTROLLER      | <---------- |   VIEW    |
  | models/   | ------> |    controllers/     | ----------> |  views/   |
  +-----------+ promise +---------------------+    data     +-----------+
        |                                                         |
        v                                                         v
  core/http.js  ---->  NovaSys backend                     the page (DOM)
```

| Layer | Folder | Job | Never does |
| --- | --- | --- | --- |
| Model | `src/models/` | One module per domain (drivers, trips, billing ...). Sends the requests through the HTTP client and holds the rules about the data: filtering, validation, labels, applying live events. | Touch the page. |
| View | `src/views/` | One module per page (`views/pages/`) plus shared components (`views/components/`: layout, table, modal, confirm dialog, toast, form fields, status chip, empty, error and loading states, map widget, bar chart). Receives data, builds the page, and reports what the user did through callbacks. | Call `fetch` or a model. |
| Controller | `src/controllers/` | One per page. Asks models for data, hands it to the view, reacts to the view's callbacks, handles errors. Created by the router and disposed when the page is left. | Build page elements or send requests itself. |
| Core | `src/core/` | Tools used by all three: router, HTTP client, session store, real-time client, formatters, DOM helpers, file downloads. | Know about any page. |

Three small files connect the layers: `src/main.js` (entry point), `src/app.js` (creates the
router, the session listener, the real-time client and the global error handler) and
`src/routes.js` (the table of addresses, page titles and controllers, and the sidebar).

These rules are not only a convention. `tests/architecture.test.js` reads the source and fails
when a view imports a model, a model touches `document`, a controller calls `fetch`, and so on.

### One request from start to finish: an administrator approves a driver

1. **Router.** The administrator opens `#/verification/3`. `core/router.js` matches
   `/verification/:id` in `routes.js`, creates a `VerificationController` and calls `start()`.
2. **Controller asks the model.** `start()` creates the view with `createVerificationView(...)`,
   puts it on the page, and calls `loadQueue()` and `loadDriver(3)`. These use
   `BaseController.load()`, which shows the loading skeleton, then calls
   `DriverModel.list('UNDER_REVIEW')` and `DriverModel.get(3)`.
3. **Model asks the server.** `DriverModel.get(3)` is one line:
   `http.get('/api/admin/drivers/3')`. `core/http.js` adds the `Authorization: Bearer ...`
   header from the session store and returns the JSON, or throws an `ApiError`.
4. **Controller gives the data to the view.** `view.showDriver({ driver, slots, summary })`
   builds the document list. If the request had failed, `load()` would have shown the error
   state with the server's message and a Retry button instead.
5. **View reports the click.** The administrator presses **Approve driver**. The view does
   nothing itself; it calls the callback it was given: `events.onApproveDriver(driver)`.
6. **Controller confirms.** `approveDriver(driver)` opens `openApproveDriverDialog(...)` (a view)
   which explains what will happen. Its confirm button is disabled while a request is running.
7. **Controller calls the model.** On confirm it runs
   `this.perform(() => DriverModel.approve(driver.id), { form: dialog, success: ... })`.
8. **Model sends the action.** `DriverModel.approve(3)` sends
   `POST /api/admin/drivers/3/approve` through the same HTTP client.
9. **Result.**
   - Success: `perform()` shows the toast "... is approved." and calls `reloadAfterDecision()`,
     which reloads the queue and the driver and refreshes the sidebar badge. The dialog closes.
   - The server refuses (for example 409, another administrator already decided): the dialog
     stays open and shows the server's message, and the page reloads the driver behind it.
   - 401: the HTTP client ends the session, and `app.js` returns to the sign-in page with
     "Your session has expired", remembering this page.
10. **Leaving.** When the administrator goes to another page, the router calls the controller's
    `dispose()`, which removes its listeners, timers, WebSocket subscriptions and dialogs.

`tests/controllers/VerificationController.test.js` runs exactly this flow.

### Routes along the roads

The server plans every route by road (section 5a of `docs/CLIENT_GUIDE.md`): the shortest order
within two phases, and for every stop the road from the previous stop as an encoded polyline
(`path`), its length (`distanceFromPreviousKm`) and its driving time (`minutesFromPrevious`).
The console shows what the driver follows, on three screens: **Routes and schools**, a running
trip on **Live trips**, and the **trip record** (today and history), where the planned path is
drawn as a broad band under the thin line of the recorded GPS path, so both stay visible where
the driver kept to the plan and the difference shows where the driver did not.

| Step | Layer | Where |
| --- | --- | --- |
| Decode a `path` into coordinates (`decodePolyline`), make one line per stop (`legLines`), measure a line (`lineLengthKm`) | Model | `src/models/roadPath.js`: no imports, no page, tested alone |
| Number the stops in driving order, put them under their phases, read each leg's distance and minutes | Model | `describeStops()` in `RouteModel.js`, `tripPlan()` in `TripModel.js` |
| Decide what to show: the saved route, or an order that is being edited | Controller | `RoutesController`, `LiveTripsController` |
| Turn stops and lines into markers and legs, the phase headings, the key, the notice | View | `views/components/routeParts.js` |
| Draw them with Leaflet | View | `views/components/mapWidget.js` (`setRoute`, `setTrack`), the only file that imports Leaflet |

What the administrator sees:

- **The two phases.** A morning route reads "Start", "Phase 1: pick up at homes", "Phase 2: drop
  at schools"; an afternoon route "Start", "Phase 1: collect at schools", "Phase 2: drop at
  homes", under one sentence that says the same. Stops are numbered in driving order in the list
  and on the map, and each says how far and how long the drive from the previous stop is. The
  totals say "by road". The estimated time is driving at the server's `averageSpeedKmh` plus two
  minutes at each stop; the page says so with the number.
- **Reordering.** A stop moves only within its phase, as the server plans it. While an order is
  unsaved the map joins the stops with dotted straight lines and hides the leg figures, because
  the roads of that order are not known yet. Save order and Re-optimise answer with the new
  route, and the map then draws its road path.
- **A running trip.** The legs already driven are grey and the leg to the next stop is the
  darkest and thickest line; done stops are pale green and the next stop is the largest, dark
  marker; the vehicle moves over them. The key under the map names every one of these. A
  boarding or drop-off updates the roster at once and the stops a moment later.
- **No road directions.** When `roadBased` is false the routing server could not be reached: the
  lines are dotted straight lines between the stops, the totals say "in straight lines", and a
  small notice says that the distances and times are estimates. When `roadDirections` in
  `GET /api/settings` is false the notice says that road directions are switched off instead.
  Everything else works the same.

The end of a road path is the point on the road beside a stop, not the stop itself, so a line may
end a few metres from its marker. The console draws the paths as the server sends them and does
not join them to the markers.

### Live updates

`core/realtime.js` keeps one STOMP connection open while an administrator is signed in.
Controllers subscribe through `BaseController.subscribe()`, so a subscription ends with its page:

- `/topic/admin/live` – `LOCATION` moves a marker, `TRIP_STATUS`, `ATTENDANCE` and
  `ROSTER_CHANGED` update the trip lists, `SOS_RAISED` and `SOS_UPDATED` update the SOS panel,
  the red banner and the sidebar badge. For the selected trip an `ATTENDANCE` event changes the
  roster at once; which stops are done and which is next is the server's knowledge, so the trip
  is read again shortly afterwards and the planned path is redrawn.
- `/user/queue/notifications` – the administrator's own notifications (the bell).

The top bar shows **Live** or **Reconnecting…**. After a reconnect the top bar, the Overview and
the Live trips page reload their data, because events were missed while the connection was down.

### Notification links

Every notification says what it is about (`refType`) and which record (`refId`). The bell turns
that into a link, with the table in `routes.js` (`notificationLink()`), which follows
"Notification links" in `docs/CLIENT_GUIDE.md`: a complaint or service request opens that ticket
on the Support desk (`#/support/C-3`), an SOS opens Live trips, news about a driver's documents
opens that driver on the Verification page (other news about a driver opens the driver's
profile), a trip opens the trip record, and so on. A notification about nothing in particular
(a broadcast) has no link. Following a link marks the notification as read.

## Security

- **No HTML from data.** Every element is built with `h()` in `core/dom.js`, which only creates
  text nodes and refuses `innerHTML`, `outerHTML`, inline `on...` handlers and unsafe links.
  Names, complaints and notes typed by parents and drivers therefore always appear as text.
  Leaflet tooltips are the one API that takes an HTML string; they receive `escapeHtml(...)`.
- **Session.** The token is kept in `sessionStorage`; with "Keep me signed in" it is kept in
  `localStorage` instead. Only `core/session.js` touches browser storage. The token is never
  logged, and Sign out removes it.
- **Changing the password.** The server answers a password change with a new token and refuses
  the old one from then on (every other device is signed out). `AuthModel.changePassword()` hands
  the answer to `session.renew()`, which replaces the token in the storage the session already
  uses; `app.js` then reconnects the live connection with it. The administrator stays signed in.
- **Administrators only.** If a parent or driver signs in, `AuthModel.signIn()` throws the token
  away without storing it. The server checks the role on every request as well.
- **Expired session.** A 401 on any request other than the sign-in clears the session and returns
  to the sign-in page with "Your session has expired", which then leads back to the page the
  administrator was on. The same happens when the stored token has disappeared (the browser's
  site data was cleared), as soon as the next page is opened or the next request is made.
- **Protected files.** Driver documents and CSV exports are fetched with the token as blobs and
  shown or downloaded from temporary object URLs, which are revoked afterwards (`core/files.js`).

## Error and empty states

| Situation | What the administrator sees | Where it is made |
| --- | --- | --- |
| Unknown address | "Page not found" with a way back | `views/pages/NotFoundView.js` |
| The server answers 403 | "Access denied" page | `views/pages/AccessDeniedView.js` |
| Token expired or gone | Sign-in page with "Your session has expired" | `core/http.js`, `core/session.js`, `app.js`, `views/pages/LoginView.js` |
| Backend not reachable | The configured address and a Retry button, on sign-in and inside every page | `views/pages/LoginView.js`, `views/components/states.js` |
| Browser offline | A banner across the top until the connection is back | `views/components/layout.js`, `views/pages/LoginView.js` |
| Data loading | Skeleton rows | `views/components/states.js` |
| A request failed | The server's message and Retry, in the panel that failed | `BaseController.load()` |
| Nothing to show | A sentence saying what would appear here | `views/components/states.js` |
| The routing server could not be reached (`roadBased` false) | The route in dotted straight lines with the notice "Road directions unavailable, showing straight lines." | `views/components/routeParts.js` |
| Form mistakes | Messages under the fields, before sending and from the server | `views/components/form.js` |
| The result of an action, a live notification | A toast at the top left, over the page title, where it covers no button of the page, a dialog or a drawer; at most three at a time | `views/components/toast.js` |
| A bug in the page | "Something went wrong" panel with Reload | `app.js`, `views/pages/CrashView.js` |

## What the backend does not offer yet

The console only shows what the API provides. These items appear in the design mock-ups but have
no endpoint, so they are left out rather than faked: the school calendar and no-trip days,
two-step sign-in codes and "forgot password", sending by SMS, scheduling a broadcast, expiry
dates per document, and an on-time percentage. "Recently sent" on the Send notification page is
read from the activity log, because there is no list of past broadcasts.

A payment's method is shown with the detail the server keeps for it (`methodDetail`: "Card
ending 4242", a bank or a wallet name), in the Transactions tab and in its search. The server
has no interface languages and no hand-over PINs any more, and neither has the console.
