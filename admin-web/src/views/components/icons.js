// Line icons drawn as inline SVG (24 x 24 grid, 2 px stroke). No icon font and no CDN.
// Icons are decorative: the text next to them carries the meaning, so they are hidden from screen readers.

import { svg } from '../../core/dom.js';

const p = (d) => ['path', { d }];
const c = (cx, cy, r) => ['circle', { cx, cy, r }];
const r = (x, y, width, height, rx) => ['rect', { x, y, width, height, rx }];

const ICONS = {
  overview: [p('M18 20V10'), p('M12 20V4'), p('M6 20v-6')],
  live: [p('M21 10c0 7-9 13-9 13s-9-6-9-13a9 9 0 0 1 18 0z'), c(12, 10, 3)],
  students: [p('M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2'), c(9, 7, 4), p('M23 21v-2a4 4 0 0 0-3-3.87'), p('M16 3.13a4 4 0 0 1 0 7.75')],
  parents: [p('M3 9l9-7 9 7v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z'), p('M9 22V12h6v10')],
  drivers: [p('M4 17V6a3 3 0 0 1 3-3h10a3 3 0 0 1 3 3v11'), p('M3 17h18'), p('M4 11h16'), c(7.5, 19.5, 1.5), c(16.5, 19.5, 1.5)],
  verification: [p('M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z'), p('M9 12l2 2 4-4')],
  routes: [c(6, 19, 3), c(18, 5, 3), p('M9 19h8.5a3.5 3.5 0 0 0 0-7h-11a3.5 3.5 0 0 1 0-7H15')],
  assignments: [
    p('M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71'),
    p('M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71'),
  ],
  payments: [r(1, 4, 22, 16, 2), p('M1 10h22')],
  support: [p('M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z')],
  reports: [p('M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z'), p('M14 2v6h6'), p('M16 13H8'), p('M16 17H8'), p('M10 9H8')],
  notify: [p('M11 5L6 9H2v6h4l5 4V5z'), p('M19.07 4.93a10 10 0 0 1 0 14.14'), p('M15.54 8.46a5 5 0 0 1 0 7.07')],
  activity: [p('M8 6h13'), p('M8 12h13'), p('M8 18h13'), p('M3 6h.01'), p('M3 12h.01'), p('M3 18h.01')],
  school: [p('M2 3h6a4 4 0 0 1 4 4v14a3 3 0 0 0-3-3H2z'), p('M22 3h-6a4 4 0 0 0-4 4v14a3 3 0 0 1 3-3h7z')],
  bell: [p('M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9'), p('M13.73 21a2 2 0 0 1-3.46 0')],
  menu: [p('M3 12h18'), p('M3 6h18'), p('M3 18h18')],
  close: [p('M18 6L6 18'), p('M6 6l12 12')],
  search: [c(11, 11, 8), p('M21 21l-4.35-4.35')],
  'chevron-right': [p('M9 18l6-6-6-6')],
  'chevron-down': [p('M6 9l6 6 6-6')],
  'arrow-up': [p('M12 19V5'), p('M5 12l7-7 7 7')],
  'arrow-down': [p('M12 5v14'), p('M19 12l-7 7-7-7')],
  'arrow-right': [p('M5 12h14'), p('M12 5l7 7-7 7')],
  alert: [
    p('M10.29 3.86L1.82 18a2 2 0 0 0 1.71 3h16.94a2 2 0 0 0 1.71-3L13.71 3.86a2 2 0 0 0-3.42 0z'),
    p('M12 9v4'),
    p('M12 17h.01'),
  ],
  check: [p('M20 6L9 17l-5-5')],
  download: [p('M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4'), p('M7 10l5 5 5-5'), p('M12 15V3')],
  'sign-out': [p('M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4'), p('M16 17l5-5-5-5'), p('M21 12H9')],
  lock: [r(3, 11, 18, 11, 2), p('M7 11V7a5 5 0 0 1 10 0v4')],
  refresh: [p('M23 4v6h-6'), p('M1 20v-6h6'), p('M3.51 9a9 9 0 0 1 14.85-3.36L23 10M1 14l4.64 4.36A9 9 0 0 0 20.49 15')],
  eye: [p('M1 12s4-8 11-8 11 8 11 8-4 8-11 8-11-8-11-8z'), c(12, 12, 3)],
  offline: [
    p('M1 1l22 22'),
    p('M16.72 11.06A10.94 10.94 0 0 1 19 12.55'),
    p('M5 12.55a10.94 10.94 0 0 1 5.17-2.39'),
    p('M10.71 5.05A16 16 0 0 1 22.58 9'),
    p('M1.42 9a15.91 15.91 0 0 1 4.7-2.88'),
    p('M8.53 16.11a6 6 0 0 1 6.95 0'),
    p('M12 20h.01'),
  ],
  plus: [p('M12 5v14'), p('M5 12h14')],
  edit: [p('M17 3a2.828 2.828 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5L17 3z')],
  user: [p('M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2'), c(12, 7, 4)],
  star: [p('M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z')],
  phone: [
    p(
      'M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72 12.84 12.84 0 0 0 .7 2.81 2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45 12.84 12.84 0 0 0 2.81.7A2 2 0 0 1 22 16.92z',
    ),
  ],
  clock: [c(12, 12, 10), p('M12 6v6l4 2')],
  info: [c(12, 12, 10), p('M12 16v-4'), p('M12 8h.01')],
  send: [p('M22 2L11 13'), p('M22 2l-7 20-4-9-9-4 20-7z')],
  ban: [c(12, 12, 10), p('M4.93 4.93l14.14 14.14')],
  calendar: [r(3, 4, 18, 18, 2), p('M16 2v4'), p('M8 2v4'), p('M3 10h18')],
  file: [p('M13 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V9z'), p('M13 2v7h7')],
  inbox: [p('M22 12h-6l-2 3h-4l-2-3H2'), p('M5.45 5.11L2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-6.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11z')],
};

/** Returns an SVG element for a named icon; unknown names fall back to the info icon. */
export function icon(name, { size = 18, className = '' } = {}) {
  const shapes = ICONS[name] ?? ICONS.info;
  return svg(
    'svg',
    {
      class: `icon ${className}`.trim(),
      width: size,
      height: size,
      viewBox: '0 0 24 24',
      fill: 'none',
      stroke: 'currentColor',
      'stroke-width': 2,
      'stroke-linecap': 'round',
      'stroke-linejoin': 'round',
      'aria-hidden': 'true',
      focusable: 'false',
    },
    shapes.map(([tag, attributes]) => svg(tag, attributes)),
  );
}
