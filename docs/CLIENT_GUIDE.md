# NovaSys client integration guide

What a client application (the Flutter mobile app, the JavaScript admin dashboard) needs to know that the
endpoint list in [API.md](API.md) does not say. Read both.

## 1. Running the backend locally

```
cd backend
mvnw.cmd spring-boot:run "-Dspring-boot.run.profiles=dev"
```

It listens on `http://localhost:8085`, uses a local file database, and loads demo data on first start.

| Role | Sign in with | Password |
|---|---|---|
| Admin | `admin@novasys.lk` | `Admin@123` |
| Parent (two children, assigned) | `+94771234567` or `0771234567` | `Parent@123` |
| Parent (overdue invoice) | `+94771234568` | `Parent@123` |
| Parent (child waiting for a seat) | `+94771234570` | `Parent@123` |
| Driver (verified, 4 students, pending request) | `+94712345001` | `Driver@123` |
| Driver (verified, 1 student) | `+94712345002` | `Driver@123` |
| Driver (under review) | `+94712345003` | `Driver@123` |
| Driver (suspended) | `+94712345005` | `Driver@123` |
| Driver (documents not yet uploaded) | `+94712345006` | `Driver@123` |

## 2. Authentication

- `POST /api/auth/login` with `{ identifier, password }`. `identifier` is a mobile number or an email.
- The response has `token` (a JWT, valid for 7 days) and `user`. Send `Authorization: Bearer <token>`.
- `user.role` is `PARENT`, `DRIVER` or `ADMIN` and decides which part of the app to show.
- For drivers, `user.verificationStatus` and `user.suspended` decide which driver screens are available.
- Admin accounts cannot be registered through the API.
- Password rule: 8 to 72 characters with at least one letter and one number.
- `PUT /api/auth/password` returns the same shape as sign-in, with a **new token**. Changing the password
  signs out every other device: all older tokens, including the one used for the request, stop working.
  Store the new token straight away.
- `PUT /api/auth/me`: leave `email` out to keep the current email; send an empty string to remove it.
- There is no self-service password reset (it would need an SMS or email gateway). A user who forgets the
  password must contact an administrator.

### Notification links

`NotificationDto.refType` and `refId` say what a notification is about, so the app can open the right screen:

| `refType` | `refId` is | Open |
|---|---|---|
| `Trip` | trip id | Tracking (parent) or the trip (driver) |
| `Invoice`, `Payment`, `Payout` | that record's id | Payments |
| `TransportRequest`, `Assignment` | that record's id | Requests / the child's driver |
| `Absence` | absence id | Today's trips (driver) |
| `COMPLAINT`, `SERVICE_REQUEST` | ticket id; the ticket ref is `C-<id>` or `S-<id>` | That ticket |
| `Sos` | alert id | Live trips (admin) or the SOS screen (driver) |
| `Driver`, `Student`, `Rating` | that record's id | The matching profile |

## 3. Errors

Every failure returns `{ timestamp, status, error, message, path, fieldErrors? }`. `message` is safe to show
to the user as it is.

| Status | Meaning | What the client should do |
|---|---|---|
| 400 | Invalid input or a business rule such as a passed cutoff | Show `message`; show `fieldErrors[field]` under each field |
| 401 | Missing, expired or revoked token, or wrong password at sign-in | Outside sign-in: clear the session and go to sign-in with "Your session has expired" |
| 403 | Signed in but not allowed (wrong role, suspended driver, disabled account) | Show `message`; do not retry |
| 404 | Not found, or the record belongs to someone else | Show a "not found" state |
| 409 | Conflict with current state (already paid, already boarded, bus full) | Show `message`, then reload the screen's data |
| 413 | Upload larger than 5 MB | Show `message` |
| 429 | Too many failed sign-ins | Show `message` (it says how long to wait) |
| 5xx or no response | Server or network problem | Show an error state with a Retry button |

## 4. Status values and their flow

- Driver verification: `PENDING_DOCUMENTS` -> `UNDER_REVIEW` -> `APPROVED` or `REJECTED` (a rejected driver
  uploads again and resubmits). `suspended` is a separate flag set by an admin.
- Transport request: `PENDING` -> `APPROVED` | `REJECTED` | `CANCELLED`.
- Assignment: `ACTIVE` -> `ENDED`. A student has at most one `ACTIVE` assignment.
- Trip: `SCHEDULED` -> `IN_PROGRESS` -> `COMPLETED`; `CANCELLED` if it was never operated.
- Attendance: `EXPECTED` -> `BOARDED` -> `DROPPED_OFF`. Also `ABSENT` (reported by the parent) and
  `NO_SHOW` (the driver could not find the child). `undo` returns `BOARDED` or `NO_SHOW` to `EXPECTED`.
- Invoice: `UNPAID` -> `PAID`, or `UNPAID` -> `OVERDUE` -> `PAID`.
- SOS: `ACTIVE` -> `ACKNOWLEDGED` -> `RESOLVED`; `CANCELLED` by the driver.
- Ticket: `OPEN`, `IN_PROGRESS`, `RESOLVED`, `REJECTED`, `CLOSED`.
- Trip plan (`TripPlan`): `BOTH`, `MORNING`, `AFTERNOON`. Used for a subscription and for an absence's scope.

