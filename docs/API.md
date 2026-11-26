# NovaSys API reference

Generated from the backend's OpenAPI description by `scripts/gen-api-doc.mjs`. Do not edit by hand.
The interactive version is Swagger UI at `/swagger-ui.html` when the backend runs with the dev profile.

- Base URL (local): `http://localhost:8085`
- Send `Authorization: Bearer <token>` on every request except `/api/auth/login`, `/api/auth/register` and `/api/health`.
- `/api/admin/**` needs the ADMIN role, `/api/parent/**` PARENT and `/api/driver/**` DRIVER.
- Dates are `YYYY-MM-DD`, months `YYYY-MM`, times `HH:mm:ss`, timestamps ISO-8601 in UTC.
- Every error has the same body: `{ timestamp, status, error, message, path, fieldErrors? }`.
  `message` is written for the end user. `fieldErrors` maps a request field to its problem (status 400).

## Authentication

| Method | Path | Query | Request body | Response |
|---|---|---|---|---|
| PUT | `/api/auth/fcm-token` |  | FcmTokenRequest | MessageResponse |
| POST | `/api/auth/login` |  | LoginRequest | AuthResponse |
| GET | `/api/auth/me` |  |  | UserDto |
| PUT | `/api/auth/me` |  | UpdateProfileRequest | UserDto |
| PUT | `/api/auth/password` |  | ChangePasswordRequest | AuthResponse |
| POST | `/api/auth/register` |  | RegisterRequest | AuthResponse |

## Common

| Method | Path | Query | Request body | Response |
|---|---|---|---|---|
| GET | `/api/health` |  |  | object |
| GET | `/api/notifications` |  |  | NotificationDto[] |
| PUT | `/api/notifications/{id}/read` |  |  | MessageResponse |
| PUT | `/api/notifications/read-all` |  |  | CountResponse |
| GET | `/api/notifications/unread-count` |  |  | CountResponse |
| GET | `/api/schools` |  |  | SchoolDto[] |
| GET | `/api/settings` |  |  | object |
| POST | `/api/support/chat` |  | ChatRequest | ChatReply |
| GET | `/api/support/tickets` |  |  | TicketDto[] |
| POST | `/api/support/tickets` |  | TicketRequest | TicketDto |

## Parent

| Method | Path | Query | Request body | Response |
|---|---|---|---|---|
| GET | `/api/parent/absences` |  |  | AbsenceDto[] |
| POST | `/api/parent/absences` |  | AbsenceRequest | AbsenceDto |
| DELETE | `/api/parent/absences/{id}` |  |  | AbsenceDto |
| GET | `/api/parent/drivers` | studentId?, sort? |  | DriverCardDto[] |
| GET | `/api/parent/drivers/{driverId}` | studentId? |  | DriverPublicDto |
| GET | `/api/parent/invoices` |  |  | InvoiceDto[] |
| POST | `/api/parent/invoices/{id}/pay` |  | PayRequest | PaymentDto |
| GET | `/api/parent/payment-options` |  |  | PaymentOptionsDto |
| GET | `/api/parent/payments` |  |  | PaymentDto[] |
| GET | `/api/parent/payments/{id}/receipt` |  |  | ReceiptDto |
| POST | `/api/parent/ratings` |  | RatingRequest | ReviewDto |
| GET | `/api/parent/requests` |  |  | TransportRequestDto[] |
| POST | `/api/parent/requests` |  | CreateTransportRequest | TransportRequestDto |
| DELETE | `/api/parent/requests/{id}` |  |  | TransportRequestDto |
| GET | `/api/parent/students` |  |  | StudentDto[] |
| POST | `/api/parent/students` |  | StudentRequest | StudentDto |
| DELETE | `/api/parent/students/{id}` |  |  | MessageResponse |
| GET | `/api/parent/students/{id}` |  |  | StudentDto |
| PUT | `/api/parent/students/{id}` |  | StudentRequest | StudentDto |
| GET | `/api/parent/students/{id}/attendance` | month? |  | AttendanceMonthDto |
| POST | `/api/parent/students/{id}/pickup-people` |  | PickupPersonRequest | StudentDto |
| DELETE | `/api/parent/students/{id}/pickup-people/{personId}` |  |  | StudentDto |
| GET | `/api/parent/students/{id}/tracking` |  |  | TrackingDto |

## Driver

