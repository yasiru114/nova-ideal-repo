// Formatters. The backend sends timestamps in UTC and plain dates as YYYY-MM-DD;
// everything is shown in Sri Lanka time (Asia/Colombo) and money in Sri Lankan rupees.

import { TIME_ZONE } from '../config.js';

const LOCALE = 'en-GB';

/** Shown wherever a value is missing. */
export const EMPTY = '—';

const dateTimeFormat = new Intl.DateTimeFormat(LOCALE, {
  timeZone: TIME_ZONE, day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
});
const timeFormat = new Intl.DateTimeFormat(LOCALE, {
  timeZone: TIME_ZONE, hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
});
const zonedDateFormat = new Intl.DateTimeFormat(LOCALE, {
  timeZone: TIME_ZONE, day: 'numeric', month: 'short', year: 'numeric',
});
const plainDateFormat = new Intl.DateTimeFormat(LOCALE, {
  timeZone: 'UTC', day: 'numeric', month: 'short', year: 'numeric',
});
const longDateFormat = new Intl.DateTimeFormat(LOCALE, {
  timeZone: 'UTC', weekday: 'long', day: 'numeric', month: 'long', year: 'numeric',
});
const shortDayFormat = new Intl.DateTimeFormat(LOCALE, { timeZone: 'UTC', weekday: 'short', day: 'numeric' });
const monthFormat = new Intl.DateTimeFormat(LOCALE, { timeZone: 'UTC', month: 'long', year: 'numeric' });
const isoPartsFormat = new Intl.DateTimeFormat('en-CA', {
  timeZone: TIME_ZONE, year: 'numeric', month: '2-digit', day: '2-digit',
});
const hourFormat = new Intl.DateTimeFormat(LOCALE, { timeZone: TIME_ZONE, hour: 'numeric', hourCycle: 'h23' });
const moneyFormat = new Intl.NumberFormat('en-LK', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
const numberFormat = new Intl.NumberFormat('en-LK');

const PLAIN_DATE = /^(\d{4})-(\d{2})-(\d{2})$/;
const MONTH = /^(\d{4})-(\d{2})$/;

function toDate(value) {
  if (value === null || value === undefined || value === '') {
    return null;
  }
  const date = value instanceof Date ? value : new Date(value);
  return Number.isNaN(date.getTime()) ? null : date;
}

function plainDateToUtc(value) {
  const match = PLAIN_DATE.exec(String(value ?? ''));
  return match ? new Date(Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]))) : null;
}

/** "25 Nov 2026" for a plain date (2026-11-25) or for a timestamp shown in Colombo time. */
export function formatDate(value) {
  const plain = plainDateToUtc(value);
  if (plain) {
    return plainDateFormat.format(plain);
  }
  const date = toDate(value);
  return date ? zonedDateFormat.format(date) : EMPTY;
}

/** "Wednesday 25 November 2026" for a plain date. */
export function formatLongDate(value) {
  const plain = plainDateToUtc(value);
  return plain ? longDateFormat.format(plain).replace(',', '') : EMPTY;
}

/** "Wed 25" - short label under a chart bar. */
export function formatShortDay(value) {
  const plain = plainDateToUtc(value);
  return plain ? shortDayFormat.format(plain) : EMPTY;
}

/** "25 Nov 2026, 13:32" in Colombo time. */
export function formatDateTime(value) {
  const date = toDate(value);
  return date ? dateTimeFormat.format(date) : EMPTY;
}

/** "13:32" in Colombo time. */
export function formatTime(value) {
  const date = toDate(value);
  return date ? timeFormat.format(date) : EMPTY;
}

/** A wall-clock time from the server ("07:30:00") shown as "07:30". */
export function formatClock(value) {
  const match = /^(\d{2}):(\d{2})/.exec(String(value ?? ''));
  return match ? `${match[1]}:${match[2]}` : EMPTY;
}

/** "November 2026" for a billing month (2026-11). */
export function formatMonth(value) {
  const match = MONTH.exec(String(value ?? ''));
  return match ? monthFormat.format(new Date(Date.UTC(Number(match[1]), Number(match[2]) - 1, 1))) : EMPTY;
}

/** "LKR 3,960.00". */
export function formatMoney(value) {
  const amount = Number(value);
  if (value === null || value === undefined || value === '' || Number.isNaN(amount)) {
    return EMPTY;
  }
  return `LKR ${moneyFormat.format(amount)}`;
}

export function formatNumber(value) {
  const amount = Number(value);
  return value === null || value === undefined || Number.isNaN(amount) ? EMPTY : numberFormat.format(amount);
}

