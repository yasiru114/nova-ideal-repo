# NovaSys architecture

NovaSys has three programs. Each one is organised as Model-View-Controller (MVC), and they talk to each other
only through the backend's REST API and WebSocket feed.

```
 Mobile app (Flutter)            Admin console (JavaScript)
 parents and drivers             administrators
        |  REST (JSON) + STOMP over WebSocket  |
        +-------------------+------------------+
                            |
                  Backend (Java 21, Spring Boot)
                            |
                  Database (PostgreSQL; H2 file database for local development)
```

| Program | Folder | Language | Purpose |
|---|---|---|---|
| Backend | `backend/` | Java 21, Spring Boot 3.5 | Business rules, security, data, real-time feed |
| Admin console | `admin-web/` | JavaScript (ES modules), Vite | Web dashboard for administrators |
| Mobile app | `mobile/` | Dart, Flutter | One app with a Parent side and a Driver side |

## 1. Backend: Spring MVC in layers

A request passes down through the layers and the answer comes back up. Each layer only talks to the one below.

```
HTTP request
   |
   v
security      JwtAuthFilter checks the token; SecurityConfig checks the role for the URL
   |
   v
controller    the "C": reads the request, validates the body, calls one service method
   |
   v
service       business rules and transactions
   |
   v
repository    Spring Data JPA interfaces; turn method calls into SQL
   |
   v
model         the "M": JPA entities mapped to database tables
   ^
   |
dto           the "V": the JSON shape sent back. A REST API has no HTML view;
              the JSON representation plays that role and the client apps draw it.
```

| Package (`lk.novasys.`) | Files | Role in MVC |
|---|---|---|
| `controller` | 9 | **Controller.** `AuthController`, `CommonController`, `ParentController`, `DriverController`, three admin controllers, `LiveLocationController` (WebSocket). No business logic. |
| `service` | 25 | Business logic used by controllers: trips, attendance, absences, routes, tracking and geofencing, billing, assignments, support, SOS, reports, notifications. |
| `repository` | 27 | Data access for the model. |
| `model` (+ `model.enums`) | 57 | **Model.** Entities such as `Student`, `Driver`, `Trip`, `Attendance`, `TransportAssignment`, `Invoice`. |
| `dto` | 9 | **View.** Request and response records, with validation annotations on requests. |
| `security` | 6 | JWT issue and check, the request filter, WebSocket authentication and subscription rules. |
| `config` | 5 | Security rules, WebSocket setup, typed settings, API docs, demo data. |
| `exception` | 3 | One error format for every failure (`GlobalExceptionHandler`). |
| `util` | 3 | Haversine distance, text helpers, the clock. |

### One request end to end: a driver marks a student as boarded

1. The driver app sends `POST /api/driver/trips/12/students/5/board` with its bearer token.
2. `JwtAuthFilter` verifies the token and loads the account; `SecurityConfig` requires the DRIVER role for
   `/api/driver/**`.
3. `DriverController.board` passes the signed-in user id, trip id and student id to `TripService.board`.
4. `TripService.board`, inside one transaction: checks that the trip belongs to this driver and is in
   progress; loads the `Attendance` row through `AttendanceRepository`; refuses unless its status is
   `EXPECTED`; sets `BOARDED` and the time; asks `NotificationService` to notify the parent.
5. `TripService` maps the entities to a `TripDetailDto` and the controller returns it as JSON.
6. After the transaction commits, `RealtimePublisher` pushes the notification to the parent's phone over
   WebSocket.
7. If a rule is broken, the service throws `ApiException` and `GlobalExceptionHandler` returns the standard
   error body with the right HTTP status.

## 2. Admin console: MVC in plain JavaScript

| Folder (`admin-web/src/`) | Role |
|---|---|
| `models/` | **Model.** One module per domain. Calls the HTTP client and shapes data. Never touches the page. |
| `views/` | **View.** Builds the page from the data it is given and reports user actions through callbacks. Never calls the API. |
| `controllers/` | **Controller.** One per page. Loads from models, hands data to its view, reacts to the view's events, cleans up on leaving. |
| `core/` | Router, HTTP client, session store, real-time client, formatters, DOM helpers. |

A test (`tests/architecture.test.js`) fails the build if a view imports a model or a model touches the DOM.
Details and a worked example are in [admin-web/README.md](../admin-web/README.md).

## 3. Mobile app: MVC in Flutter

| Folder (`mobile/lib/`) | Role |
|---|---|
| `models/` | **Model.** Plain Dart classes for the API data. |
| `views/` | **View.** Screens and widgets, under `auth`, `parent`, `driver` and `common`. No HTTP and no JSON. |
| `controllers/` | **Controller.** One `ChangeNotifier` per feature: holds the screen state, calls services, tells the views to redraw. |
| `services/` | Data access used by controllers: API client, token storage, real-time client, location. |
| `core/` | Theme, configuration, formatters, languages, error types, routing. |

A test (`test/core/architecture_test.dart`) enforces the same import rules. Details and worked examples are
in [mobile/README.md](../mobile/README.md).

## 4. Security