| Method | Path | Query | Request body | Response |
|---|---|---|---|---|
| GET | `/api/driver/documents` |  |  | DocumentSlot[] |
| POST | `/api/driver/documents` | type | multipart: file (file) | DocumentSlot[] |
| GET | `/api/driver/documents/{id}/file` |  |  | file |
| POST | `/api/driver/documents/submit` |  |  | DriverProfileDto |
| GET | `/api/driver/earnings` | month? |  | EarningsDto |
| GET | `/api/driver/profile` |  |  | DriverProfileDto |
| PUT | `/api/driver/profile` |  | DriverProfileRequest | DriverProfileDto |
| GET | `/api/driver/ratings` |  |  | ReviewDto[] |
| GET | `/api/driver/requests` |  |  | DriverRequestsDto |
| POST | `/api/driver/requests/{id}/approve` |  | NoteRequest | TransportRequestDto |
| POST | `/api/driver/requests/{id}/reject` |  | NoteRequest | TransportRequestDto |
| GET | `/api/driver/routes` |  |  | RouteDto[] |
| POST | `/api/driver/sos/{id}/cancel` |  |  | SosDto |
| GET | `/api/driver/sos/active` |  |  | SosDto |
| GET | `/api/driver/students` |  |  | AssignmentDto[] |
| GET | `/api/driver/trips` | from?, to? |  | TripSummaryDto[] |
| GET | `/api/driver/trips/{id}` |  |  | TripDetailDto |
| POST | `/api/driver/trips/{id}/complete` |  |  | TripDetailDto |
| GET | `/api/driver/trips/{id}/directions` | lat?, lng? |  | DirectionsDto |
| POST | `/api/driver/trips/{id}/location` |  | LocationUpdate | LocationAck |
| POST | `/api/driver/trips/{id}/sos` |  | SosRequest | SosDto |
| POST | `/api/driver/trips/{id}/start` |  |  | TripDetailDto |
| POST | `/api/driver/trips/{id}/students/{studentId}/board` |  |  | TripDetailDto |
| POST | `/api/driver/trips/{id}/students/{studentId}/drop-off` |  | DropOffRequest | TripDetailDto |
| POST | `/api/driver/trips/{id}/students/{studentId}/handover-issue` |  |  | TripDetailDto |
| POST | `/api/driver/trips/{id}/students/{studentId}/no-show` |  |  | TripDetailDto |
| POST | `/api/driver/trips/{id}/students/{studentId}/undo` |  |  | TripDetailDto |
| GET | `/api/driver/trips/today` |  |  | TripSummaryDto[] |
| PUT | `/api/driver/vehicle` |  | VehicleRequest | VehicleDto |

## Admin - accounts

| Method | Path | Query | Request body | Response |
|---|---|---|---|---|
| GET | `/api/admin/dashboard` |  |  | DashboardDto |
| GET | `/api/admin/drivers` | status? |  | DriverProfileDto[] |
| GET | `/api/admin/drivers/{id}` |  |  | DriverDetailDto |
| POST | `/api/admin/drivers/{id}/approve` |  |  | DriverProfileDto |
| PUT | `/api/admin/drivers/{id}/documents/{documentId}` |  | DocumentReviewRequest | DocumentSlot[] |
| GET | `/api/admin/drivers/{id}/documents/{documentId}/file` |  |  | file |
| POST | `/api/admin/drivers/{id}/reinstate` |  |  | DriverProfileDto |
| POST | `/api/admin/drivers/{id}/reject` |  | ReasonRequest | DriverProfileDto |
| PUT | `/api/admin/drivers/{id}/standby` | value |  | DriverProfileDto |
| POST | `/api/admin/drivers/{id}/suspend` |  | ReasonRequest | DriverProfileDto |
| PUT | `/api/admin/drivers/{id}/vehicle` |  | VehicleRequest | VehicleDto |
| GET | `/api/admin/parents` |  |  | ParentDto[] |
| GET | `/api/admin/parents/{id}` |  |  | ParentDetailDto |
| PUT | `/api/admin/parents/{id}/status` |  | StatusRequest | ParentDto |
| GET | `/api/admin/students` |  |  | StudentDto[] |
| GET | `/api/admin/students/{id}` |  |  | StudentDto |

## Admin - transport

