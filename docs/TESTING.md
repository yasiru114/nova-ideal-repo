# How to test NovaSys

All commands are for Windows PowerShell and start from the `novasys` folder.

- **Part A** starts the three programs.
- **Part B** is a guided walk-through you do by hand (about 30 minutes). It covers every main feature.
- **Part C** runs the automated tests.
- **Part D** lists the error screens and how to make each one appear.

## What you need

| Tool | Used for | Check |
|---|---|---|
| Java 21 | Backend | `java -version` |
| Node.js 22 or newer | Admin console, test scripts | `node --version` |
| Flutter 3.50 or newer | Mobile app (only to run it in development mode or to run its tests) | `flutter --version` |
| Microsoft Edge or Chrome | Viewing the apps | |

On this laptop Flutter is installed at `C:\Users\opc\tools\flutter` and is not on the PATH. Before any
`flutter` command, run this once in that PowerShell window:

```powershell
$env:PATH = "C:\Users\opc\tools\flutter\bin;C:\Users\opc\tools\mingit\cmd;$env:PATH"
```

No database needs installing. The development profile keeps its data in a file under `backend\data`.

## Part A. Start everything

Use three PowerShell windows.

**Window 1: backend**

```powershell
.\start-backend.cmd
```

Wait for the line `Started NovaSysApplication`. Check: open <http://localhost:8085/api/health> and you should
see `"status":"UP"`. The interactive API documentation is at <http://localhost:8085/swagger-ui.html>.

**Window 2: admin console**

```powershell
cd admin-web
npm install        # first time only
npm run dev
```

Open <http://localhost:5173>.

**Window 3: mobile app, in a browser**

The quickest way uses the web build that is already in `mobile\build\web`:

```powershell
node scripts\serve-mobile-web.mjs
```

Open <http://localhost:8090>. To see it at phone size, press F12 and switch on the device toolbar, or simply
make the window narrow.

To run it in development mode instead (hot reload, and quick-fill buttons for the demo accounts on the
sign-in screen):

```powershell
cd mobile
flutter pub get    # first time only
flutter run -d edge
```

**Two accounts at once.** A browser keeps one signed-in account per site. To use a parent and a driver at the
same time, open the parent in a normal window and the driver in an InPrivate window (Ctrl+Shift+N).

### Demo accounts

| Who | Sign in with | Password |
|---|---|---|
| Administrator (admin console only) | `admin@novasys.lk` | `Admin@123` |
| Parent, Nadeesha: two children with a driver | `0771234567` | `Parent@123` |
| Parent, Chathura: has an overdue invoice | `0771234568` | `Parent@123` |
| Parent, Priyanka: child waiting for a seat | `0771234570` | `Parent@123` |
| Driver, Ruwan: verified, four students, one pending request | `0712345001` | `Driver@123` |
| Driver, Dilshan: verified, one student | `0712345002` | `Driver@123` |
| Driver, Kumari: documents under review | `0712345003` | `Driver@123` |
| Driver, Saman: suspended | `0712345005` | `Driver@123` |
| Driver, Tharindu: documents not uploaded yet | `0712345006` | `Driver@123` |

### Starting again with fresh data

Stop the backend (Ctrl+C in window 1), then:

```powershell
.\reset-demo-data.cmd
.\start-backend.cmd
```

## Part B. Guided walk-through

Keep the admin console, a parent window and a driver window (InPrivate) open side by side.

Two things about time:

- Trips can be started at any time of day in the development profile, and weekends count as school days.
- Absences have real cutoffs: 06:00 for the morning trip and 11:00 for the afternoon trip, Sri Lanka time.
  If it is later than that where the server runs, report the absence for tomorrow instead.

### 1. Admin verifies a driver

1. Admin console: sign in. The Overview shows the statistics and a "Needs attention" list.
2. Open **Verification**. Choose Kumari Wickramasinghe. Open a document; it appears in the viewer.
3. Click **Approve driver**.
   *Expect:* she leaves the queue, and the Verification badge in the sidebar drops by one.
4. Mobile app: sign in as Kumari (`0712345003`).
   *Expect:* "You're approved", with the steps to finish her account.

### 2. A parent gets a seat for a child

1. Driver window: sign in as Ruwan (`0712345001`). Open **Requests**.
   *Expect:* one pending request for Amaya Silva, and seat bars for the morning and afternoon trips.
2. Tap **Approve seat**.
   *Expect:* the seat count rises by one.
3. Parent window: sign in as Priyanka (`0771234570`).
   *Expect:* Amaya now has a driver, a "Request accepted" alert, and an invoice under Payments.
4. Admin console, **Assignments**: Amaya is listed with Ruwan.

### 3. A parent reports an absence and the route changes

