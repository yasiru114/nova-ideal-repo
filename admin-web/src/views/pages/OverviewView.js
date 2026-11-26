// Overview page: today's figures, the week's trips, what needs attention, drivers to verify.

import { h } from '../../core/dom.js';
import { firstName, formatDate, formatLongDate, formatMoney, formatNumber, formatShortDay, greeting, plural, todayIso } from '../../core/format.js';
import { routeHref } from '../../core/router.js';
import { barChart } from '../components/barChart.js';
import { linkButton } from '../components/button.js';
import { icon } from '../components/icons.js';
import { createRegion, emptyState } from '../components/states.js';
import { statusChip } from '../components/statusChip.js';
import { createTable } from '../components/table.js';
import { banner, card, nameCell, oneLine, pageHeader, statCard } from '../components/ui.js';

const ATTENTION_TONE = { SOS: 'danger', VERIFICATION: 'warning', PAYMENT: 'warning', SUPPORT: 'info', DRIVER: 'warning' };

function attentionItem(item) {
  const tone = ATTENTION_TONE[item.kind] ?? 'info';
  const text = h('span', { class: 'attention__text' }, h('span', { class: 'attention__title' }, item.title), item.detail ? h('span', { class: 'attention__detail' }, item.detail) : null);
  const mark = h('span', { class: `attention__mark attention__mark--${tone}`, 'aria-hidden': 'true' }, icon(tone === 'danger' ? 'alert' : 'info', { size: 16 }));
  // Items the server links to a page are links; the rest are plain rows.
  return item.path
    ? h('li', null, h('a', { class: 'attention__item attention__item--link', href: routeHref(item.path) }, mark, text, icon('chevron-right', { size: 16 })))
    : h('li', null, h('div', { class: 'attention__item' }, mark, text));
}

function sosBanner(count) {
  return banner({
    tone: 'danger',
    iconName: 'alert',
    live: true,
    title: count === 1 ? '1 SOS alert is open' : `${count} SOS alerts are open`,
    message: 'A driver has asked for emergency help. Open Live trips to see the vehicle and respond.',
    action: linkButton({ label: 'Open live trips', href: routeHref('/live'), variant: 'danger', iconName: 'arrow-right' }),
  });
}

function statCards({ people, trips, money }) {
  return h(
    'div',
    { class: 'stats' },
    statCard({ label: 'Trips today', value: formatNumber(trips.today), detail: `${trips.inProgress} in progress, ${trips.completedToday} completed`, iconName: 'live', href: routeHref('/live', { tab: 'today' }) }),
    statCard({ label: 'Students on board now', value: formatNumber(trips.studentsOnBoard), detail: `${plural(trips.absentToday, 'student')} marked absent today`, iconName: 'students', href: routeHref('/live') }),
    statCard({ label: 'Drivers', value: formatNumber(people.drivers), detail: `${people.driversApproved} approved, ${people.suspendedDrivers} suspended, ${plural(people.vehicles, 'vehicle')}`, iconName: 'drivers', href: routeHref('/drivers') }),
    statCard({ label: 'Students', value: formatNumber(people.students), detail: `${plural(people.activeAssignments, 'active assignment')}, ${plural(people.parents, 'parent')}`, iconName: 'school', href: routeHref('/students') }),
    statCard({ label: 'Collected this month', value: formatMoney(money.collectedThisMonth), detail: 'Simulated payments (demo mode)', iconName: 'payments', href: routeHref('/payments') }),
    statCard({
      label: 'Outstanding',
      value: formatMoney(money.outstanding),
      detail: plural(money.overdueInvoices, 'overdue invoice'),
      iconName: 'clock',
      tone: money.overdueInvoices > 0 ? 'warning' : 'default',
      href: routeHref('/payments'),
    }),
  );
}

function weekChart(week, today) {
  if (week.length === 0) {
    return emptyState({ title: 'No trips recorded yet', message: 'A bar for each of the last 7 days appears here once drivers start running trips.', iconName: 'live' });
  }
  return barChart({
    description: 'Trips completed out of trips planned, per day.',
    legend: { value: 'Completed', total: 'Planned' },
    bars: week.map((day) => ({ label: formatShortDay(day.date), value: day.completed, total: day.total, highlight: day.date === today })),
  });
}

function attentionList(items) {
  if (items.length === 0) {
    return emptyState({ title: 'Nothing needs attention', message: 'Open SOS alerts, drivers waiting for verification, overdue invoices and open tickets are listed here.', iconName: 'check' });
  }
  return h('ul', { class: 'attention' }, items.map(attentionItem));
}

/**
 * @param user  the signed-in administrator ({ fullName })
 */
export function createOverviewView({ user }) {
  const now = new Date();
  const main = createRegion({ loading: 'cards', label: 'Loading the overview' });
  const pending = createRegion({ loading: 'table', label: 'Loading drivers awaiting verification' });

  const element = h(
    'div',
    { class: 'page__content' },
    pageHeader({ title: `${greeting(now)}, ${firstName(user?.fullName) || 'Administrator'}`, subtitle: formatLongDate(todayIso(now)) }),
    main.el,
    card({
      title: 'Drivers awaiting verification',
      subtitle: 'New drivers cannot accept students until their documents are approved',
      actions: linkButton({ label: 'Open verification', href: routeHref('/verification'), size: 'sm' }),
      content: pending.el,
      flush: true,
    }),
  );

  return {
    el: element,
    regions: { main, pending },

    /** dashboard: the shape produced by DashboardModel (people, trips, money, badges, week, attention). */
    showDashboard(dashboard) {
      main.show(
        dashboard.badges.activeSos > 0 ? sosBanner(dashboard.badges.activeSos) : null,
        statCards(dashboard),
        h(
          'div',
          { class: 'grid grid--2-1' },
          card({ title: 'Trips in the last 7 days', subtitle: 'Completed trips against trips planned', content: weekChart(dashboard.week, todayIso(now)) }),
          card({ title: 'Needs attention', content: attentionList(dashboard.attention) }),
        ),
      );
    },

    /** drivers: DriverProfileDto[] in status UNDER_REVIEW. */
    showPendingDrivers(drivers) {
      if (drivers.length === 0) {
        pending.showEmpty({ title: 'No drivers are waiting', message: 'Drivers who upload their documents for review appear here.', iconName: 'verification' });
        return;
      }
      pending.show(
        createTable({
          caption: 'Drivers awaiting verification',
          rows: drivers,
          pageSize: 8,
          columns: [
            { key: 'fullName', label: 'Driver', render: (driver) => nameCell(driver.fullName, driver.phone, { withAvatar: true }) },
            { key: 'vehicle', label: 'Vehicle', render: (driver) => (driver.vehicle ? nameCell(oneLine(driver.vehicle.registrationNo), driver.vehicle.model) : 'No vehicle yet') },
            { key: 'createdAt', label: 'Registered', nowrap: true, render: (driver) => formatDate(driver.createdAt) },
            { key: 'verificationStatus', label: 'Status', render: (driver) => statusChip('verification', driver.verificationStatus) },
            {
              key: 'actions',
              label: 'Action',
              align: 'right',
              render: (driver) => linkButton({ label: 'Review', ariaLabel: `Review ${driver.fullName}`, href: routeHref(`/verification/${driver.id}`), size: 'sm', variant: 'primary' }),
            },
          ],
        }).el,
      );
    },
  };
}