| Method | Path | Query | Request body | Response |
|---|---|---|---|---|
| GET | `/api/admin/assignments` | status? |  | AssignmentDto[] |
| POST | `/api/admin/assignments/{id}/end` |  | ReasonRequest | AssignmentDto |
| GET | `/api/admin/assignments/audits` |  |  | AuditDto[] |
| POST | `/api/admin/assignments/reassign` |  | ReassignRequest | AssignmentDto |
| GET | `/api/admin/geofences` |  |  | GeofenceDto[] |
| GET | `/api/admin/routes` |  |  | RouteDto[] |
| POST | `/api/admin/routes/{id}/optimise` |  |  | RouteDto |
| PUT | `/api/admin/routes/{id}/order` |  | ReorderRequest | RouteDto |
| POST | `/api/admin/schools` |  | SchoolRequest | SchoolDto |
| PUT | `/api/admin/schools/{id}` |  | SchoolRequest | SchoolDto |
| GET | `/api/admin/sos` | open? |  | SosDto[] |
| POST | `/api/admin/sos/{id}/acknowledge` |  |  | SosDto |
| POST | `/api/admin/sos/{id}/resolve` |  | ResolveRequest | SosDto |
| GET | `/api/admin/trips` | from?, to?, status? |  | TripSummaryDto[] |
| GET | `/api/admin/trips/{id}` |  |  | TripDetailDto |
| GET | `/api/admin/trips/{id}/geofence-events` |  |  | GeofenceEventDto[] |
| GET | `/api/admin/trips/{id}/path` |  |  | LocationPoint[] |
| GET | `/api/admin/trips/live` |  |  | LiveTripDto[] |

## Admin - operations

| Method | Path | Query | Request body | Response |
|---|---|---|---|---|
| GET | `/api/admin/activity` |  |  | ActivityDto[] |
| GET | `/api/admin/billing/summary` | month? |  | BillingSummaryDto |
| GET | `/api/admin/invoices` | status?, month? |  | InvoiceDto[] |
| POST | `/api/admin/invoices/{id}/remind` |  |  | InvoiceDto |
| POST | `/api/admin/invoices/generate` | month? |  | CountResponse |
| POST | `/api/admin/invoices/remind-overdue` |  |  | CountResponse |
| POST | `/api/admin/notifications/broadcast` |  | BroadcastRequest | CountResponse |
| GET | `/api/admin/payments` |  |  | PaymentDto[] |
| GET | `/api/admin/payouts` |  |  | PayoutDto[] |
| POST | `/api/admin/payouts/{id}/pay` |  |  | PayoutDto |
| POST | `/api/admin/payouts/generate` | month? |  | CountResponse |
| GET | `/api/admin/ratings` |  |  | ReviewDto[] |
| GET | `/api/admin/reports/{type}` | from?, to? |  | ReportTable |
| GET | `/api/admin/reports/{type}/export` | from?, to? |  | string |
| GET | `/api/admin/tickets` | status?, kind? |  | TicketDto[] |
| PUT | `/api/admin/tickets/{kind}/{id}` |  | TicketUpdateRequest | TicketDto |

## Data shapes

A trailing `?` marks a field that may be absent or null.

### AbsenceDto

- `id?`: number
- `studentId?`: number
- `studentName?`: string
- `date?`: date
- `scope?`: "BOTH" | "MORNING" | "AFTERNOON"
- `reason?`: string
- `status?`: "ACTIVE" | "CANCELLED"
- `canCancel?`: boolean
- `createdAt?`: datetime

### AbsenceRequest

- `studentId`: number
- `date`: date
- `scope`: "BOTH" | "MORNING" | "AFTERNOON"
- `reason?`: string

### ActivityDto

- `id?`: number
- `actorId?`: number
- `actorName?`: string
- `action?`: string
- `entityType?`: string
- `entityId?`: number
- `details?`: string
- `createdAt?`: datetime

### ArrivalPrompt

- `stopName?`: string
- `stopType?`: "START" | "PICKUP" | "SCHOOL" | "DROPOFF"
- `studentIds?`: number[]

### AssignmentDto

- `id?`: number
- `status?`: "ACTIVE" | "ENDED"
- `plan?`: "BOTH" | "MORNING" | "AFTERNOON"
- `monthlyFee?`: number
- `distanceKm?`: number
- `startDate?`: date
- `endDate?`: date
- `studentId?`: number
- `studentName?`: string
- `grade?`: string
- `schoolName?`: string
- `pickupAddress?`: string
- `parentId?`: number
- `parentName?`: string
- `parentPhone?`: string
- `driverId?`: number
- `driverName?`: string
- `driverPhone?`: string
- `vehicleRegistrationNo?`: string
- `vehicleModel?`: string

### AssignmentSummary

- `assignmentId?`: number
- `driverId?`: number
- `driverName?`: string
- `driverPhone?`: string
- `vehicleRegistrationNo?`: string
- `vehicleModel?`: string
- `plan?`: "BOTH" | "MORNING" | "AFTERNOON"
- `monthlyFee?`: number
- `startDate?`: date
- `driverRating?`: number