1. Parent window: sign out, sign in as Nadeesha (`0771234567`). Home > **Mark absent**.
2. Choose Kavin, choose today if it is before 06:00, otherwise tomorrow, choose **Morning pickup**, pick a
   reason, confirm.
   *Expect:* "Absence recorded" with a **Restore trip** button.
3. If you chose today: driver window, **Today**.
   *Expect:* Kavin under "Absent today", and the morning trip shows one student fewer to collect.
4. Try to choose a trip whose cutoff has passed.
   *Expect:* it is shown as unavailable with the cutoff time.

### 4. Morning trip with live tracking

1. Driver window, **Today**: tap **Start trip** on the morning trip and confirm.
   *Expect:* the trip screen with the map, the first stop and its students, and a red SOS button.
   In a browser the screen says location permission is blocked; that is expected on a laptop.
2. Tap **Demo: simulate driving**.
   *Expect:* the bus marker moves along the route. A banner says the position is simulated.
3. Parent window (Nadeesha), **Track**.
   *Expect:* the bus moving on the map, "Live", and an arrival estimate. **Alerts** shows "Bus is about n
   minutes away" and then "The bus has arrived".
4. Admin console, **Live trips**.
   *Expect:* the vehicle on the map, moving without a page reload, and the trip under "On the road now".
5. Driver window: when "Arrived" shows, tap **Board** for each student.
   *Expect:* the parent gets "Sanuli boarded the bus" at once, and the status card changes to
   "on the way to school".
6. Tap **Board** twice quickly on one student, or tap **Not at stop** and then **Undo**.
   *Expect:* no double record; Undo puts the student back to waiting.
7. Continue to a school stop. Use **Select all** and drop the students off.
   *Expect:* the parent gets "dropped at school".
8. Try **End trip** while someone is still on board.
   *Expect:* a message saying how many students remain. Drop everyone off, then end the trip.

### 5. Emergency SOS

Do this while a trip is in progress (start the afternoon trip if the morning one has ended).

1. Driver window: tap **SOS**, choose **Breakdown**, hold the button for three seconds.
   *Expect:* the status screen with a timeline and the emergency numbers.
2. Admin console.
   *Expect:* a red banner on the Overview, a badge on Live trips, and the alert card with the driver's
   phone number.
3. Click **Acknowledge**.
   *Expect:* the driver's screen shows the admin's name; parents of the students on the trip get an alert.
4. Click **Resolve** and try to confirm with an empty note.
   *Expect:* it is refused. Write a note and resolve; the driver's timeline shows "resolved".

### 6. Afternoon trip and safe handover

1. Parent window (Nadeesha): Account > Sanuli > **Pickup people** lists the adults allowed to receive her.
2. Driver window: start the afternoon trip. At the school stop, **Board** Sanuli.
3. At Sanuli's home stop the screen asks who is receiving her. There are no PINs.
   *Expect:* her pickup people are listed to choose from.
4. Tap **No one at home**.
   *Expect:* guidance for the driver; the parent and the admin are alerted; Sanuli stays on board.
5. Choose the person receiving her and confirm.
   *Expect:* "Handed over safely", and the parent gets "dropped at home, handed to ...".

### 7. Payments (simulated)

1. Parent window (Nadeesha), **Payments**: the invoice lists one line per child. Tap **Pay**.
2. Choose a method, switch on **Demo: simulate a failed payment**, continue.
   *Expect:* the "Payment failed" screen; the invoice is still unpaid.
3. Try again without the failure option.
   *Expect:* "Payment confirmed" with a receipt number; the payment appears under Payment history.
4. Driver window (Ruwan), **Payments**.
   *Expect:* those students show as paid; "My payouts" shows the amount collected, the 5% service fee and
   the net payout.
5. Admin console, **Payments**: Chathura Gunawardena's invoice is overdue. Click **Remind** on that row.
   *Expect:* Chathura (`0771234568`) gets a payment alert.
   Open **Driver settlements**, click **Generate**, then **Mark as paid**.

### 8. Support, chatbot and ratings

1. Parent window: Account > **Help & support** > new complaint. Submit one.
   *Expect:* it appears under "My tickets" as open, and an alert confirms it was received.
2. Admin console, **Support desk**: open the ticket, try to resolve it with no response.
   *Expect:* refused. Write a response and resolve.
3. Parent window, **Alerts**: tap the new alert.
   *Expect:* it opens that ticket with the admin's response.
4. Open the assistant and ask "How do I mark my child absent?"
   *Expect:* an answer with the cutoff times and suggestion chips.
5. Home > **History**: give the driver a star rating.
   *Expect:* the driver sees it under Ratings.

### 9. Admin controls