## 5. Business rules the screens must reflect

- **Absences** can be reported or withdrawn until 06:00 (morning trip) and 11:00 (afternoon trip) on the day,
  Asia/Colombo time. The exact times come from `GET /api/settings`. `AbsenceDto.canCancel` says whether an
  absence can still be withdrawn. An absence never releases the seat.
- **Trips**: `GET /api/driver/trips/today` creates today's trips if needed and returns them. A trip can be
  started only by a verified, non-suspended driver, only today, and only when no other trip is running.
  It can be completed only when nobody is still `EXPECTED` or `BOARDED`.
- **Trip detail** (`TripDetailDto`): `roster` is the student list; `stops` is the ordered route for that day
  with absent students already removed; `stops[].done` marks finished stops. Every attendance action
  returns the updated `TripDetailDto`, so the screen can be refreshed from the response.
- **Morning trip**: every home pickup first, then the schools. **Afternoon trip**: every school first, then
  the home drop-offs. Within each of those two phases the server puts the stops in the order with the
  least total road distance (see section 5a). The order is fixed when the trip starts.
- **Afternoon home drop-off**: `POST .../drop-off` with `{ receivedBy }`, the name of the adult who received
  the child (normally chosen from the child's pickup people). There are no PINs.
  If nobody is home the driver calls `.../handover-issue` and the child stays on board.
- **Location**: while a trip is `IN_PROGRESS` the driver app posts a fix every few seconds, either to
  `POST /api/driver/trips/{id}/location` or over WebSocket. The response lists `prompts`: stops the vehicle
  has just reached, so the app can ask the driver to confirm attendance. Attendance is never set from GPS.
- **Parent tracking** (`GET /api/parent/students/{id}/tracking`): `live` is true while fresh fixes arrive.
  When `stale` is true show "Updated n minutes ago" using `secondsSinceUpdate` and the last known position;
  never present a stale position as live. `statusText` is a ready-made sentence for the status card.
  `stops` contains only that child's own home stop and school.
- **Payments are simulated** (demo checkout). `GET /api/parent/payment-options` returns what to offer:
  the three methods (`CARD`, `ONLINE_BANKING`, `MOBILE_WALLET`), the banks and wallets to choose from
  (`methods[].providers`), a notice, and two test cards (one approved, one declined).
  `POST /api/parent/invoices/{id}/pay` takes `{ method, cardLast4?, provider?, simulateFailure? }`:
  - `CARD` needs `cardLast4`. The app collects a card number in a dummy form but **keeps it on the device
    and sends only the last four digits**. A card ending `0002` is declined.
  - `ONLINE_BANKING` and `MOBILE_WALLET` need `provider`, one of the names from the options.
  - `simulateFailure: true` forces a declined result for any method.
  The answer is a `PaymentDto` with status `SUCCESS` or `FAILED` (HTTP 200 in both cases) and
  `methodDetail` ("Card ending 4242", a bank or a wallet), which also appears on the receipt.
  Mark the screens "Demo mode" and tell users to use the test cards, never a real card.
- **Fees**: monthly fee = driver's price per km x distance from pickup point to school (minimum 1 km);
  a one-way plan costs 60% of that.
- **Driver search** returns only verified, active, non-standby drivers who travel to the child's school.
- **Language**: the system is English only. There is no language setting in the API.

## 5a. Routes, road paths and driver directions

The server plans every trip and gives the driver's app everything needed to draw it and to navigate.

- **Order of stops.** `TripDetailDto.stops` is already in driving order. Morning: all `PICKUP` stops, then
  all `SCHOOL` stops. Afternoon: all `SCHOOL` stops, then all `DROPOFF` stops. The order has the least total
  road distance (exact for up to 14 stops per phase). While a trip is `SCHEDULED` the order can still
  change, for example when a parent reports an absence. From the moment it starts the order is fixed; a
  stop only disappears if all its students are marked "not at stop", and comes back if that is undone.
- **Next stop.** The first stop with `done == false`. When every stop is done the trip can be ended.
- **Road path.** Each stop has `path`: the road from the previous stop (for the first stop, from the
  driver's start point `startLatitude`/`startLongitude`) as an **encoded polyline, precision 5**, the
  format used by Google Maps and OSRM. Decode it to a list of points and draw it. Each stop also has
  `distanceFromPreviousKm` and `minutesFromPrevious`; the trip has `totalDistanceKm` and
  `estimatedMinutes` (driving at the average speed from `GET /api/settings` plus two minutes per stop).
- **`roadBased`.** True when distances and paths follow real roads. False when the routing server could
  not be reached: paths are then straight lines between stops and distances are straight-line estimates.
  Show a small notice in that case ("Road directions unavailable, showing straight lines"); everything
  else works the same.
- **Live directions.** `GET /api/driver/trips/{id}/directions?lat=..&lng=..` (trip `IN_PROGRESS`, else 409)
  returns `DirectionsDto`: the `target` stop, a `summary` such as "Pick up at 42 Lake Drive", the
  `distanceMeters` and `minutes` to it, the `path` from the given position (encoded polyline) and `steps`.
  Each step has an `instruction` in English ("Turn left onto Cotta Road"), its `distanceMeters`, the
  `road` name, the `maneuver` and `modifier` (for choosing an arrow icon: `turn`/`left`, `depart`,
  `arrive`, `roundabout`, `fork`, `merge`, `end of road` ...) and the point where it happens. Without
  `lat`/`lng` the server uses the vehicle's last reported position. `target` is absent when every stop
  is done. Ask again when the next stop changes and about every 15 to 20 seconds while moving; the server
  remembers answers, so repeated questions from the same spot are cheap.
- **Stored routes.** `GET /api/driver/routes` (and `/api/admin/routes`) return each driver's usual morning
  and afternoon route with the same `path`, distance and time on every stop and `roadBased` on the route.
- **Parents never get paths.** `TrackingDto.stops` has no `path`: the route would show where other
  families live.

Decoding an encoded polyline (any language; this is JavaScript):

```js
function decodePolyline(text) {
  const points = [];
  let index = 0, lat = 0, lng = 0;
  while (index < text.length) {
    for (const axis of [0, 1]) {
      let result = 0, shift = 0, group;
      do {
        group = text.charCodeAt(index++) - 63;
        result |= (group & 0x1f) << shift;
        shift += 5;
      } while (group >= 0x20);
      const change = result & 1 ? ~(result >> 1) : result >> 1;
      if (axis === 0) lat += change; else lng += change;
    }
    points.push([lat / 1e5, lng / 1e5]);
  }
  return points;
}
```

## 6. Real-time updates (STOMP over WebSocket)

- Endpoint: `ws://localhost:8085/ws` (plain WebSocket, no SockJS).
- The STOMP `CONNECT` frame must carry the header `Authorization: Bearer <token>`.
- Subscriptions are authorised on the server; a refused subscription simply receives nothing.

| Destination | Who may subscribe | Events |
|---|---|---|
| `/user/queue/notifications` | Any signed-in user | A `NotificationDto` for each new notification |
| `/topic/trips/{tripId}` | Parents with a child on the trip, its driver, admins | `LOCATION`, `TRIP_STATUS` |
| `/topic/trips/{tripId}/driver` | The trip's driver, admins | `ROSTER_CHANGED`, `ARRIVAL_PROMPT`, `SOS_RAISED`, `SOS_UPDATED` |
| `/topic/admin/live` | Admins | `LOCATION`, `TRIP_STATUS`, `ATTENDANCE`, `ROSTER_CHANGED`, `SOS_RAISED`, `SOS_UPDATED` |

Topic messages are wrapped as `{ type, tripId, payload, at }`:

| `type` | `payload` |
|---|---|
| `LOCATION` | `{ latitude, longitude, speed, heading, recordedAt }` (the admin feed adds `driverName`) |
| `TRIP_STATUS` | `TripSummaryDto` |
| `ATTENDANCE` | `{ studentId, status }` |
| `ROSTER_CHANGED` | none; reload the trip |
| `ARRIVAL_PROMPT` | `ArrivalPrompt[]` |
| `SOS_RAISED`, `SOS_UPDATED` | `SosDto` |

Drivers may publish location fixes to `/app/trips/{tripId}/location` with a `LocationUpdate` body.

Clients should treat WebSocket as an enhancement: load data over REST first, apply live events on top, and
reload over REST after reconnecting.

## 7. Files

- Driver documents: `POST /api/driver/documents` as `multipart/form-data` with fields `type`
  (a `DocumentType`) and `file`. PDF, JPG or PNG, at most 5 MB.
- Viewing a document needs the bearer token, so fetch it with the `Authorization` header and show the
  result from a blob; a plain link will get 401.
- Reports: `GET /api/admin/reports/{type}/export` returns CSV; fetch it the same way.

## 8. Design language

Taken from the interface designs in the interim report (image tiles in `docs/design/`).

| Token | Value |
|---|---|
| Deep teal (sidebar, hero cards, headers) | `#0E3F3A` |
| Primary teal (buttons, bars, links) | `#0F766E` |
| Soft teal (selected chips, tints) | `#D7EEEA` |
| Coral accent (bus, key call-to-action) | `#F2694B` |
| Danger red (SOS, overdue, errors) | `#D92D20` |
| Amber (pending, warnings) | `#B7791F` on `#FDF3D7` |
| App background | `#F1F5F4` |
| Card | `#FFFFFF`, radius 16, hairline border `#E3EAE8` |
| Text | `#0F1F1C`; secondary `#5F6F6B` |

Rounded cards, pill buttons, generous spacing, a geometric sans-serif typeface (Plus Jakarta Sans or the
system sans-serif). Status is always shown as text plus colour, never colour alone.
