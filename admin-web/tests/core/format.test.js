import { describe, expect, it } from 'vitest';

import {
  EMPTY,
  addDays,
  currentMonthIso,
  firstName,
  formatClock,
  formatDate,
  formatDateTime,
  formatDistance,
  formatFileSize,
  formatKm,
  formatLongDate,
  formatMinutes,
  formatMoney,
  formatMonth,
  formatNumber,
  formatRating,
  formatShortDay,
  formatTime,
  greeting,
  humanize,
  initials,
  plural,
  secondsSince,
  timeAgo,
  todayIso,
} from '../../src/core/format.js';

describe('dates are shown in Asia/Colombo (UTC+05:30)', () => {
  it('formats a UTC timestamp as Colombo date and time', () => {
    expect(formatDateTime('2026-11-25T08:02:00Z')).toBe('25 Nov 2026, 13:32');
    expect(formatTime('2026-11-25T08:02:00Z')).toBe('13:32');
  });

  it('moves to the next day when Colombo is already past midnight', () => {
    // 19:00 UTC is 00:30 the next day in Colombo.
    expect(formatDate('2026-11-25T19:00:00Z')).toBe('26 Nov 2026');
    expect(formatDateTime('2026-11-25T19:00:00Z')).toBe('26 Nov 2026, 00:30');
  });

  it('keeps a plain date as written, whatever the time zone of the computer', () => {
    expect(formatDate('2026-11-25')).toBe('25 Nov 2026');
    expect(formatLongDate('2026-11-25')).toBe('Wednesday 25 November 2026');
    expect(formatShortDay('2026-11-25')).toBe('Wed 25');
  });

  it('works out today and the current month in Colombo', () => {
    expect(todayIso(new Date('2026-11-30T18:29:00Z'))).toBe('2026-11-30');
    expect(todayIso(new Date('2026-11-30T18:31:00Z'))).toBe('2026-12-01');
    expect(currentMonthIso(new Date('2026-11-30T18:31:00Z'))).toBe('2026-12');
  });

  it('greets by the Colombo hour', () => {
    expect(greeting(new Date('2026-11-25T02:00:00Z'))).toBe('Good morning'); // 07:30
    expect(greeting(new Date('2026-11-25T08:00:00Z'))).toBe('Good afternoon'); // 13:30
    expect(greeting(new Date('2026-11-25T13:00:00Z'))).toBe('Good evening'); // 18:30
  });

  it('shows a dash for missing or unreadable values', () => {
    expect(formatDate(null)).toBe(EMPTY);
    expect(formatDateTime('not a date')).toBe(EMPTY);
    expect(formatTime(undefined)).toBe(EMPTY);
    expect(formatLongDate('')).toBe(EMPTY);
  });

  it('formats months, wall-clock times and date arithmetic', () => {
    expect(formatMonth('2026-11')).toBe('November 2026');
    expect(formatMonth('2026')).toBe(EMPTY);
    expect(formatClock('07:30:00')).toBe('07:30');
    expect(formatClock(null)).toBe(EMPTY);
    expect(addDays('2026-11-25', -29)).toBe('2026-10-27');
    expect(addDays('2026-12-31', 1)).toBe('2027-01-01');
  });
});

describe('money and numbers', () => {
  it('formats Sri Lankan rupees with two decimals and thousands separators', () => {
    expect(formatMoney(3960)).toBe('LKR 3,960.00');
    expect(formatMoney('1234567.5')).toBe('LKR 1,234,567.50');
    expect(formatMoney(0)).toBe('LKR 0.00');
  });

  it('shows a dash when there is no amount', () => {
    expect(formatMoney(null)).toBe(EMPTY);
    expect(formatMoney('')).toBe(EMPTY);
    expect(formatMoney('abc')).toBe(EMPTY);
  });

  it('formats counts, distances and file sizes', () => {
    expect(formatNumber(12345)).toBe('12,345');
    expect(formatKm(12.345)).toBe('12.3 km');
    expect(formatKm(null)).toBe(EMPTY);
    expect(formatFileSize(512)).toBe('512 B');
    expect(formatFileSize(2048)).toBe('2.0 KB');
    expect(formatFileSize(5 * 1024 * 1024)).toBe('5.0 MB');
  });

  it('writes the length of a leg in metres below a kilometre and in kilometres above', () => {
    expect(formatDistance(0.452)).toBe('450 m');
    expect(formatDistance(0.05)).toBe('50 m');
    expect(formatDistance(0)).toBe('0 m');
    expect(formatDistance(0.999)).toBe('1.0 km');
    expect(formatDistance(1)).toBe('1.0 km');
    expect(formatDistance(3.44)).toBe('3.4 km');
    expect(formatDistance('2.5')).toBe('2.5 km');
    expect(formatDistance(null)).toBe(EMPTY);
    expect(formatDistance(undefined)).toBe(EMPTY);
    expect(formatDistance('far')).toBe(EMPTY);
  });

  it('writes a duration in minutes, and in hours and minutes from an hour on', () => {
    expect(formatMinutes(8)).toBe('8 min');
    expect(formatMinutes(0)).toBe('0 min');
    expect(formatMinutes(59.6)).toBe('1 h');
    expect(formatMinutes(60)).toBe('1 h');
    expect(formatMinutes(65)).toBe('1 h 5 min');
    expect(formatMinutes(125)).toBe('2 h 5 min');
    expect(formatMinutes(null)).toBe(EMPTY);
    expect(formatMinutes('soon')).toBe(EMPTY);
  });
});

describe('relative time', () => {
  const now = new Date('2026-11-25T08:00:00Z').getTime();

  it('counts the seconds since a timestamp', () => {
    expect(secondsSince('2026-11-25T07:59:00Z', now)).toBe(60);
    expect(secondsSince(null, now)).toBeNull();
    expect(secondsSince('2026-11-25T08:00:10Z', now)).toBe(0);
  });

  it('describes how long ago something happened', () => {
    expect(timeAgo('2026-11-25T07:59:30Z', now)).toBe('just now');
    expect(timeAgo('2026-11-25T07:56:00Z', now)).toBe('4 min ago');
    expect(timeAgo('2026-11-25T05:00:00Z', now)).toBe('3 h ago');
    expect(timeAgo('2026-11-23T08:00:00Z', now)).toBe('2 days ago');
    expect(timeAgo(null, now)).toBe(EMPTY);
  });
});

describe('text helpers', () => {
  it('turns status codes into words', () => {
    expect(humanize('UNDER_REVIEW')).toBe('Under review');
    expect(humanize('PAID')).toBe('Paid');
    expect(humanize(null)).toBe(EMPTY);
  });

  it('pluralises', () => {
    expect(plural(1, 'driver')).toBe('1 driver');
    expect(plural(2, 'driver')).toBe('2 drivers');
    expect(plural(0, 'entry', 'entries')).toBe('0 entries');
  });

  it('builds initials and first names', () => {
    expect(initials('Ruwan Jayasinghe')).toBe('RJ');
    expect(initials('Madonna')).toBe('M');
    expect(initials('')).toBe('?');
    expect(firstName('Nadeesha Admin')).toBe('Nadeesha');
  });

  it('formats ratings and empty values', () => {
    expect(formatRating(4.666, 3)).toBe('4.7 (3 ratings)');
    expect(formatRating(5, 1)).toBe('5.0 (1 rating)');
    expect(formatRating(null, 0)).toBe('No ratings yet');
  });
});