1. **Drivers and vehicles**: suspend Dilshan with a reason.
   *Expect:* sign in as Dilshan (`0712345002`): the suspended screen with the reason; he cannot start a trip.
   The parents of his students are alerted. Reinstate him afterwards.
2. **Students**: choose Nethmi Fernando, **Reassign**, leave the reason empty.
   *Expect:* refused. Give a reason and choose Ruwan.
   *Expect:* **Assignments > Audit trail** shows from Dilshan to Ruwan with your reason and your name.
3. **Routes and schools**: choose Ruwan's morning route, move a stop up, **Save order**. Then move a school
   above a pickup and save.
   *Expect:* the first is saved as "Set manually"; the second is refused with the reason. **Re-optimise**
   puts it back.
4. **Reports**: choose Attendance and a date range; **Export CSV**.
   *Expect:* a `.csv` file downloads and opens in Excel.
5. **Send notification**: send a message to all parents.
   *Expect:* the number of recipients is shown, and every parent account has the alert.
6. **Activity log**: every action above is listed with your name and the time.
7. **Parents**: disable an account.
   *Expect:* that parent is signed out at once and cannot sign in.

## Part C. Automated tests

Run these with the backend started from **fresh data** (see "Starting again with fresh data").

| What | Command | Expected |
|---|---|---|
| Backend unit and integration tests | `cd backend` then `.\mvnw.cmd test` | `Tests run: 28, Failures: 0, Errors: 0` |
| Whole API, end to end | `node scripts\smoke-test.mjs` | `113 passed, 0 failed` |
| Admin console unit tests | `cd admin-web` then `npm test` | `568 passed` |
| Admin console against the live API | `npm run check:api` | `PASS: 33 read methods matched` |
| Admin console in a real browser | `npm run build` then `npm run check:browser` | `16 flows passed, 0 failed` |
| Mobile app static analysis | `cd mobile` then `flutter analyze` | `No issues found!` |
| Mobile app tests | `flutter test` | `826` passed, `71` skipped |
| Mobile app against the live API | `$env:NOVASYS_LIVE='1'; flutter test test/live` | `71` passed |

Notes:

- The backend tests use their own in-memory database and do not need the backend to be running.
- `smoke-test.mjs` changes data (it runs today's trips, pays invoices and so on) and counts the demo
  accounts, so it needs fresh data before it and a reset after it.
- `check:browser` and the mobile live tests create their own accounts and leave them behind. Reset the data
  when you have finished.
- `check:browser` starts Microsoft Edge without a window.

## Part D. Error screens and how to see them

| Screen or state | How to make it appear |
|---|---|
| Server cannot be reached, with Retry | Stop the backend, then open any app or tap Retry |
| Offline banner | Switch off Wi-Fi, or in the browser's developer tools choose Network > Offline |
| Session expired | Sign in, then delete the site's stored data (F12 > Application > Storage > Clear site data) and click anything; or have an admin disable the account |
| Page not found | Admin console: open <http://localhost:5173/#/nothing-here>. Mobile: open <http://localhost:8090/#/nothing-here> |
| Administrators only | Sign in to the admin console with a parent or driver account |
| Too many attempts | Enter a wrong password five times; the sixth attempt is locked for 15 minutes |
| Account disabled | Admin console > Parents > disable an account, then sign in as that parent |
| Field errors under the form | Register with a short password, or add a child with no name |
| Conflict messages | Pay an invoice twice; approve a request when the van is full; mark the same student boarded twice |
| Location blocked | Start a trip in the browser: the trip screen explains it and offers the demo drive |
| Position out of date | During a trip stop the demo drive and wait a minute: the parent's map changes to "Updated n min ago" |
| Empty lists | Register a new parent: Home, Payments, Alerts and My tickets all show their empty states |
| Upload refused | As a driver without documents (`0712345006`), upload a file that is not a PDF, JPG or PNG, or is larger than 5 MB |
| Driver suspended | Sign in as Saman (`0712345005`) |
| Something went wrong | Only appears on an unexpected program error; it replaces a blank or red screen with a message and a way back |

## Testing on a phone

- **Android emulator** (needs Android Studio): `cd mobile` then `flutter run`. The app reaches the backend
  on the laptop at `http://10.0.2.2:8085` without any setting.
- **Real phone on the same Wi-Fi:** build and install with `flutter run`, then on the sign-in screen open
  **Server settings** and enter `http://<laptop IP address>:8085`. The laptop's firewall must allow
  incoming connections on port 8085; on a company laptop this may be blocked by policy, so check with IT
  before changing firewall settings.

The Android and iOS builds have not been compiled in this project's test environment, which has no
Android SDK or Xcode. The app was tested through its automated tests and as a web build in Microsoft Edge.