export function formatKm(value) {
  const km = Number(value);
  return value === null || value === undefined || Number.isNaN(km) ? EMPTY : `${km.toFixed(1)} km`;
}

/** The length of one leg of a route: "450 m" below a kilometre, "3.4 km" from there on. */
export function formatDistance(value) {
  const km = Number(value);
  if (value === null || value === undefined || Number.isNaN(km)) {
    return EMPTY;
  }
  const metres = Math.round(km * 100) * 10;
  return metres < 1000 ? `${metres} m` : `${km.toFixed(1)} km`;
}

/** "8 min", and "1 h 5 min" from an hour on. */
export function formatMinutes(value) {
  const minutes = Number(value);
  if (value === null || value === undefined || Number.isNaN(minutes)) {
    return EMPTY;
  }
  const whole = Math.round(minutes);
  if (whole < 60) {
    return `${whole} min`;
  }
  const rest = whole % 60;
  return rest === 0 ? `${Math.floor(whole / 60)} h` : `${Math.floor(whole / 60)} h ${rest} min`;
}

export function formatFileSize(bytes) {
  const size = Number(bytes);
  if (bytes === null || bytes === undefined || Number.isNaN(size)) {
    return EMPTY;
  }
  if (size < 1024) {
    return `${size} B`;
  }
  if (size < 1024 * 1024) {
    return `${(size / 1024).toFixed(1)} KB`;
  }
  return `${(size / (1024 * 1024)).toFixed(1)} MB`;
}

/** Today's date in Colombo as YYYY-MM-DD (the format the API expects). */
export function todayIso(now = new Date()) {
  return isoPartsFormat.format(now);
}

/** The current month in Colombo as YYYY-MM. */
export function currentMonthIso(now = new Date()) {
  return todayIso(now).slice(0, 7);
}

/** Adds days to a YYYY-MM-DD date and returns the same format. */
export function addDays(isoDate, days) {
  const date = plainDateToUtc(isoDate);
  if (!date) {
    return isoDate;
  }
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

/** Whole seconds between a timestamp and now; null when the timestamp is missing. */
export function secondsSince(value, now = Date.now()) {
  const date = toDate(value);
  return date ? Math.max(0, Math.floor((Number(now) - date.getTime()) / 1000)) : null;
}

/** "just now", "4 min ago", "3 h ago", "2 days ago". */
export function timeAgo(value, now = Date.now()) {
  const seconds = secondsSince(value, now);
  if (seconds === null) {
    return EMPTY;
  }
  if (seconds < 60) {
    return 'just now';
  }
  const minutes = Math.floor(seconds / 60);
  if (minutes < 60) {
    return `${minutes} min ago`;
  }
  const hours = Math.floor(minutes / 60);
  if (hours < 24) {
    return `${hours} h ago`;
  }
  const days = Math.floor(hours / 24);
  return `${days} ${days === 1 ? 'day' : 'days'} ago`;
}

/** "Good morning" / "Good afternoon" / "Good evening" by the hour in Colombo. */
export function greeting(now = new Date()) {
  const hour = Number(hourFormat.format(now));
  if (hour < 12) {
    return 'Good morning';
  }
  return hour < 17 ? 'Good afternoon' : 'Good evening';
}

/** "Ruwan Jayasinghe" -> "RJ". */
export function initials(name) {
  const words = String(name ?? '').trim().split(/\s+/).filter(Boolean);
  if (words.length === 0) {
    return '?';
  }
  const first = words[0][0];
  const last = words.length > 1 ? words[words.length - 1][0] : '';
  return (first + last).toUpperCase();
}

/** "Ruwan Jayasinghe" -> "Ruwan". */
export function firstName(name) {
  return String(name ?? '').trim().split(/\s+/)[0] || '';
}

/** "UNDER_REVIEW" -> "Under review". */
export function humanize(code) {
  const text = String(code ?? '').replace(/_/g, ' ').trim().toLowerCase();
  return text ? text[0].toUpperCase() + text.slice(1) : EMPTY;
}

/** plural(1, 'driver') -> "1 driver"; plural(2, 'driver') -> "2 drivers". */
export function plural(count, singular, pluralForm = `${singular}s`) {
  return `${formatNumber(count)} ${Number(count) === 1 ? singular : pluralForm}`;
}

/** "4.7 (3 ratings)" or "No ratings yet". */
export function formatRating(average, count) {
  if (!count) {
    return 'No ratings yet';
  }
  return `${Number(average).toFixed(1)} (${plural(count, 'rating')})`;
}