| Concern | How it is handled |
|---|---|
| Passwords | Stored only as BCrypt hashes. Rule: 8 to 72 characters with a letter and a number. |
| Sessions | Stateless JWT (HMAC-SHA256), 7 days. The secret comes from the `JWT_SECRET` environment variable; the server refuses to start without one outside the dev profile. |
| Revocation | The account is re-read on every request, so a disabled account loses access at once. Changing the password increases the account's token version, which invalidates every earlier token. |
| Role-based access | Checked on the server for every URL: `/api/admin/**` ADMIN, `/api/parent/**` PARENT, `/api/driver/**` DRIVER. Hiding a button in an app is never the control. |
| Ownership | Every parent query is filtered by the signed-in parent, every driver query by the signed-in driver. Another family's record answers 404. |
| Privacy of location | A parent can only subscribe to the WebSocket topic of a trip that carries their own child, and the tracking endpoint returns only their own child's stops. |
| Handover PIN | Sent only to the owning parent. Drivers and admins never receive it; the driver types what the adult says and the server compares. |
| Brute force | Five failed sign-ins lock that identifier for 15 minutes. Unknown account and wrong password give the same message. |
| Uploads | PDF, JPG or PNG up to 5 MB; the file's first bytes must match its type; stored outside the web root under generated names; served only with a valid token. |
| Data integrity | Seat allocation and daily trip creation lock the driver's row, so a vehicle cannot be overbooked and trips cannot be duplicated. Unique constraints back this up. Attendance rows carry a version, so two simultaneous taps cannot both succeed. |
| Audit | Exceptional reassignments are written to an audit table with the reason and the administrator; other important actions go to the activity log. |
| Browser | The admin console sets all dynamic text through `textContent`; a test fails if raw HTML insertion is introduced. |

## 5. Where each requirement of the report is implemented

| Requirement | Backend | Client |
|---|---|---|
| Registration, sign-in, roles | `AuthService`, `security` | Both apps' sign-in; role decides the interface |
| Children, schools, pickup points | `StudentService` | Parent: My children, Add a child |
| Find a verified driver, request a seat | `DriverService.search`, `TransportRequestService` | Parent: Find a driver; Driver: Requests |
| Permanent student-to-bus assignment | `AssignmentService` | Shown to parent and driver; admin: Assignments |
| Exceptional reassignment with audit | `AssignmentService.reassign`, `AssignmentAudit` | Admin: Students, Assignments > Audit trail |
| Driver documents and verification | `DriverService`, `AdminService`, `FileStorageService` | Driver: Verification; Admin: Verification |
| Suspend and reinstate drivers | `AdminService` | Admin: Drivers; Driver: suspended screen |
| Vehicles and seat capacity | `DriverService.saveVehicle`, seat checks in `AssignmentService` | Driver: My vehicle; Admin: Drivers |
| Daily morning and afternoon trips | `TripService.ensureTrips`, `ScheduledJobs` | Driver: Today |
| Boarding and drop-off attendance | `TripService` | Driver: Active trip |
| Absence reporting with cutoff | `AbsenceService` | Parent: Mark absent |
| Routes and absence-based updates | `RouteService` (nearest-neighbour over Haversine distances) | Driver: My route, Active trip; Admin: Routes |
| Live GPS tracking | `TrackingService`, `RealtimePublisher`, WebSocket | Driver shares; Parent: Track; Admin: Live trips |
| Geofencing and arrival prompts | `TrackingService`, `GeofenceService`, `GeoUtils` | Driver: arrival prompt; Parent: "bus is near" alert |
| Stale location shown as last update | `TrackingDto.stale`, `secondsSinceUpdate` | Parent: Track ("Updated n min ago") |
| Notifications | `NotificationService`, `PushGateway` (FCM, optional) | Alerts in both apps and the admin bell |
| Fees, simulated payments, receipts | `BillingService` | Parent: Payments |
| Driver earnings and settlements | `BillingService` | Driver: Payments; Admin: Payments > Settlements |
| Complaints, service requests, chatbot | `SupportService` | Help and support; Admin: Support desk |
| Ratings and feedback | `SupportService.rate` | Parent: Trip and attendance; Driver: Ratings |
| SOS emergencies | `SosService` | Driver: SOS; Admin: Live trips |
| Statistics and reports | `AdminService.dashboard`, `ReportService` | Admin: Overview, Reports (CSV) |
| Activity log | `ActivityLogService` | Admin: Activity log |

## 6. Decisions that differ from the interim report

| Report | Built | Why |
|---|---|---|
| Flutter Web admin dashboard | JavaScript admin console | Requested by the project owner. |
| Sign-in by SMS code | Mobile number or email with a password | An SMS gateway is a paid service; the report's own requirements also specify password hashing. |
| Google Maps and Google Routes API | OpenStreetMap tiles; straight-line distances with a nearest-neighbour order | Works without an API key or billing account. The map is behind one widget in each app and the distance function is one method (`RouteService.distance`), so both can be switched. |
| Separate Complaint and ServiceRequest screens | One list of "tickets" in the apps | The tables stay separate, as in the class diagram; the API presents them together. |
| Subscription entity | Plan and monthly fee stored on the assignment | A student's seat and their subscription always begin and end together. |
