# NovaSys - Smart School Transport Management System

IS 2901 Software Development Project. NovaSys connects parents, school-van drivers and administrators:
parents follow the van live and report absences, drivers run trips and record attendance, and
administrators verify drivers and oversee the service.

| Part | Folder | Built with | For |
|---|---|---|---|
| Backend API | [backend/](backend/) | Java 21, Spring Boot 3.5, Spring Security (JWT), Spring Data JPA, WebSocket (STOMP) | Everything |
| Admin console | [admin-web/](admin-web/) | JavaScript (ES modules), Vite, Leaflet | Administrators |
| Mobile app | [mobile/](mobile/) | Flutter (Dart) | Parents and drivers, one app |

All three follow MVC. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Quick start (Windows PowerShell, from this folder)

```powershell
# 1. Backend: http://localhost:8085 with demo data (first run builds it, a few minutes)
.\start-backend.cmd

# 2. Admin console, in a second window: http://localhost:5173
cd admin-web ; npm install ; npm run dev

# 3. Mobile app in a browser, in a third window: http://localhost:8090
node scripts\serve-mobile-web.mjs
```

| Sign in as | With | Password |
|---|---|---|
| Administrator (admin console) | `admin@novasys.lk` | `Admin@123` |
| Parent (mobile app) | `0771234567` | `Parent@123` |
| Driver (mobile app) | `0712345001` | `Driver@123` |

These are demo accounts created only by the development profile. More accounts, a step-by-step
walk-through of every feature, the automated tests and the list of error screens are in
**[docs/TESTING.md](docs/TESTING.md)**.

## Documents

| Document | What it covers |
|---|---|
| [docs/TESTING.md](docs/TESTING.md) | How to run and test everything |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | MVC in each part, security, where each requirement is implemented |
| [docs/CLIENT_GUIDE.md](docs/CLIENT_GUIDE.md) | Rules a client app must follow: errors, statuses, real-time events |
| [docs/API.md](docs/API.md) | Every endpoint and data shape (generated from the running backend) |
| [docs/schema.sql](docs/schema.sql) | The database tables (generated from the entities) |
| [admin-web/README.md](admin-web/README.md), [mobile/README.md](mobile/README.md) | Each client in detail |

## Features

**Parents:** register children with school and pickup point; find verified drivers by distance, rating or
price; request a seat; live map with arrival estimate; alerts when the van is near and when the child
boards or is dropped off; report or withdraw an absence before the cutoff; attendance calendar; monthly
invoice with simulated payment and receipts; rate the driver; complaints, service requests and a help
assistant; a list of adults allowed to receive the child.

**Drivers:** upload verification documents; set up vehicle, price, schools and home point; accept or decline
seat requests within seat capacity; today's morning and afternoon trips; ordered route that leaves out
absent students; board, drop-off and not-at-stop with undo; handover at home to a named adult; turn-by-turn road directions in the shortest stop order; live location
sharing with arrival prompts; SOS; earnings and payouts; request leave.

**Administrators:** dashboard; live map of running trips; acknowledge and resolve SOS alerts; verify, suspend
and reinstate drivers; manage vehicles, schools and routes; reassign students with an audit trail; invoices,
reminders and driver settlements; support desk; reports with CSV export; broadcast notifications; activity log.

## Configuration (backend)

| Environment variable | Default | Meaning |
|---|---|---|
| `PORT` | `8085` | HTTP port |
| `DB_URL`, `DB_USERNAME`, `DB_PASSWORD` | local PostgreSQL `novasys` | Database for the default profile |
| `JWT_SECRET` | none | Required outside the dev profile; at least 32 random characters |
| `CORS_ORIGINS` | `http://localhost:*` | Browser origins allowed to call the API |
| `SEED_DEMO_DATA` | `false` | Create the demo data in an empty database |
| `TRIPS_ON_WEEKENDS` | `false` | Generate trips on Saturday and Sunday |
| `API_DOCS_ENABLED` | `false` | Serve Swagger UI and the OpenAPI description |
| `UPLOAD_DIR` | `./uploads` | Where driver documents are stored |
| `FCM_ENABLED`, `FCM_CREDENTIALS` | `false` | Firebase push; path to the service-account file |

Business settings such as absence cutoffs, geofence radii and the commission rate are in
[backend/src/main/resources/application.yml](backend/src/main/resources/application.yml).

### Running with PostgreSQL

The `dev` profile needs no database. To use PostgreSQL as in the project report:

```powershell
docker compose up -d                                   # starts PostgreSQL 16 on localhost:5432
$env:JWT_SECRET = "<at least 32 random characters>"
$env:SEED_DEMO_DATA = "true"                           # optional
cd backend ; java -jar target\novasys-backend-1.0.0.jar
```

## What is not done, and what was not tested

- **PostgreSQL was not tested.** The machine this was built on has no PostgreSQL or Docker, so every test
  ran on the H2 file database in PostgreSQL-compatibility mode. Run the backend against PostgreSQL and
  repeat `scripts\smoke-test.mjs` before relying on it.
- **Android and iOS builds were not compiled** (no Android SDK or Xcode here). The mobile app was verified
  by its automated tests and as a web build in Microsoft Edge. Real GPS, the phone dialler and the file
  chooser on a phone are therefore untested.
- **Maps and routing use OpenStreetMap, not Google Maps.** Stop order uses straight-line distances with a
  nearest-neighbour rule, so distances and arrival estimates are approximate. Google Maps and the Google
  Routes API need an API key and a billing account; the switch points are described in ARCHITECTURE.md.
- **Push notifications are in-app only.** The backend can send through Firebase when configured, but that
  path is untested and the mobile app has no Firebase client, so alerts arrive only while the app is open.
- **Payments are simulated.** No payment provider is contacted.
- **Location is shared only while the driver app is open** in the foreground. Background tracking needs an
  Android foreground service.
- **Sign-in uses a password, not an SMS code**, and there is no self-service password reset.
- **English only.** The language choice was removed at the project owner's request.
- **Driver leave** is a support request that an administrator handles by reassigning students; there is no
  automatic substitute-driver workflow.
- **One server instance is assumed:** the failed-sign-in counter and the WebSocket broker are in memory.
