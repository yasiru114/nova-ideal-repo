// The route table: which address shows which page, and the sidebar that links to them.
//
// Route fields:
//   path        address after "#", ":id" marks a parameter
//   page        name of the page; marks the active sidebar link, and routes that share a page
//               share one controller instance ("/drivers" and "/drivers/3")
//   title       shown in the top bar and the browser tab
//   controller  the page controller class the router creates
//   layout      'shell' (sidebar and top bar, the default) or 'bare' (sign-in)
//   access      'admin' (signed in, the default), 'guest' (sign-in page) or 'anyone'

import { AccessDeniedController } from './controllers/AccessDeniedController.js';
import { ActivityController } from './controllers/ActivityController.js';
import { AssignmentsController } from './controllers/AssignmentsController.js';
import { DriversController } from './controllers/DriversController.js';
import { LiveTripsController } from './controllers/LiveTripsController.js';
import { LoginController } from './controllers/LoginController.js';
import { NotFoundController } from './controllers/NotFoundController.js';
import { NotifyController } from './controllers/NotifyController.js';
import { OverviewController } from './controllers/OverviewController.js';
import { ParentsController } from './controllers/ParentsController.js';
import { PaymentsController } from './controllers/PaymentsController.js';
import { ReportsController } from './controllers/ReportsController.js';
import { RoutesController } from './controllers/RoutesController.js';
import { StudentsController } from './controllers/StudentsController.js';
import { SupportController } from './controllers/SupportController.js';
import { VerificationController } from './controllers/VerificationController.js';
import { ticketRef } from './models/SupportModel.js';

export const HOME_PATH = '/overview';
export const LOGIN_PATH = '/login';

export const routes = [
  { path: '/', redirect: HOME_PATH },
  { path: LOGIN_PATH, page: 'login', title: 'Sign in', controller: LoginController, layout: 'bare', access: 'guest' },
  { path: '/overview', page: 'overview', title: 'Overview', controller: OverviewController },
  { path: '/live', page: 'live', title: 'Live trips', controller: LiveTripsController },
  { path: '/students', page: 'students', title: 'Students', controller: StudentsController },
  { path: '/students/:id', page: 'students', title: 'Students', controller: StudentsController },
  { path: '/parents', page: 'parents', title: 'Parents', controller: ParentsController },
  { path: '/parents/:id', page: 'parents', title: 'Parents', controller: ParentsController },
  { path: '/drivers', page: 'drivers', title: 'Drivers and vehicles', controller: DriversController },
  { path: '/drivers/:id', page: 'drivers', title: 'Drivers and vehicles', controller: DriversController },
  { path: '/verification', page: 'verification', title: 'Verification', controller: VerificationController },
  { path: '/verification/:id', page: 'verification', title: 'Verification', controller: VerificationController },
  { path: '/routes', page: 'routes', title: 'Routes and schools', controller: RoutesController },
  { path: '/assignments', page: 'assignments', title: 'Assignments', controller: AssignmentsController },
  { path: '/payments', page: 'payments', title: 'Payments', controller: PaymentsController },
  { path: '/support', page: 'support', title: 'Support desk', controller: SupportController },
  { path: '/support/:ref', page: 'support', title: 'Support desk', controller: SupportController },
  { path: '/reports', page: 'reports', title: 'Reports', controller: ReportsController },
  { path: '/notify', page: 'notify', title: 'Send notification', controller: NotifyController },
  { path: '/activity', page: 'activity', title: 'Activity log', controller: ActivityController },
  { path: '/access-denied', page: 'access-denied', title: 'Access denied', controller: AccessDeniedController },
];

/** Shown for every address that matches no route above. */
export const notFoundRoute = { path: '*', page: 'not-found', title: 'Page not found', controller: NotFoundController, access: 'anyone' };

/**
 * The sidebar. `badge` names a counter the ShellController keeps up to date:
 * open SOS alerts, drivers waiting for verification, open support tickets.
 */
