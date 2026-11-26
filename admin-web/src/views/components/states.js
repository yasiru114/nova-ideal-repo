// The three states every page and panel can be in besides "showing data":
// loading (skeleton), empty (a sentence saying what would appear), error (message and Retry).

import { h, setChildren, visuallyHidden } from '../../core/dom.js';
import { button } from './button.js';
import { icon } from './icons.js';

const SKELETON_SHAPES = {
  table: () => Array.from({ length: 6 }, () => h('div', { class: 'skeleton skeleton--row' })),
  cards: () => Array.from({ length: 4 }, () => h('div', { class: 'skeleton skeleton--card' })),
  list: () => Array.from({ length: 4 }, () => h('div', { class: 'skeleton skeleton--item' })),
  detail: () => [
    h('div', { class: 'skeleton skeleton--title' }),
    h('div', { class: 'skeleton skeleton--line' }),
    h('div', { class: 'skeleton skeleton--line skeleton--short' }),
    h('div', { class: 'skeleton skeleton--block' }),
  ],
  map: () => [h('div', { class: 'skeleton skeleton--map' })],
};

/** Grey placeholder blocks shown while data loads. Screen readers hear the label instead. */
export function loadingState({ variant = 'table', label = 'Loading' } = {}) {
  const shapes = (SKELETON_SHAPES[variant] ?? SKELETON_SHAPES.table)();
  return h(
    'div',
    { class: `state state--loading state--loading-${variant}`, role: 'status', 'aria-busy': 'true' },
    visuallyHidden(`${label}…`),
    shapes,
  );
}

/** Shown when a list or panel has nothing in it: says what would appear there. */
export function emptyState({ title, message = '', iconName = 'inbox', action = null }) {
  return h(
    'div',
    { class: 'state state--empty' },
    h('div', { class: 'state__icon' }, icon(iconName, { size: 22 })),
    h('p', { class: 'state__title' }, title),
    message ? h('p', { class: 'state__message' }, message) : null,
    action,
  );
}

const ERROR_TITLES = {
  network: 'Cannot reach the server',
  forbidden: 'Access denied',
  notFound: 'Not found',
  server: 'The server had a problem',
  invalid: 'The server did not accept this request',
};

/**
 * Shown when loading failed. Displays the server's own message and a Retry button.
 * @param error    an ApiError (or any Error)
 * @param onRetry  called when the administrator presses Retry; may return a promise.
 *                 Without it there is no button (asking again would get the same answer).
 */
export function errorState({ error, onRetry = null }) {
  const title = ERROR_TITLES[error?.kind] ?? 'Something went wrong';
  const message = error?.message || 'Please try again.';
  return h(
    'div',
    { class: 'state state--error', role: 'alert' },
    h('div', { class: 'state__icon state__icon--danger' }, icon(error?.kind === 'network' ? 'offline' : 'alert', { size: 22 })),
    h('p', { class: 'state__title' }, title),
    h('p', { class: 'state__message' }, message),
    onRetry ? button({ label: 'Retry', iconName: 'refresh', variant: 'primary', onClick: onRetry }) : null,
  );
}

/**
 * A container that shows exactly one of: loading, error, empty, or content.
 * Views create one region per panel; controllers decide which state it is in.
 */
export function createRegion({ loading = 'table', label = 'Loading', className = '' } = {}) {
  const element = h('div', { class: `region ${className}`.trim() });
  const region = {
    el: element,
    showLoading() {
      setChildren(element, loadingState({ variant: loading, label }));
    },
    showError(error, onRetry) {
      setChildren(element, errorState({ error, onRetry }));
    },
    showEmpty(options) {
      setChildren(element, emptyState(options));
    },
    show(...content) {
      setChildren(element, ...content);
    },
    clear() {
      setChildren(element);
    },
  };
  return region;
}
