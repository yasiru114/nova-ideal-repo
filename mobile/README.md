# NovaSys mobile app

The Flutter app of **NovaSys**, the Smart School Transport Management System.
It is ONE app for two kinds of user. After sign-in it shows the **parent** side
or the **driver** side, depending on the role of the account.

| Part | State |
|---|---|
| Shared foundation (sign-in, registration, theme, languages, errors, map, realtime) | Complete |
| Parent side (Home, Track, Payments, Alerts, Account and every screen behind them) | Complete |
| Driver side (verification, account setup, Today, Requests, Payments, Account, the trip, SOS) | Complete |

The backend and its rules are described in `../docs/CLIENT_GUIDE.md` and
`../docs/API.md`. The screen designs are in `../docs/design`.

Contents: [Run it](#1-run-it) · [Configuration](#2-configuration) ·
[Tests](#3-tests) · [Architecture](#4-architecture-mvc) ·
[The driver side](#5-the-driver-side) ·
[Error and empty states](#6-error-and-empty-states) ·
[Languages](#7-languages) · [The map](#8-the-map) ·
[Platform notes](#9-platform-notes) · [Known limits](#10-known-limits) ·
[Conventions and adding a feature](#11-conventions-and-adding-a-feature)

---

## 1. Run it

You need Flutter 3.50 or newer (Dart 3.14) and the NovaSys backend running
(it listens on port 8085). Fetch the packages once:

```
cd mobile
flutter pub get
```

### In a browser (the quickest way)

```
flutter run -d chrome
```

The app talks to `http://localhost:8085`. In a wide window it shows a
phone-width column in the middle. Open it from a `localhost` address: the
browser only allows secure token storage on `localhost` or `https`. (The
backend's dev profile accepts browser requests from `localhost` and from
private network addresses such as `192.168.x.x`; production lists its exact
origins in `CORS_ORIGINS`.) On a machine without Chrome use `-d edge`.

To build the files for a web server instead: `flutter build web --release`
(the result is in `build/web`).

### On the Android emulator

```
flutter run
```

Inside the emulator, `localhost` is the emulator itself. The development
computer is reached at `10.0.2.2`, so on Android the app uses
`http://10.0.2.2:8085` by default. Nothing needs to be configured.

### On a real phone

The phone and the computer must be on the same Wi-Fi network.

1. Find the computer's address on that network, for example `192.168.1.20`
   (`ipconfig` on Windows, `ip addr` on Linux, `ifconfig` on macOS).
2. Allow port 8085 through the computer's firewall.
3. Start the app with that address:

   ```
   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8085
   ```

   or start it normally, open **Server settings** on the sign-in screen,
   type the address and press **Save and test**.

A debug build may use plain `http`. A release build only talks `https`
(see [Platform notes](#9-platform-notes)).

### Demo accounts

| Role | Mobile number | Password | What it shows |
|---|---|---|---|
| Parent | +94771234567 | Parent@123 | Two children, both with a driver |
| Parent | +94771234568 | Parent@123 | An overdue invoice |
| Parent | +94771234570 | Parent@123 | A child still waiting for a seat |
| Driver | +94712345001 | Driver@123 | A verified driver: students, a seat request, today's two trips, payments |
| Driver | +94712345003 | Driver@123 | Documents sent, waiting for an admin ("Under review") |
| Driver | +94712345005 | Driver@123 | A suspended account |
| Driver | +94712345006 | Driver@123 | A new driver who still has documents to upload |

In a debug build the sign-in screen has a button for the first five.

To try the driver side without touching the demo data, register a new
driver in the app, upload the documents, approve the account in the admin
web app, and finish the four setup steps.

---

## 2. Configuration

| What | How | Where in the code |
|---|---|---|
| Server address at build time | `--dart-define=API_BASE_URL=http://host:8085` | `lib/core/config/app_config.dart` |
| Server address at run time | **Server settings** on the sign-in screen (saved on the device, with "Save and test" and "Use the default address") | `lib/views/auth/server_settings_sheet.dart`, `lib/controllers/server_settings_controller.dart` |
| Default address | `http://10.0.2.2:8085` on Android, `http://localhost:8085` elsewhere | `AppConfig.defaultBaseUrl` |
| Language (English, Sinhala, Tamil) | Welcome screen, registration, Account > Language | `lib/core/localization/` |
| Light or dark theme | Account > Theme; follows the phone by default | `lib/core/theme/` |
| Request timeout (15 s), upload timeout (60 s), tracking refresh (20 s) | Constants | `lib/core/config/app_config.dart` |
| Driver: how often the position is sent (5 s), "weak signal" limit (60 m), "no position" limit (30 s) | Constants | `AppConfig.locationPublishInterval`, `weakSignalMeters`, `locationSilence` |
| Driver: SOS hold time (3 s), SOS status refresh (10 s) | Constants | `AppConfig.sosHold`, `sosRefresh` |
| Driver: document size (5 MB) and types (PDF, JPG, PNG) checked on the phone | Constants; the server has the final word | `AppConfig.maxUploadBytes`, `documentExtensions` |
| Driver: speed of the demo drive (36 km/h) | Constant | `AppConfig.simulatedSpeedMetersPerSecond` |
| Map tiles | OpenStreetMap; see [The map](#8-the-map) | `lib/views/common/app_map.dart` |

The order of priority for the server address is: the address saved in Server
settings, then `API_BASE_URL`, then the default.

The cutoff times for absences, the "stale position" limit and the other
business rules are **not** configured in the app. They are read from the
server (`GET /api/settings`) by `RulesController`.

---

## 3. Tests

```
flutter analyze          # no errors and no warnings expected
flutter test             # everything except the live tests
```

| Folder | What it checks |
|---|---|
| `test/models` | Every model parses the real JSON of the backend, and keeps every field the server sends. `driver_model_parsing_test.dart` does this for every driver endpoint, including the refusals (bus full, wrong PIN, file too large ...) |
| `test/core` | Dates and money (Asia/Colombo, LKR), validators, configuration, the translation tables, and the MVC rules (`architecture_test.dart`) |
| `test/services` | `ApiClient`: headers, typed errors, timeout, uploads, the single "session expired" report |
| `test/controllers` | One file per feature: loading, success, error and empty paths. Parent: the absence cutoff rules, payment success and failure. Driver: which screen each account state leads to, document checks, approve and the bus-full refusal, every action of a trip with its refusals, the location publisher and the demo drive with a fake clock, SOS, earnings, the "I can't drive" request |
| `test/views` | Widget tests: sign-in validation, the error state with Retry, the tracking screen live / stale / unavailable, and the driver's trip (`driver_trip_test.dart`), SOS (`driver_sos_test.dart`) and other screens (`driver_screens_test.dart`) |
| `test/app` | The whole app from `main()`: sign-in, role routing, session expiry, languages, the driver from documents to the tabs (`driver_flow_test.dart`), and **every screen opened** on a phone, on a small phone with large text, in Sinhala, in Tamil, in the dark theme and with the server down |
| `test/live` | The contract tests against a running backend (see below) |

### How the tests replace the server

`test/support/fake_api.dart` is a pretend server. It sits behind the **real**
`ApiClient`, so a test still runs the real API classes and the real JSON
parsing; only the network is replaced.

```dart
final api = FakeApi()
  ..fixture('GET', '/api/parent/invoices', 'invoices')            // a captured answer
  ..fail('POST', '/api/parent/absences', 400, 'The cutoff has passed');
final controller = PaymentsController(PaymentsApi(api.client));
```

The answers in `test/fixtures/*.json` are **real answers captured from the
running backend**, not written by hand. There are two sources:

* **What a demo account can read** is captured by a script that only makes
  GET requests with the demo accounts:

  ```
  powershell -File tool\capture_fixtures.ps1
  powershell -File tool\capture_fixtures.ps1 -Set driver      # or: parent
  ```

* **What only appears after writing** (a started trip, a boarded student, a
  wrong PIN, a full bus, a raised SOS ...) is captured by the driver live
  test, which does all of that with accounts it registers itself. The files
  are named `live_*.json`:

  ```
  $env:NOVASYS_LIVE = '1'; $env:NOVASYS_CAPTURE = '1'; flutter test test/live/driver_contract_test.dart
  ```

A few situations could not be captured, because they need a change to a demo
account or an administrator to act: a rejected document, an SOS or a leave
request answered by an admin, a suspended driver starting a trip, a reported
absence, and a parent watching a running trip. Those samples are written by
hand from `docs/API.md`, in `test/support/samples.dart`,
`test/support/fake_trips.dart` or the test itself, and each one is labelled
`HAND-WRITTEN`.

Widget tests use `test/support/app_harness.dart`: a phone-sized screen, the
real font, map tiles switched off, and fakes for the device (GPS, dialler,
file chooser, connectivity, secure storage, the socket) from
`test/support/fake_services.dart`. For the trip screens,
`test/support/fake_trips.dart` is a small pretend server that remembers what
the driver did (board, drop off, SOS ...) and answers like the backend, so a
test can drive a whole trip from Start to End.

Two things a widget test cannot do, and how the tests deal with them:

* `DateTime.now()` is the real clock. Tests never write a month or a day by
  hand; they compute it (`ColomboTime.today(DateTime.now())`). Anything that
  depends on time passing (the 5-second location round, the 10-second SOS
  refresh) is tested at controller level with `FakeClock`.
* The semantics tree is switched on, so a test can press a button the way
  a screen reader does: `tester.semantics.tap(find.semantics.byLabel('...'))`.

### The live contract tests

```
$env:NOVASYS_LIVE = '1'; flutter test test/live       # PowerShell
NOVASYS_LIVE=1 flutter test test/live                 # bash
```

Without `NOVASYS_LIVE=1` they are skipped. They use the app's real
`ApiClient` and API classes against `http://localhost:8085` (or
`NOVASYS_API_BASE_URL`). **The demo accounts are only read from.**

`api_contract_test.dart` (parent):

* It signs in as the demo parent and parses **every read endpoint** the
  parent side uses into the models.
* It registers a **new parent with a random phone number** and uses that
  account for everything that writes: profile (an email that is left out is
  kept), password (the old tokens stop working and the new one that comes
  back does), add and edit a child, pickup people, a new handover PIN,
  tickets and the alerts that confirm them, the assistant, the socket. It
  also checks that refusals arrive as typed errors.

`driver_contract_test.dart` (driver):

* It signs in as the four demo drivers and parses every read endpoint of
  the driver side, and checks that each account leads to the right screen.
* It registers a **new driver and a new parent** and runs a whole day with
  them: documents refused (wrong type, too large) and accepted, submit, the
  account approved, the four setup steps, a seat request approved and one
  refused because the bus is full, the morning trip (start, location, the
  arrival prompt, board, undo, not at stop, SOS raised and cancelled, school
  drop-off, end) and the afternoon trip (nobody at home, wrong PIN, right
  PIN), earnings, and an "I can't drive" request.
* The administrator account is used for exactly one request: approving the
  driver that the test itself registered.

Each run leaves behind on the server: one test parent with two tickets
(parent test); and one approved "Live Test Driver" whose one-seat van is
full, one "Live Test Parent" with two children, two seat requests, today's
two completed trips, one cancelled SOS, one leave request and their
notifications (driver test). Nothing is deleted, because the API has no
way to delete an account.

---

## 4. Architecture: MVC

The app is built as **Model, View, Controller**, and the folders say so:

```
lib/
  models/        M  Plain Dart classes for the data. fromJson / toJson. No Flutter.
  views/         V  Screens and widgets. They show state and report taps. No HTTP, no JSON.
    auth/           Welcome, sign-in, registration
    parent/         The parent side
    driver/         The driver side
    common/         Widgets and screens both sides use
  controllers/   C  One ChangeNotifier per feature. They hold the state and decide what happens.
  services/         How the outside world is reached: HTTP, the socket, GPS, files, storage.
  core/             Shared tools: theme, config, formatters, languages, error type, routes.
  providers.dart    The one file that joins the layers together.
  app.dart          The root widget: session handling and the frame around every screen.
  main.dart         Starts the app and installs the "Something went wrong" safety net.
```

```
                 taps, typed text                    asks for data
   +--------+   --------------------->   +------------+   ------------->   +----------+        +---------+
   |  VIEW  |                            | CONTROLLER |                    | SERVICE  | <----> | backend |
   +--------+   <---------------------   +------------+   <-------------   +----------+  HTTP  +---------+
                 notifyListeners():                         MODEL objects               WebSocket
                 the view rebuilds
```

The rules that keep the split real. They are easy to check by looking at the
`import` lines at the top of any file, and **`test/core/architecture_test.dart`
checks them automatically**: it reads the imports of every file in `lib` and
fails, naming the file, when one of these rules is broken.

* **Models** import nothing from Flutter and nothing from the other layers.
* **Views** never import `http`, never see JSON and never import a service.
  A view reads state with `context.watch<SomeController>()` and reports an
  action with `context.read<SomeController>().doSomething()`.
* **Controllers** never import widgets and never use a `BuildContext`. They
  call services, keep the result in fields and call `notifyListeners()`.
* **Services** know nothing about screens or controllers and import nothing
  from Flutter. `ApiClient` and the API classes are pure Dart; that is why
  the live tests can run them without a phone.
* A controller reaches a service only through its constructor, and all
  controllers are created in one place: `lib/providers.dart`.

Every controller extends `BaseController` (`lib/controllers/base_controller.dart`),
which gives all of them the same vocabulary: `loading`, `loaded`, `error`
for the screen's data and `busy` for the action in progress.

### One flow from start to finish: a parent reports an absence

| Step | Layer | File | What happens |
|---|---|---|---|
| 1 | View | `lib/views/parent/absence/mark_absent_screen.dart` | The screen shows the child, the next school days and the three options. Which options can still be chosen comes from the controller (`absences.rules.options(...)`). The parent taps **Confirm absence**; `_confirm()` calls `context.read<AbsencesController>().report(AbsenceInput(...))`. |
| 2 | Controller | `lib/controllers/absences_controller.dart` | `report()` runs inside `runAction` (from `BaseController`): it sets `busy = true` and notifies, so the button shows a spinner and cannot be pressed twice. Then it calls `_api.report(input)`. |
| 3 | Model | `lib/models/absence.dart` | `AbsenceInput.toJson()` turns the request into `{"studentId": 1, "date": "2026-11-26", "scope": "MORNING", "reason": "Sick"}`. |
| 4 | Service | `lib/services/absences_api.dart`, `lib/services/api_client.dart` | `AbsencesApi.report` sends `POST /api/parent/absences`. `ApiClient` adds the bearer token, applies the timeout and reads the answer. |
| 5a | Service to Model | `lib/models/absence.dart` | Success: the JSON becomes an `Absence` with `Absence.fromJson`. |
| 5b | Service | `lib/core/errors/api_exception.dart` | Refusal: `ApiClient` throws an `ApiException` with a `kind` (for example `badRequest` when the cutoff has passed), the server's `message` and its `fieldErrors`. |
| 6 | Controller | `absences_controller.dart` | Success: the new absence is put at the top of `absences`, `busy` goes back to false, listeners are notified and `ActionResult.success(absence)` is returned. Refusal: `ActionResult.failure(error)` is returned. |
| 7 | View | `mark_absent_screen.dart` | Success: the screen asks `TrackingController` to refresh (Home now says "marked absent") and opens the confirmation `absence_recorded_screen.dart`. Refusal: `showServerErrors(error)` shows the server's message in a banner and any field error under its field. |

The cutoff rule in step 1 is a good example of why the controller layer
exists. `lib/controllers/absence_rules.dart` is pure Dart with no widgets,
so `test/controllers/absence_rules_test.dart` can check "05:59 is allowed,
06:00 is not" without drawing a screen.

### The same on the driver side: a driver taps "Board"

| Step | Layer | File | What happens |
|---|---|---|---|
| 1 | View | `lib/views/driver/trip/trip_student_tile.dart` | The next-stop card lists the students of the stop, each with **Board** and **Not at stop**. A tap on Board calls `context.read<ActiveTripController>().board(entry.studentId)` through the helper `attemptOnTrip` (`trip_actions.dart`). |
| 2 | Controller | `lib/controllers/active_trip_controller.dart` | `board()` runs inside `runAction`: `busy` and `busyStudentId` are set, so that tile shows a spinner and no second tap is taken. It calls `_api.board(tripId, studentId)`. |
| 3 | Service | `lib/services/driver_trips_api.dart` | `POST /api/driver/trips/{id}/students/{studentId}/board`. |
| 4 | Model | `lib/models/trip_detail.dart` | The server answers with the **whole trip**; `TripDetail.fromJson` turns it into the roster, the stops and the counts. The app never guesses the new state. |
| 5 | Controller | `active_trip_controller.dart` | Success: `trip` is replaced, the same stop stays in front (so **Undo** is still there) and `DriverTodayController` gets the new counts for the Today tab. No connection: `connectionLost = true`. A 409 (the screen was out of date, for example the parent just reported an absence): the trip is loaded again, then the error is returned. |
| 6 | View | `trip_student_tile.dart`, `stop_panel.dart` | Success: the tile says "On board" with Undo, and the progress line moves. Failure: a dialog "Boarding was not recorded" with the server's reason. No connection: the buttons switch off and a banner with **Retry** says why (see [Error and empty states](#6-error-and-empty-states)). |

### Sessions

* `AuthController` signs in, restores a saved session at start and signs out.
  The token is kept by `SecureTokenStorage` (Android Keystore, iOS Keychain)
  and is never logged.
* Changing the password makes every older token invalid; the server answers
  with a **new token**. `AuthController.changePassword` stores it and
  reconnects the socket with it, so the user stays signed in.
* The controllers of the signed-in user (`sessionProviders` in
  `providers.dart`) are created again at every sign-in and thrown away at
  sign-out, so one account can never see another account's data. There are
  three groups: `sharedSessionControllers` (support, alerts, rules),
  `parentControllers` and `driverControllers`.
* When any request is answered with 401, `ApiClient` reports it **once**.
  `app.dart` then shows one "Session expired" dialog and returns to sign-in,
  however many screens were loading at that moment.
* `AuthGate` (`lib/views/auth/auth_gate.dart`) chooses what to show: splash,
  welcome, `ParentShell` or `DriverShell`.

### Live updates

Screens load over REST first. `RealtimeService` (STOMP over WebSocket)
adds live events on top and reconnects by itself; after a reconnect the
controllers reload over REST, because events sent in between were missed.
Everything still works while the socket is down. The tracking screen never
shows an old position as live: `TrackingController` gives the view one of
`BusSignal.live`, `stale` or `unavailable`, and the view draws each one
differently.

### Alerts and where they lead

`NotificationsController` is shared by both roles. A tap on an alert marks
it as read and opens what it is about. Where that is, is decided in one pure
function, `alertTarget(notification, role)` in
`lib/controllers/alert_links.dart`, from the `refType` and `refId` the
server sends (the "Notification links" table of the client guide):

* `COMPLAINT` and `SERVICE_REQUEST` open that ticket (`C-<id>` / `S-<id>`)
  for parents and drivers alike.
* Anything else opens the matching screen of the role: a trip, the
  requests, the payments, the SOS status, the documents and so on.
* An unknown `refType` falls back to the alert's general type, and at worst
  the alert is only marked as read. Nothing crashes on a new kind of alert.

The list itself is `lib/views/common/alerts/`; the parent shows it as a tab,
the driver opens it from the bell.

---

## 5. The driver side

### What a driver sees depends on the account

`DriverProfileController.stage` works it out from `GET /api/driver/profile`
and `DriverShell` (`lib/views/driver/driver_shell.dart`) shows the screen:

| State of the account | Stage | Screen |
|---|---|---|
| `suspended` is true (whatever else is true) | `suspended` | `suspended/suspended_screen.dart`: the reason, what happens meanwhile, support, documents and payments stay reachable |
| `PENDING_DOCUMENTS` or `REJECTED` | `documents` | `verification/verification_screen.dart`: the required documents, each with its state; a rejected one shows the admin's note and **Replace** |
| `UNDER_REVIEW` | `underReview` | The same screen in its "Under review" form, with **Check again** |
| `APPROVED`, `profileComplete` false | `setup` | `verification/approved_screen.dart` ("You're approved"), then the four steps in `setup/` (vehicle, price, schools and areas, home point). **Finish later** opens the tabs with a reminder card |
| `APPROVED`, `profileComplete` true | `active` | `driver_home.dart`: the tabs Today, Requests, Payments, Account, and the bell |

The stage is checked again when the app returns to the foreground and when
a verification alert arrives, so an approval shows up without signing in
again.

### Screens

| Screen | Folder under `lib/views/driver/` | Controller |
|---|---|---|
| Today: the two trips of the day with Start / Continue / View summary, who is absent, new requests, unpaid fees, links to My students, My route and "I can't drive" | `today/` | `DriverTodayController` |
| Requests: free seats per trip, approve (asks first), decline with a reason, earlier requests | `requests/` | `DriverRequestsController` |
| My students, with **Call parent**; My route, morning and afternoon, on the map | `students/` | `DriverStudentsController` |
| The trip: map, next-stop card, all stops, school drop-off checklist, afternoon handover with PIN, "No one at home", summary | `trip/` | `ActiveTripController`, `TripLocationController` |
| SOS: choose the type, hold 3 seconds, then the status with the emergency numbers and Cancel | `sos/` | `SosController` |
| Payments: fees of the month per student, payouts, payout details | `payments/` | `DriverEarningsController` |
| "I can't drive": reason, dates, which trips; then the status of the request | `leave/` | `DriverLeaveController` |
| My ratings | `ratings/` | `DriverRatingsController` |
| Account: My vehicle, Price & route, Documents, Payout bank, My students, My route, My ratings, account settings, password, language, help, sign out | `account/`, `verification/documents_screen.dart` | `DriverProfileController`, `DriverDocumentsController` |
| Alerts (the bell) | `alerts/` | `NotificationsController` |

### Running a trip

* Every action (start, board, not at stop, undo, drop off, no one at home,
  end) is one request, and the server answers with the whole trip. The
  screen shows what the server said, never what the app hoped.
* **Attendance is only recorded by a tap.** When the server sees the van
  near a stop it sends an arrival prompt; the app brings that stop forward
  and says "Arrival detected by GPS. Nothing is recorded until you tap."
* The trip reloads when a `ROSTER_CHANGED` event arrives (a parent reported
  an absence), after the socket reconnects and when the app returns to the
  foreground.
* A drop-off at home needs the adult who receives the child and the
  family's 4-digit PIN. The driver's phone never receives the PIN; the
  server checks it and a wrong one is refused with its message.
* The server refuses to end a trip while a student is waiting or on board
  and says how many; the app shows that sentence.
* Built for use in a vehicle: large buttons, one stop at a time, nothing to
  type while moving, and the SOS button stays on screen.

### Location sharing

`TripLocationController` sends the position to
`POST /api/driver/trips/{id}/location` about every 5 seconds while a trip is
in progress, and the pill at the top of the trip screen always says which of
these is true: sharing, weak signal, no position yet, switched off or not
allowed, cannot be sent, or simulated. Each problem has a notice that says
what parents see meanwhile and what to do.

> **Location is shared only while the app is open and on screen.**
> The app has no background service. When the driver switches to another
> app or locks the phone, the operating system pauses it and positions stop
> going out; parents then see "Updated … ago" and, after the server's limit,
> "Location unavailable". When the app comes back, sharing starts again by
> itself. For a real deployment the phone should stay in a holder with the
> screen on.
>
> **True background tracking is future work.** On Android it needs a
> foreground service with a permanent notification, the
> `FOREGROUND_SERVICE_LOCATION` and `ACCESS_BACKGROUND_LOCATION` permissions
> and Play Store approval for them; on iOS the "Always" permission and the
> location background mode.

### Demo: simulate driving

For a demonstration at a desk, the trip screen has **Demo: simulate
driving**. `RouteSimulator` (`lib/controllers/route_simulator.dart`, pure
Dart) then moves a pretend vehicle towards the next unfinished stop at
36 km/h, and its positions are sent exactly like real ones: parents and
admins see the van move, and the server sends its arrival prompts. While it
runs the pill says "Demo: simulated position", real GPS is off, and a
simulated position is never sent as a real one afterwards. Attendance still
has to be tapped.

### SOS

* The SOS button is on the trip screen all the time. It opens a screen; it
  sends nothing by itself.
* The driver chooses what is happening and **holds the button for
  3 seconds** (a screen reader's press-and-hold works too). Letting go
  earlier sends nothing. The alert carries the type and the last position.
* The status screen shows the timeline (sent, acknowledged, resolved or
  cancelled), buttons that call **1990**, **119** and **110**, and Cancel
  with a confirmation. It updates from `SOS_UPDATED` events and also asks
  the server every 10 seconds, in case an event was missed.
* If the app is closed and opened again during an open alert, it returns to
  the status screen.
* When the alert cannot be sent, a dialog says that it was NOT sent, why,
  and to call 1990 if anyone is hurt; the "Anyone hurt? Call 1990" button
  is on the same screen.

### "I can't drive"

The backend has no separate leave endpoint. The request is a support ticket
of the type `DRIVER_LEAVE` (`LeaveRequestInput.toTicketInput()` in
`lib/models/leave_request.dart`): the dates go into `dateFrom` / `dateTo`,
and the reason, the trips and the note into the message as three labelled
lines, which `LeaveDetails.fromTicket` reads back for the status screen.

---

## 6. Error and empty states

Nothing fails silently and no screen is left blank.

| Situation | What the user sees | Where |
|---|---|---|
| No internet, or the server cannot be reached | A banner above every screen, and a full-screen "No connection" with **Retry** where data could not load | `views/common/offline_banner.dart`, `ErrorState` in `views/common/state_views.dart` |
| The server took too long | "This is taking too long" with Retry | `ErrorState` |
| Server error (5xx) | "The server had a problem", the server's own message, Retry | `ErrorState` |
| Session expired (401) | One dialog, then the sign-in screen | `app.dart` |
| Account disabled (403 at sign-in) | Its own message, not "wrong password" | `SignInErrorBanner` in `views/auth/sign_in_screen.dart` |
| Too many attempts (429) | Its own message | `SignInErrorBanner` |
| A record that no longer exists, or an unknown address | The not-found screen with a way back | `NotFoundScreen` in `views/common/fallback_screens.dart`, `core/routing/app_router.dart` |
| A list that is loading, empty or failed | Skeleton, a designed empty state with the next step, or the error state; pull down to refresh | `AsyncBody` in `views/common/async_body.dart` |
| A refresh fails while data is on screen | The data stays; a strip on top says it could not be refreshed | `RefreshFailedStrip` |
| Invalid form input | A message under the field before anything is sent; the server's `fieldErrors` under the same fields afterwards | `core/utils/validators.dart`, `ServerErrors` in `views/common/app_text_field.dart` |
| Location permission denied, or location switched off | A card that explains it, a button that opens the right settings page, and placing the pin by hand | `views/common/location_help.dart`, `views/common/pick_location_screen.dart` |
| The bus position is old or missing | "Updated 2 min ago" or "Location unavailable", a greyed van, never "Live" | `views/parent/track/` |
| A bug nobody caught | "Something went wrong" with a way back, never Flutter's red screen | `main.dart`, `fallback_screens.dart` |

The driver side adds these:

| Situation | What the driver sees | Where |
|---|---|---|
| The connection is lost during a trip | The attendance buttons switch off and a "No connection" notice says why, with **Retry**. Nothing is queued to be sent later: what was not recorded is said to be not recorded. A tap that was already on its way ends in a dialog "... was not recorded" | `tripIsOffline` and `attemptOnTrip` in `views/driver/trip/trip_actions.dart`, `stop_panel.dart`, `handover_screen.dart`, `school_drop_off_screen.dart` |
| Location permission refused, or blocked for good | The pill says "Location is not shared"; a notice says which it is, with **Try again** (asks for the permission) or **Open settings** (the app's settings page when it is blocked). The trip can still be run by hand | `views/driver/trip/sharing_pill.dart`, `views/common/location_help.dart` |
| Location switched off on the phone | "Location is switched off", with **Open settings** leading to the phone's location settings | the same |
| No GPS position yet, or a weak signal | "No GPS position yet" with **Try again**, or "Weak GPS signal · ±80 m" and the advice to tap the buttons at each stop | the same |
| The position cannot be sent | "Location is not being sent": parents see the last one that arrived; the app tries again every few seconds | the same |
| A document is too large, of the wrong type or empty | Refused on the phone before anything is sent, with the file's name and what to choose instead | `controllers/document_rules.dart`, `views/driver/verification/document_list.dart` |
| The server refuses a document anyway | "The document was not uploaded" with the server's message (413 too large, 400 wrong type) | `document_list.dart` |
| A document was rejected | "Your documents were not accepted", the rejected document marked "Rejected" with the admin's note and **Replace**; then "Send again for review" | `views/driver/verification/` |
| The account is not verified yet | Only the verification screen is reachable; the tabs are not built | `DriverShell` |
| The account is suspended | The suspended screen with the reason; support, documents and payments stay reachable | `views/driver/suspended/suspended_screen.dart` |
| The bus is full | A warning on the request before the tap; if approval is tried, "The seat was not approved" with the server's reason, and the seats are loaded again | `views/driver/requests/request_card.dart` |
| A wrong handover PIN | "The handover was not recorded" with the server's message; the child stays on board and the PIN can be typed again | `views/driver/trip/handover_screen.dart` |
| Nobody is at home | A confirmation, then the steps to follow (call the parent, keep the child on board, continue, come back); the parent is told at once | `views/driver/trip/handover_outcome.dart` |
| A trip cannot start or end | "The trip could not be started" / "The trip cannot end yet" with the server's reason (another trip is running, students still on board ...) | `views/driver/trip/trip_actions.dart` |
| An SOS cannot be sent or cancelled | "The alert was NOT sent" with the reason and "If anyone is hurt, call 1990 now."; "The alert could not be cancelled" with the reason | `views/driver/sos/` |
| No trips today, no students, no route, no requests, no payouts, no ratings | A designed empty state that says what happens next | each tab |

The words for each kind of error are in one place:
`lib/core/errors/error_messages.dart`.

---

## 7. Languages

English, Sinhala and Tamil, switched while the app is running. The choice is
saved on the device and sent to the account (`PUT /api/auth/me`), so a new
phone starts in the same language.

It works like gettext: the **English sentence is the key**.

```dart
Text(context.tr('Mark absent'))
Text(context.tr('Pay {amount}', {'amount': Fmt.money(invoice.amount)}))
```

* The tables are `lib/core/localization/strings_si.dart` and `strings_ta.dart`.
  A sentence that is not in a table is shown in English.
* English is complete. Sinhala and Tamil cover the navigation, buttons,
  status labels, main headings, form labels, empty states and error titles
  of the parent side, and the navigation, buttons, status labels, main
  headings and error-dialog titles of the driver side. Longer explanations
  on the driver side are still in English. List what is still shown in
  English with:

  ```
  dart run tool/translation_report.dart si
  dart run tool/translation_report.dart ta
  ```

* **The Sinhala and Tamil texts were written by the development team and
  must be reviewed by a native speaker before release.** This matters most
  for the safety words of the driver side (SOS, handover).
* Messages that come from the server are shown as the server sent them.
* Dates, weekday names and money are formatted in English in every language
  (`lib/core/formatters/formatters.dart`), in Asia/Colombo time and LKR.
* The bundled typeface (Plus Jakarta Sans) has no Sinhala or Tamil letters;
  those are drawn with the phone's own font.

`test/core/localization_test.dart` fails when a key in a table no longer
matches a sentence in the code, loses a `{placeholder}`, exists in only one
of the two tables, or when one of the required labels (navigation, main
buttons, status labels, error headings, for both roles) has no translation.

---

## 8. The map

Every map in the app is the one widget `AppMap`
(`lib/views/common/app_map.dart`). Screens only use the app's own types
(`GeoPoint`, `MapPin`, `AppMapController`), never the map package.

It draws **OpenStreetMap** tiles with the `flutter_map` package: no API key
and no billing account are needed, which suits a university project.
OpenStreetMap's public tile server is for light use; a production release
should use a paid tile provider or its own server (change `mapTileUrl` in
`app_config.dart`).

**Switching to Google Maps** means rewriting that one file with
`google_maps_flutter`, keeping the same constructor and the same three
types, and adding the API key to `AndroidManifest.xml` and `AppDelegate`.
No screen has to change.

---

## 9. Platform notes

**Android** (`android/app/src/main/AndroidManifest.xml`)

* Permissions: `INTERNET`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`.
  There is no background-location permission, on purpose (see
  [Location sharing](#location-sharing)).
* Plain `http` is allowed **only in debug builds**
  (`android/app/src/debug/AndroidManifest.xml`), because local development
  talks to `http://10.0.2.2:8085`. The main manifest does not allow it, so a
  release build needs an `https` server address.
* Documents are chosen with the system's file chooser (`file_picker`), which
  needs no storage permission.

**iOS** (`ios/Runner/Info.plist`)

* The location usage descriptions are filled in.
* iOS blocks plain `http` to another computer. For local development on an
  iPhone, serve the backend over `https` or add a temporary App Transport
  Security exception for your own address. None is added here on purpose.

**Web**

* The page is phone width, centred.
* Open it from `localhost` (see [Run it](#1-run-it)). Where secure storage is
  not available, the session lasts until the tab is closed.
* The browser asks for the location permission itself; a desktop browser's
  position is rough, so the driver's pill will often say "Weak GPS signal".
  Use **Demo: simulate driving** for a demonstration in a browser.

---

## 10. Known limits

* **Location is shared in the foreground only.** While a trip runs, the
  driver's app must stay open and on screen; background tracking needs an
  Android foreground service and is future work (see
  [Location sharing](#location-sharing)).
* **Push notifications are not included.** Alerts arrive live while the app
  is open and are listed under Alerts; nothing is delivered while it is
  closed. Account > Notifications says so.
* **Nothing is stored for later sending.** Without a connection, attendance
  cannot be recorded; the app says so instead of pretending. An offline
  queue would need rules for conflicts with the server and is not built.
* **Payments are a demonstration**, like the backend's. The checkout never
  asks for a card number and is labelled as a demo.
* **"Forgot your password?"** explains how to get help; the backend has no
  password-reset endpoint.
* **Voice input** (in the driver designs) is not included; the text
  assistant under Help & support is used instead.
* The SOS screen cannot show a "standby van arranged" step and the app has
  no "Call NovaSys admin" button, because the API has no such stage and no
  support phone number. A leave request cannot be cancelled from the app
  for the same reason (no endpoint); the screen says to contact support.
* Translations need a native-speaker review (see [Languages](#7-languages)).
* The Android and iOS builds were not produced on the development machine
  (it has no Android SDK and no Xcode), so nothing was tried on a real
  phone: GPS, the dialler and the file chooser are covered by tests with
  fakes only. `flutter analyze`, `flutter test`, the live contract tests
  and `flutter build web` were run.

---

## 11. Conventions and adding a feature

### Where things go

* Parent screens are in `lib/views/parent/<feature>/`, driver screens in
  `lib/views/driver/<feature>/`, anything both use in `lib/views/common/`.
* Controllers are registered in `lib/providers.dart`: in
  `sharedSessionControllers`, `parentControllers` or `driverControllers`.
  They are created when a user signs in and thrown away at sign-out. Where
  one controller is handed to another, it must come first in the list.
* API classes and device services are registered in `appProviders` in the
  same file.

### Shared widgets (`lib/views/common/`)

| File | What it gives you |
|---|---|
| `app_top_bar.dart` | `AppPage` (top bar, body, pinned bottom button), `AppTopBar`, `BottomBar` |
| `async_body.dart` | `AsyncBody`: skeleton, error with Retry, empty state, pull to refresh, from a controller's `loading / loaded / error` |
| `state_views.dart` | `EmptyState`, `ErrorState`, `ScrollableFill` |
| `skeleton.dart` | `SkeletonBox`, `SkeletonCard`, `SkeletonList` |
| `buttons.dart` | `PrimaryButton` (with `busy`), `SecondaryButton`, `SquareIconButton` |
| `call_button.dart` | The "Call" button and `placeCall`, which says so when the phone cannot dial |
| `app_text_field.dart` | `AppTextField`, `PickerField`, and the `ServerErrors` mixin that puts the server's `fieldErrors` under the fields |
| `app_card.dart` | `AppCard`, `HeroCard`, `SectionHeader`, `DetailRow` |
| `status_chip.dart` | `StatusChip`, `InfoBanner`, `DemoBadge`, `StatusTone` |
| `choices.dart` | `InitialsAvatar`, `OptionTile`, `ChoicePill`, `SegmentedTabs`, `NavRow` |
| `progress_steps.dart` | `ProgressStep`: one step of a "what happens next" list (a seat request, a leave request, an SOS alert), with an icon as well as a colour |
| `review_tile.dart` | `StarRow`, `ReviewTile`: one rating with its stars and comment |
| `dialogs.dart` | `confirmDialog`, `messageDialog`, `showSuccessSnack`, `showErrorSnack`, `showApiErrorSnack` |
| `app_map.dart` | `AppMap`, `MapPin`, `AppMapController`: the only map widget |
| `pick_location_screen.dart` | Placing a pin on the map: a child's pickup point, a driver's home point |
| `location_help.dart` | `LocationProblemCard`: permission denied, location off |
| `offline_banner.dart`, `fallback_screens.dart` | Already wrapped around every screen; nothing to do |
| `load_on_start.dart` | `LoadOnStart` mixin: load a screen's data just after it opens |
| `error_text.dart` | `context.errorTitle(error)`, `context.errorMessage(error)` |
| `alerts/`, `support/`, `account/` | The alerts list, Help & support, tickets, the assistant, edit profile, change password, language, legal pages: used by both roles |

Colours, spacing and text styles come from `lib/core/theme/`
(`context.palette`, `AppSizes`, `Theme.of(context).textTheme`). Do not write
colour values in screens; both themes depend on the palette.

### Shared services (`lib/services/`)

| File | Notes |
|---|---|
| `api_client.dart` | `get / post / put / delete`, plus `upload` (multipart, for driver documents) and `download` (files that need the token). All failures are `ApiException`. |
| `realtime_service.dart` | `subscribeTripEvents` for a parent, `subscribeTripDriverEvents(tripId, ...)` for `ROSTER_CHANGED`, `ARRIVAL_PROMPT`, `SOS_*`; a reconnect is reported so controllers reload. |
| `location_service.dart` | `currentPosition()` asks for permission and reports `serviceOff / denied / deniedForever / unavailable`; `positionStream()` gives continuous fixes with speed, heading and accuracy. |
| `file_picker_service.dart` | Opens the system's file chooser and reads the chosen file. |
| `token_storage.dart`, `preferences_store.dart`, `connectivity_service.dart`, `launcher_service.dart` | Nothing role-specific. `LinksController.call(phone)` opens the dialler. |

### Conventions

1. A view never calls a service. It watches a controller and calls its methods.
2. A controller extends `BaseController`. Loading goes through `runLoad`,
   user actions through `runAction`, which also stops a double tap.
   An action returns an `ActionResult`; the view decides what to show.
3. A controller takes its services through the constructor
   (`required this._api`, passed as `api:`), so a test can hand it a `FakeApi`.
   Anything that depends on time takes a `clock` too.
4. Models are immutable, have `fromJson` and `toJson`, and read JSON with the
   helpers in `lib/models/json.dart` so a missing field never throws. Enums
   keep the server's text in `wire` (`lib/models/enums.dart`); an unknown
   value becomes `null` instead of a crash.
5. Every sentence on screen goes through `context.tr('...')`, written as one
   string literal. Labels for enum values are in
   `lib/core/localization/labels.dart`.
6. Dates and money go through `Fmt` (`lib/core/formatters/formatters.dart`).
   Times are Asia/Colombo wherever the phone is.
7. Screens are opened by name: `Navigator.of(context).pushNamed(Routes.x, arguments: ...)`.
8. Every data screen handles loading, empty and error; use `AsyncBody`.
9. Material widgets are imported from `package:material_ui/material_ui.dart`.
10. Accessibility: a status is always said in words, not only in colour;
    anything that can be tapped is at least 48 px high; a custom
    `Semantics(label: ..., excludeSemantics: true)` around a button must
    also be given `onTap:`, otherwise a screen reader can read the button
    but not press it.

### Adding a feature, step by step

Example: the driver's list of seat requests, as it was built.

1. **Model**: `lib/models/driver_requests.dart` with `fromJson` / `toJson`.
2. **Service**: `lib/services/driver_requests_api.dart` with one method per
   endpoint, each returning models.
3. **Register the service** in `appProviders` (`lib/providers.dart`).
4. **Controller**: `lib/controllers/driver_requests_controller.dart`
   extending `BaseController`, with `load()` and one method per action.
5. **Register the controller** in `driverControllers` (`lib/providers.dart`).
6. **View**: the screen under `lib/views/driver/requests/`, built from the
   shared widgets, with `AsyncBody` for its states.
7. **Route**: when the screen is opened by name, add the name to `Routes`
   **and to `Routes.all`** (`lib/core/routing/routes.dart`) and a `case` in
   `lib/core/routing/app_router.dart`.
8. **Texts**: add the new sentences to `strings_si.dart` and `strings_ta.dart`.
9. **Tests**: capture the endpoint's real answer (add it to
   `tool/capture_fixtures.ps1`), add a parsing test, a controller test with
   `FakeApi` for the loading / success / error / empty paths, and add the
   screen to `allScreens()` in `test/app/every_screen_test.dart` (that test
   fails until every name in `Routes.all` is listed). Add the endpoint to
   the contract test in `test/live`.
