// A parent's rating of a driver: stars, who wrote it, and the written feedback.

import { h } from '../../core/dom.js';
import { formatDate } from '../../core/format.js';
import { icon } from './icons.js';
import { longText } from './ui.js';

/** Five stars with `count` filled. Read by screen readers as "4 out of 5 stars". */
export function stars(count) {
  return h(
    'span',
    { class: 'stars', role: 'img', 'aria-label': `${count} out of 5 stars` },
    Array.from({ length: 5 }, (_, index) => icon('star', { size: 14, className: index < count ? 'stars__on' : 'stars__off' })),
  );
}

/** review: ReviewDto. With showDriver the row also names the driver it is about. */
export function reviewRow(review, { showDriver = false } = {}) {
  const meta = [showDriver ? `For ${review.driverName}` : null, `by ${review.parentName}`, formatDate(review.createdAt)].filter(Boolean).join(' · ');
  return h(
    'div',
    { class: 'review' },
    h('div', { class: 'review__head' }, stars(review.stars), h('span', { class: 'review__meta' }, meta)),
    review.feedback ? longText(review.feedback) : h('p', { class: 'muted' }, 'No written feedback.'),
  );
}