### AttendanceEntry

- `date?`: date
- `tripType?`: "MORNING" | "AFTERNOON"
- `status?`: "EXPECTED" | "ABSENT" | "BOARDED" | "DROPPED_OFF" | "NO_SHOW"
- `boardedAt?`: datetime
- `droppedAt?`: datetime
- `absenceReason?`: string
- `tripStatus?`: "SCHEDULED" | "IN_PROGRESS" | "COMPLETED" | "CANCELLED"
- `receivedBy?`: string

### AttendanceMonthDto

- `month?`: string
- `daysTravelled?`: number
- `daysAbsent?`: number
- `entries?`: AttendanceEntry[]

### AttentionItem

- `kind?`: string
- `title?`: string
- `detail?`: string
- `link?`: string

### AuditDto

- `id?`: number
- `studentId?`: number
- `studentName?`: string
- `fromDriverName?`: string
- `toDriverName?`: string
- `reason?`: string
- `performedByName?`: string
- `createdAt?`: datetime

### AuthResponse

- `token?`: string
- `expiresInMinutes?`: number
- `user?`: UserDto

### BillingSummaryDto

- `month?`: string
- `billed?`: number
- `collected?`: number
- `outstanding?`: number
- `overdue?`: number
- `overdueCount?`: number
- `unpaidCount?`: number

### BroadcastRequest

- `audience`: "ALL" | "PARENTS" | "DRIVERS"
- `title`: string
- `message`: string

### ChangePasswordRequest

- `currentPassword`: string
- `newPassword`: string

### ChatReply

- `reply?`: string
- `suggestions?`: string[]
- `escalate?`: boolean

### ChatRequest

- `message`: string

### CountResponse

- `count?`: number

### CreateTransportRequest

- `studentId`: number
- `driverId`: number
- `plan`: "BOTH" | "MORNING" | "AFTERNOON"
- `message?`: string

### DashboardDto

- `parents?`: number
- `students?`: number
- `drivers?`: number
- `driversApproved?`: number
- `pendingVerifications?`: number
- `suspendedDrivers?`: number
- `vehicles?`: number
- `activeAssignments?`: number
- `tripsToday?`: number
- `tripsInProgress?`: number
- `tripsCompletedToday?`: number
- `studentsOnBoard?`: number
- `absentToday?`: number
- `openTickets?`: number
- `activeSos?`: number
- `collectedThisMonth?`: number
- `outstanding?`: number
- `overdueInvoices?`: number
- `tripsLast7Days?`: DayCount[]
- `attention?`: AttentionItem[]

### DayCount

- `date?`: date
- `completed?`: number
- `total?`: number

### DirectionsDto

- `roadBased?`: boolean
- `target?`: StopDto
- `summary?`: string
- `distanceMeters?`: number
- `minutes?`: number
- `path?`: string
- `steps?`: StepDto[]

### DocumentDto

- `id?`: number
- `docType?`: "DRIVING_LICENCE" | "NATIONAL_ID" | "POLICE_CLEARANCE" | "VEHICLE_REGISTRATION" | "VEHICLE_INSURANCE"
- `label?`: string
- `required?`: boolean
- `fileName?`: string
- `contentType?`: string
- `sizeBytes?`: number
- `status?`: "PENDING" | "APPROVED" | "REJECTED"
- `reviewNote?`: string
- `uploadedAt?`: datetime

### DocumentReviewRequest

- `status`: "PENDING" | "APPROVED" | "REJECTED"
- `note?`: string

### DocumentSlot

- `docType?`: "DRIVING_LICENCE" | "NATIONAL_ID" | "POLICE_CLEARANCE" | "VEHICLE_REGISTRATION" | "VEHICLE_INSURANCE"
- `label?`: string
- `required?`: boolean
- `document?`: DocumentDto

### DriverCardDto

- `id?`: number
- `fullName?`: string
- `ratingAverage?`: number
- `ratingCount?`: number
- `pricePerKm?`: number
- `pickupAreas?`: string
- `vehicle?`: VehicleDto
- `seatsLeft?`: number
- `schools?`: IdName[]
- `distanceKm?`: number
- `schoolDistanceKm?`: number
- `estimatedMonthlyFee?`: number

### DriverDetailDto

- `driver?`: DriverProfileDto
- `documents?`: DocumentSlot[]
- `assignments?`: AssignmentDto[]
- `reviews?`: ReviewDto[]

### DriverProfileDto