export const navigation = [
  {
    title: null,
    items: [
      { page: 'overview', path: '/overview', label: 'Overview', iconName: 'overview' },
      { page: 'live', path: '/live', label: 'Live trips', iconName: 'live', badge: 'live', badgeLabel: 'open SOS alerts' },
    ],
  },
  {
    title: 'People',
    items: [
      { page: 'students', path: '/students', label: 'Students', iconName: 'students' },
      { page: 'parents', path: '/parents', label: 'Parents', iconName: 'parents' },
      { page: 'drivers', path: '/drivers', label: 'Drivers and vehicles', iconName: 'drivers' },
      { page: 'verification', path: '/verification', label: 'Verification', iconName: 'verification', badge: 'verification', badgeLabel: 'drivers waiting for verification' },
    ],
  },
  {
    title: 'Operations',
    items: [
      { page: 'routes', path: '/routes', label: 'Routes and schools', iconName: 'routes' },
      { page: 'assignments', path: '/assignments', label: 'Assignments', iconName: 'assignments' },
      { page: 'payments', path: '/payments', label: 'Payments', iconName: 'payments' },
      { page: 'support', path: '/support', label: 'Support desk', iconName: 'support', badge: 'support', badgeLabel: 'open tickets' },
    ],
  },
  {
    title: 'Insight',
    items: [
      { page: 'reports', path: '/reports', label: 'Reports', iconName: 'reports' },
      { page: 'notify', path: '/notify', label: 'Send notification', iconName: 'notify' },
      { page: 'activity', path: '/activity', label: 'Activity log', iconName: 'activity' },
    ],
  },
];

/**
 * The page that shows what a notification is about: { path, query, label }, where label is the
 * text of the link. Returns null when the notification is not about a record of this console.
 *
 * The server says what a notification is about with refType and refId
 * (docs/CLIENT_GUIDE.md, "Notification links").
 */
export function notificationLink({ type, refType, refId } = {}) {
  const id = refId ?? null;
  /** "/drivers/3", or the list page when the notification carries no id. */
  const record = (listPath) => (id === null ? listPath : `${listPath}/${encodeURIComponent(id)}`);

  switch (refType) {
    case 'COMPLAINT':
    case 'SERVICE_REQUEST': {
      const ref = id === null ? null : ticketRef(refType, id);
      return ref ? { path: `/support/${ref}`, label: `Open ticket ${ref}` } : { path: '/support', label: 'Open the support desk' };
    }
    case 'Sos':
      return { path: '/live', label: 'Open live trips' };
    case 'Trip':
      // The trip record opens over the Live trips page.
      return { path: '/live', query: { trip: id }, label: id === null ? 'Open live trips' : 'Open the trip record' };
    case 'Absence':
      return { path: '/live', query: { tab: 'today' }, label: 'Open today\'s trips' };
    case 'Driver':
      // News about documents leads to the verification page, anything else to the driver's profile.
      return type === 'VERIFICATION'
        ? { path: record('/verification'), label: 'Review the driver\'s documents' }
        : { path: record('/drivers'), label: 'Open the driver' };
    case 'Student':
      return { path: record('/students'), label: 'Open the student' };
    case 'Rating':
      return { path: '/support', query: { tab: 'ratings' }, label: 'Open ratings' };
    case 'Invoice':
      return { path: '/payments', label: 'Open invoices' };
    case 'Payment':
      return { path: '/payments', query: { tab: 'transactions' }, label: 'Open transactions' };
    case 'Payout':
      return { path: '/payments', query: { tab: 'settlements' }, label: 'Open settlements' };
    case 'TransportRequest':
    case 'Assignment':
      return { path: '/assignments', label: 'Open assignments' };
    default:
      return null;
  }
}

/**
 * Decides whether an address may be shown. Returns null to continue or a path to go to instead.
 * (This is a convenience for the user; the server checks the token and role on every request.)
 */
export function guardRoute(route, signedIn) {
  const access = route.access ?? 'admin';
  if (access === 'guest') {
    return signedIn ? HOME_PATH : null;
  }
  if (access === 'admin' && !signedIn) {
    return LOGIN_PATH;
  }
  return null;
}
