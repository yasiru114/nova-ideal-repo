// Bar chart drawn by hand as SVG (no chart library).
// Each bar shows a value against a total, for example trips completed out of trips planned.

import { h, svg } from '../../core/dom.js';

const WIDTH = 640;
const HEIGHT = 240;
const MARGIN = { top: 22, right: 12, bottom: 30, left: 34 };

/** A round axis maximum at or above the largest value (at least 2 so the axis has a middle tick). */
export function axisMaximum(values) {
  const largest = Math.max(0, ...values);
  if (largest <= 2) {
    return 2;
  }
  const step = 10 ** Math.floor(Math.log10(largest));
  const candidates = [1, 2, 4, 5, 10].map((factor) => factor * step);
  const roundTop = candidates.find((candidate) => candidate >= largest) ?? largest;
  // Small counts read better with an even top value (4, 6, 8 ...).
  return largest <= 10 ? Math.ceil(largest / 2) * 2 : roundTop;
}

/**
 * @param description  sentence read by screen readers before the figures
 * @param bars         [{ label, value, total, highlight }]
 * @param legend       { value: 'Completed', total: 'Planned' }
 */
export function barChart({ description, bars, legend }) {
  const plotWidth = WIDTH - MARGIN.left - MARGIN.right;
  const plotHeight = HEIGHT - MARGIN.top - MARGIN.bottom;
  const top = axisMaximum(bars.map((bar) => Math.max(bar.total, bar.value)));
  const y = (value) => MARGIN.top + plotHeight - (value / top) * plotHeight;
  const slot = plotWidth / Math.max(1, bars.length);
  const barWidth = Math.min(48, slot * 0.62);

  const gridLines = [0, top / 2, top].map((tick) =>
    svg(
      'g',
      null,
      svg('line', { class: 'chart__grid', x1: MARGIN.left, x2: WIDTH - MARGIN.right, y1: y(tick), y2: y(tick) }),
      svg('text', { class: 'chart__axis', x: MARGIN.left - 8, y: y(tick) + 4, 'text-anchor': 'end' }, String(tick)),
    ),
  );

  const groups = bars.map((bar, index) => {
    const x = MARGIN.left + slot * index + (slot - barWidth) / 2;
    const centre = x + barWidth / 2;
    const totalHeight = (bar.total / top) * plotHeight;
    const valueHeight = (bar.value / top) * plotHeight;
    return svg(
      'g',
      { class: bar.highlight ? 'chart__group is-highlight' : 'chart__group' },
      svg('title', null, `${bar.label}: ${bar.value} of ${bar.total} ${legend.value.toLowerCase()}`),
      svg('rect', { class: 'chart__bar chart__bar--total', x, y: y(bar.total), width: barWidth, height: Math.max(0, totalHeight), rx: 6 }),
      svg('rect', { class: 'chart__bar chart__bar--value', x, y: y(bar.value), width: barWidth, height: Math.max(0, valueHeight), rx: 6 }),
      svg('text', { class: 'chart__value', x: centre, y: y(Math.max(bar.total, bar.value)) - 6, 'text-anchor': 'middle' }, `${bar.value}/${bar.total}`),
      svg('text', { class: 'chart__label', x: centre, y: HEIGHT - 8, 'text-anchor': 'middle' }, bar.label),
    );
  });

  const summary = `${description} ${bars.map((bar) => `${bar.label}: ${bar.value} of ${bar.total}`).join('; ')}.`;

  return h(
    'figure',
    { class: 'chart' },
    svg('svg', { class: 'chart__svg', viewBox: `0 0 ${WIDTH} ${HEIGHT}`, role: 'img', 'aria-label': summary, preserveAspectRatio: 'xMidYMid meet' }, gridLines, groups),
    h(
      'figcaption',
      { class: 'chart__legend' },
      h('span', { class: 'chart__key chart__key--value' }, legend.value),
      h('span', { class: 'chart__key chart__key--total' }, legend.total),
    ),
  );
}