- `id?`: number
- `userId?`: number
- `fullName?`: string
- `phone?`: string
- `email?`: string
- `accountStatus?`: "ACTIVE" | "DISABLED"
- `licenseNo?`: string
- `nicNo?`: string
- `verificationStatus?`: "PENDING_DOCUMENTS" | "UNDER_REVIEW" | "APPROVED" | "REJECTED"
- `reviewNote?`: string
- `reviewedAt?`: datetime
- `suspended?`: boolean
- `suspensionReason?`: string
- `suspendedAt?`: datetime
- `pricePerKm?`: number
- `homeAddress?`: string
- `homeLatitude?`: number
- `homeLongitude?`: number
- `pickupAreas?`: string
- `bankName?`: string
- `bankAccountNo?`: string
- `ratingAverage?`: number
- `ratingCount?`: number
- `standby?`: boolean
- `schools?`: SchoolDto[]
- `vehicle?`: VehicleDto
- `morningSeatsUsed?`: number
- `afternoonSeatsUsed?`: number
- `profileComplete?`: boolean
- `createdAt?`: datetime

### DriverProfileRequest

- `licenseNo?`: string
- `nicNo?`: string
- `pricePerKm?`: number
- `homeAddress?`: string
- `homeLatitude?`: number
- `homeLongitude?`: number
- `pickupAreas?`: string
- `bankName?`: string
- `bankAccountNo?`: string
- `schoolIds?`: number[]

### DriverPublicDto

- `driver?`: DriverCardDto
- `reviews?`: ReviewDto[]

### DriverRequestsDto

- `seats?`: SeatSummary
- `requests?`: TransportRequestDto[]

### DropOffRequest

- `receivedBy?`: string

### EarningLine

- `studentId?`: number
- `studentName?`: string
- `parentName?`: string
- `amount?`: number
- `status?`: "UNPAID" | "PAID" | "OVERDUE" | "CANCELLED"
- `dueDate?`: date

### EarningsDto

- `month?`: string
- `lines?`: EarningLine[]
- `paidCount?`: number
- `dueCount?`: number
- `overdueCount?`: number
- `collected?`: number
- `outstanding?`: number
- `commissionRate?`: number
- `commission?`: number
- `netPayout?`: number
- `payouts?`: PayoutDto[]

### FcmTokenRequest

- `token?`: string

### GeofenceDto

- `id?`: number
- `name?`: string
- `fenceType?`: string
- `latitude?`: number
- `longitude?`: number
- `radiusMeters?`: number
- `studentId?`: number
- `schoolId?`: number

### GeofenceEventDto

- `id?`: number
- `geofenceName?`: string
- `fenceType?`: string
- `eventType?`: "APPROACHING" | "ENTER" | "EXIT"
- `distanceMeters?`: number
- `occurredAt?`: datetime

### IdName

- `id?`: number
- `name?`: string

### InvoiceDto

- `id?`: number
- `invoiceNo?`: string
- `billingMonth?`: string
- `amount?`: number
- `dueDate?`: date
- `status?`: "UNPAID" | "PAID" | "OVERDUE" | "CANCELLED"
- `paidAt?`: datetime
- `lastReminderOn?`: date
- `parentId?`: number
- `parentName?`: string
- `parentPhone?`: string
- `lines?`: InvoiceLineDto[]

### InvoiceLineDto

- `studentId?`: number
- `studentName?`: string
- `driverId?`: number
- `driverName?`: string
- `description?`: string
- `amount?`: number

### LiveTripDto

- `trip?`: TripSummaryDto
- `activeSos?`: SosDto

### LocationAck

- `recordedAt?`: datetime
- `prompts?`: ArrivalPrompt[]

### LocationPoint

- `latitude?`: number
- `longitude?`: number
- `speed?`: number
- `heading?`: number
- `recordedAt?`: datetime

### LocationUpdate

- `latitude`: number
- `longitude`: number
- `speed?`: number
- `heading?`: number
- `accuracy?`: number

### LoginRequest

- `identifier`: string
- `password`: string

### MessageResponse

- `message?`: string

### NoteRequest

- `note?`: string

### NotificationDto

- `id?`: number
- `type?`: "TRIP" | "ATTENDANCE" | "ABSENCE" | "PAYMENT" | "REQUEST" | "SUPPORT" | "EMERGENCY" | "VERIFICATION" | "SYSTEM"
- `title?`: string
- `message?`: string
- `read?`: boolean
- `refType?`: string
- `refId?`: number
- `createdAt?`: datetime

### ParentDetailDto

- `parent?`: ParentDto
- `students?`: StudentDto[]
- `invoices?`: InvoiceDto[]

### ParentDto

- `id?`: number
- `userId?`: number
- `fullName?`: string
- `phone?`: string
- `email?`: string
- `address?`: string
- `status?`: "ACTIVE" | "DISABLED"
- `children?`: number
- `createdAt?`: datetime
- `lastLoginAt?`: datetime

### PayRequest

- `method`: "CARD" | "ONLINE_BANKING" | "MOBILE_WALLET"
- `cardLast4?`: string
- `provider?`: string
- `simulateFailure?`: boolean

### PaymentDto

- `id?`: number
- `invoiceId?`: number
- `invoiceNo?`: string
- `billingMonth?`: string
- `amount?`: number
- `method?`: "CARD" | "ONLINE_BANKING" | "MOBILE_WALLET"
- `methodDetail?`: string
- `status?`: "SUCCESS" | "FAILED"
- `receiptNo?`: string
- `failureReason?`: string
- `createdAt?`: datetime
- `parentName?`: string

### PaymentOption

- `method?`: "CARD" | "ONLINE_BANKING" | "MOBILE_WALLET"
- `label?`: string
- `description?`: string
- `providers?`: string[]

### PaymentOptionsDto

- `demo?`: boolean
- `notice?`: string
- `methods?`: PaymentOption[]
- `testCards?`: TestCard[]

### PayoutDto

- `id?`: number
- `driverId?`: number
- `driverName?`: string
- `payoutMonth?`: string
- `grossAmount?`: number
- `commission?`: number
- `netAmount?`: number
- `status?`: "SCHEDULED" | "PAID"
- `reference?`: string
- `paidAt?`: datetime
- `bankName?`: string
- `bankAccountNo?`: string

### PickupPersonDto

- `id?`: number
- `name?`: string
- `relation?`: string
- `phone?`: string

### PickupPersonRequest

- `name`: string
- `relation?`: string
- `phone?`: string

### RatingRequest

- `driverId`: number
- `stars`: number
- `feedback?`: string

### ReasonRequest

- `reason`: string

### ReassignRequest

- `studentId`: number
- `newDriverId`: number
- `reason`: string

### ReceiptDto

- `receiptNo?`: string
- `paidAt?`: datetime
- `amount?`: number
- `method?`: "CARD" | "ONLINE_BANKING" | "MOBILE_WALLET"
- `methodDetail?`: string
- `invoiceNo?`: string
- `billingMonth?`: string
- `parentName?`: string
- `parentPhone?`: string
- `lines?`: InvoiceLineDto[]

### RegisterRequest

- `role`: "PARENT" | "DRIVER" | "ADMIN"
- `fullName`: string
- `phone`: string
- `email?`: string
- `password`: string
- `licenseNo?`: string
- `nicNo?`: string
- `address?`: string

### ReorderRequest

- `stopIds`: number[]

### ReportTable

- `type?`: string
- `title?`: string
- `from?`: date
- `to?`: date
- `columns?`: string[]
- `rows?`: string[][]
- `generatedAt?`: datetime

### ResolveRequest

- `resolution`: string

### ReviewDto

- `id?`: number
- `stars?`: number
- `feedback?`: string
- `parentName?`: string
- `driverId?`: number
- `driverName?`: string
- `ratingPeriod?`: string
- `createdAt?`: datetime

### RosterEntry

- `attendanceId?`: number
- `studentId?`: number
- `studentName?`: string
- `grade?`: string
- `schoolId?`: number
- `schoolName?`: string
- `status?`: "EXPECTED" | "ABSENT" | "BOARDED" | "DROPPED_OFF" | "NO_SHOW"
- `absenceReason?`: string
- `boardedAt?`: datetime
- `droppedAt?`: datetime
- `receivedBy?`: string
- `handoverIssue?`: boolean
- `pickupAddress?`: string
- `pickupLatitude?`: number
- `pickupLongitude?`: number
- `allergies?`: string
- `medicalNotes?`: string
- `parentName?`: string
- `parentPhone?`: string
- `pickupPeople?`: PickupPersonDto[]

### RouteDto

- `id?`: number
- `driverId?`: number
- `driverName?`: string
- `vehicleRegistrationNo?`: string
- `tripType?`: "MORNING" | "AFTERNOON"
- `name?`: string
- `totalDistanceKm?`: number
- `estimatedMinutes?`: number
- `manualOrder?`: boolean
- `roadBased?`: boolean
- `updatedAt?`: datetime
- `stops?`: RouteStopDto[]

### RouteStopDto

- `id?`: number
- `stopOrder?`: number
- `stopType?`: "START" | "PICKUP" | "SCHOOL" | "DROPOFF"
- `name?`: string
- `latitude?`: number
- `longitude?`: number
- `studentId?`: number
- `schoolId?`: number
- `distanceFromPreviousKm?`: number
- `minutesFromPrevious?`: number
- `path?`: string

### SchoolDto

- `id?`: number
- `name?`: string
- `address?`: string
- `latitude?`: number
- `longitude?`: number
- `morningBell?`: string
- `afternoonClose?`: string

### SchoolRequest

- `name`: string
- `address?`: string
- `latitude`: number
- `longitude`: number
- `morningBell?`: string
- `afternoonClose?`: string

### SeatSummary

- `capacity?`: number
- `morningUsed?`: number
- `afternoonUsed?`: number

### SosDto

- `id?`: number
- `status?`: "ACTIVE" | "ACKNOWLEDGED" | "RESOLVED" | "CANCELLED"
- `sosType?`: "ACCIDENT" | "BREAKDOWN" | "CHILD_UNWELL" | "SECURITY_THREAT" | "OTHER"
- `message?`: string
- `latitude?`: number
- `longitude?`: number
- `createdAt?`: datetime
- `tripId?`: number
- `tripType?`: "MORNING" | "AFTERNOON"
- `driverId?`: number
- `driverName?`: string
- `driverPhone?`: string
- `vehicleRegistrationNo?`: string
- `studentsOnBoard?`: number
- `parentsNotified?`: boolean
- `acknowledgedByName?`: string
- `acknowledgedAt?`: datetime
- `resolvedAt?`: datetime
- `resolution?`: string

### SosRequest

- `sosType`: "ACCIDENT" | "BREAKDOWN" | "CHILD_UNWELL" | "SECURITY_THREAT" | "OTHER"
- `message?`: string
- `latitude?`: number
- `longitude?`: number

### StatusRequest

- `status`: "ACTIVE" | "DISABLED"

### StepDto

- `instruction?`: string
- `distanceMeters?`: number
- `road?`: string
- `maneuver?`: string
- `modifier?`: string
- `latitude?`: number
- `longitude?`: number

### StopDto

- `key?`: string
- `order?`: number
- `stopType?`: "START" | "PICKUP" | "SCHOOL" | "DROPOFF"
- `name?`: string
- `latitude?`: number
- `longitude?`: number
- `studentIds?`: number[]
- `distanceFromPreviousKm?`: number
- `minutesFromPrevious?`: number
- `path?`: string
- `done?`: boolean

### StudentDto

- `id?`: number
- `fullName?`: string
- `dateOfBirth?`: date
- `grade?`: string
- `school?`: SchoolDto
- `pickupAddress?`: string
- `pickupLatitude?`: number
- `pickupLongitude?`: number
- `allergies?`: string
- `medicalNotes?`: string
- `emergencyContactName?`: string
- `emergencyContactPhone?`: string
- `pickupPeople?`: PickupPersonDto[]
- `assignment?`: AssignmentSummary
- `parentId?`: number
- `parentName?`: string
- `parentPhone?`: string

### StudentRequest

- `fullName`: string
- `dateOfBirth?`: date
- `schoolId`: number
- `grade?`: string
- `pickupAddress`: string
- `pickupLatitude`: number
- `pickupLongitude`: number
- `allergies?`: string
- `medicalNotes?`: string
- `emergencyContactName?`: string
- `emergencyContactPhone?`: string

### TestCard

- `number?`: string
- `outcome?`: "SUCCESS" | "FAILED"
- `label?`: string

### TicketDto

- `ref?`: string
- `id?`: number
- `kind?`: "COMPLAINT" | "SERVICE_REQUEST"
- `category?`: string
- `requestType?`: "PICKUP_CHANGE" | "DRIVER_CHANGE" | "SCHEDULE_CHANGE" | "DRIVER_LEAVE" | "ADMIN_ASSISTANCE" | "OTHER"
- `subject?`: string
- `message?`: string
- `status?`: "OPEN" | "IN_PROGRESS" | "RESOLVED" | "REJECTED" | "CLOSED"
- `response?`: string
- `createdAt?`: datetime
- `respondedAt?`: datetime
- `respondedByName?`: string
- `submittedById?`: number
- `submittedByName?`: string
- `submittedByRole?`: "PARENT" | "DRIVER" | "ADMIN"
- `submittedByPhone?`: string
- `studentName?`: string
- `againstDriverName?`: string
- `dateFrom?`: date
- `dateTo?`: date

### TicketRequest

- `kind`: "COMPLAINT" | "SERVICE_REQUEST"
- `category?`: string
- `subject?`: string
- `message`: string
- `requestType?`: "PICKUP_CHANGE" | "DRIVER_CHANGE" | "SCHEDULE_CHANGE" | "DRIVER_LEAVE" | "ADMIN_ASSISTANCE" | "OTHER"
- `studentId?`: number
- `againstDriverId?`: number
- `dateFrom?`: date
- `dateTo?`: date

### TicketUpdateRequest

- `status`: "OPEN" | "IN_PROGRESS" | "RESOLVED" | "REJECTED" | "CLOSED"
- `response?`: string

### TrackingDto

- `studentId?`: number
- `studentName?`: string
- `assignment?`: AssignmentSummary
- `trip?`: TripSummaryDto
- `attendanceStatus?`: "EXPECTED" | "ABSENT" | "BOARDED" | "DROPPED_OFF" | "NO_SHOW"
- `boardedAt?`: datetime
- `droppedAt?`: datetime
- `lastLocation?`: LocationPoint
- `live?`: boolean
- `stale?`: boolean
- `secondsSinceUpdate?`: number
- `etaMinutes?`: number
- `stops?`: StopDto[]
- `childStop?`: StopDto
- `statusText?`: string

### TransportRequestDto

- `id?`: number
- `status?`: "PENDING" | "APPROVED" | "REJECTED" | "CANCELLED"
- `plan?`: "BOTH" | "MORNING" | "AFTERNOON"
- `message?`: string
- `monthlyFee?`: number
- `distanceKm?`: number
- `decisionNote?`: string
- `createdAt?`: datetime
- `decidedAt?`: datetime
- `studentId?`: number
- `studentName?`: string
- `grade?`: string
- `schoolName?`: string
- `pickupAddress?`: string
- `pickupLatitude?`: number
- `pickupLongitude?`: number
- `driverId?`: number
- `driverName?`: string
- `vehicleRegistrationNo?`: string
- `parentName?`: string
- `parentPhone?`: string

### TripDetailDto

- `trip?`: TripSummaryDto
- `roster?`: RosterEntry[]
- `stops?`: StopDto[]
- `totalDistanceKm?`: number
- `estimatedMinutes?`: number
- `roadBased?`: boolean
- `startLatitude?`: number
- `startLongitude?`: number
- `activeSos?`: SosDto

### TripSummaryDto

- `id?`: number
- `tripDate?`: date
- `tripType?`: "MORNING" | "AFTERNOON"
- `status?`: "SCHEDULED" | "IN_PROGRESS" | "COMPLETED" | "CANCELLED"
- `scheduledStart?`: string
- `startedAt?`: datetime
- `completedAt?`: datetime
- `driverId?`: number
- `driverName?`: string
- `driverPhone?`: string
- `vehicleRegistrationNo?`: string
- `totalStudents?`: number
- `expected?`: number
- `absent?`: number
- `boarded?`: number
- `droppedOff?`: number
- `noShow?`: number
- `schools?`: number
- `lastLatitude?`: number
- `lastLongitude?`: number
- `lastSpeed?`: number
- `lastHeading?`: number
- `lastLocationAt?`: datetime
- `locationStale?`: boolean

### UpdateProfileRequest

- `fullName`: string
- `email?`: string
- `address?`: string

### UserDto

- `id?`: number
- `fullName?`: string
- `email?`: string
- `phone?`: string
- `role?`: "PARENT" | "DRIVER" | "ADMIN"
- `status?`: "ACTIVE" | "DISABLED"
- `parentId?`: number
- `address?`: string
- `driverId?`: number
- `verificationStatus?`: "PENDING_DOCUMENTS" | "UNDER_REVIEW" | "APPROVED" | "REJECTED"
- `suspended?`: boolean
- `suspensionReason?`: string

### VehicleDto

- `id?`: number
- `registrationNo?`: string
- `model?`: string
- `modelYear?`: number
- `capacity?`: number
- `airConditioned?`: boolean
- `femaleAttendant?`: boolean
- `status?`: "ACTIVE" | "INACTIVE" | "MAINTENANCE"

### VehicleRequest

- `registrationNo`: string
- `model?`: string
- `modelYear?`: number
- `capacity`: number
- `airConditioned?`: boolean
- `femaleAttendant?`: boolean
- `status?`: "ACTIVE" | "INACTIVE" | "MAINTENANCE"

