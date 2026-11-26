// Small building blocks shared by the page views: page header, card, stat card, avatar,
// definition list, filter controls and banners.

import { h, uniqueId } from '../../core/dom.js';
import { EMPTY, initials } from '../../core/format.js';
import { icon } from './icons.js';

/** Title row at the top of a page, with optional action buttons on the right. */
export function pageHeader({ title, subtitle = null, actions = null }) {
  return h(
    'header',
    { class: 'page__header' },
    h('div', { class: 'page__titles' }, h('h1', { class: 'page__title', tabindex: '-1' }, title), subtitle ? h('p', { class: 'page__subtitle' }, subtitle) : null),
    actions ? h('div', { class: 'page__actions' }, actions) : null,
  );
}

/** White rounded panel. `title` renders a heading row; `actions` sit at its right. */
export function card({ title = null, subtitle = null, actions = null, content = null, className = '', flush = false }) {
  const head =
    title || subtitle || actions
      ? h(
          'div',
          { class: 'card__header' },
          h('div', null, title ? h('h2', { class: 'card__title' }, title) : null, subtitle ? h('p', { class: 'card__subtitle' }, subtitle) : null),
          actions ? h('div', { class: 'card__actions' }, actions) : null,
        )
      : null;
  return h('section', { class: ['card', flush && 'card--flush', className] }, head, h('div', { class: 'card__body' }, content));
}

/** One headline number with a label and a supporting line. */
export function statCard({ label, value, detail = null, iconName = null, tone = 'default', href = null }) {
  const body = [
    h('div', { class: 'stat__top' }, h('span', { class: 'stat__label' }, label), iconName ? h('span', { class: 'stat__icon' }, icon(iconName, { size: 18 })) : null),
    h('p', { class: 'stat__value' }, value),
    detail ? h('p', { class: 'stat__detail' }, detail) : null,
  ];
  return href ? h('a', { class: `stat stat--${tone} stat--link`, href }, body) : h('div', { class: `stat stat--${tone}` }, body);
}

/** Round badge with a person's initials (decorative: the name is always written next to it). */
export function avatar(name, { size = 'md' } = {}) {
  return h('span', { class: `avatar avatar--${size}`, 'aria-hidden': 'true' }, initials(name));
}

/**
 * Keeps a value that reads as one piece on one line: a number plate, an invoice number, a
 * reference. Without it a browser may wrap "WP CAB-1234" after the hyphen. Nothing in, nothing out.
 */
export function oneLine(text) {
  return text === null || text === undefined || text === '' ? null : h('span', { class: 'nowrap' }, text);
}

/**
 * An e-mail address that may wrap after the "@" and before each dot, and nowhere else.
 * An address has no spaces, so in a narrow column the browser would otherwise cut it wherever the
 * line ends ("kamal@novas" / "ys.lk"). The <wbr> elements only mark where a line may end: the text
 * and what is copied from it stay the same. Nothing in, nothing out.
 */
export function emailText(email) {
  if (email === null || email === undefined || email === '') {
    return null;
  }
  // "kamal.perera@novasys.lk" -> "kamal", ".perera@", "novasys", ".lk"
  const pieces = String(email).match(/\.?[^.@]*@?/g).filter(Boolean);
  return h('span', { class: 'email' }, pieces.map((piece, index) => (index === 0 ? piece : [h('wbr'), piece])));
}

/** A name with a second line under it, used in table cells. Both lines may be text or a node. */
export function nameCell(name, secondary = null, { withAvatar = false } = {}) {
  return h(
    'div',
    { class: 'name-cell' },
    withAvatar ? avatar(name, { size: 'sm' }) : null,
    h('div', { class: 'name-cell__text' }, h('span', { class: 'name-cell__name' }, name || EMPTY), secondary ? h('span', { class: 'name-cell__secondary' }, secondary) : null),
  );
}

/**
 * Label/value pairs. items: [{ label, value }] where value is text or a node.
 * Missing values show a dash so the layout stays aligned.
 */
export function detailList(items, { columns = 2 } = {}) {
  return h(
    'dl',
    { class: `details details--${columns}` },
    items
      .filter(Boolean)
      .map((item) =>
        h('div', { class: ['details__item', item.wide && 'details__item--wide'] }, h('dt', null, item.label), h('dd', null, item.value === null || item.value === undefined || item.value === '' ? EMPTY : item.value)),
      ),
  );
}

/** Small heading inside a panel. */
export function sectionTitle(text, count = null) {
  return h('h3', { class: 'section-title' }, text, count === null ? null : h('span', { class: 'section-title__count' }, String(count)));
}

/** Search box with a visible label for screen readers and a search icon. */
export function searchInput({ label, placeholder = 'Search', value = '', onInput }) {
  const id = uniqueId('search');
  const input = h('input', { id, type: 'search', class: 'input input--search', placeholder, autocomplete: 'off', value });
  input.addEventListener('input', () => onInput(input.value));
  return h('div', { class: 'filter filter--search' }, h('label', { class: 'visually-hidden', for: id }, label), icon('search', { size: 16, className: 'filter__icon' }), input);
}

/** Labelled drop-down used in filter bars. options: [{ value, label }] */
export function selectFilter({ label, options, value = '', onChange }) {
  const id = uniqueId('filter');
  const select = h(
    'select',
    { id, class: 'input input--select input--compact' },
    options.map((option) => h('option', { value: option.value }, option.label)),
  );
  select.value = value;
  select.addEventListener('change', () => onChange(select.value));
  return h('div', { class: 'filter' }, h('label', { class: 'filter__label', for: id }, label), select);
}

/** Replaces the choices of a selectFilter (for lists that are only known after loading). */
export function setFilterOptions(filterElement, options, value = '') {
  const select = filterElement.querySelector('select');
  select.replaceChildren(...options.map((option) => h('option', { value: option.value }, option.label)));
  select.value = options.some((option) => String(option.value) === String(value)) ? value : '';
}

/** "Showing 4 of 12 students" under a filter bar; announced politely when it changes. */
export function resultCount() {
  const element = h('p', { class: 'result-count', role: 'status' });
  return {
    el: element,
    set(shown, total, noun, pluralNoun = `${noun}s`) {
      const name = total === 1 ? noun : pluralNoun;
      element.textContent = shown === total ? `${total} ${name}` : `Showing ${shown} of ${total} ${name}`;
    },
    clear() {
      element.textContent = '';
    },
  };
}

/** Labelled date or month input used in filter bars. */
export function dateFilter({ label, value = '', type = 'date', min = null, max = null, onChange }) {
  const id = uniqueId('filter');
  const input = h('input', { id, type, class: 'input input--compact', min, max, value });
  input.addEventListener('change', () => onChange(input.value));
  return h('div', { class: 'filter' }, h('label', { class: 'filter__label', for: id }, label), input);
}

/**
 * A small group of buttons of which exactly one is pressed (Morning | Afternoon).
 * Returns { el, setValue(value) }.
 */
export function segmented({ label, options, value, onChange }) {
  const buttons = options.map((option) =>
    h('button', { type: 'button', class: 'segmented__option', dataset: { value: option.value }, onClick: () => onChange(option.value) }, option.label),
  );
  const paint = (current) => {
    for (const element of buttons) {
      const pressed = element.dataset.value === String(current);
      element.setAttribute('aria-pressed', String(pressed));
      element.classList.toggle('is-active', pressed);
    }
  };
  paint(value);
  return { el: h('div', { class: 'segmented', role: 'group', 'aria-label': label }, buttons), setValue: paint };
}

/** Row that holds filter controls above a table. */
export function filterBar(...controls) {
  return h('div', { class: 'filter-bar' }, controls);
}

/**
 * A coloured strip with a message, for things the administrator must not miss.
 * tone: 'info' | 'warning' | 'danger'
 */
export function banner({ tone = 'info', title = null, message, action = null, iconName = 'info', live = false }) {
  return h(
    'div',
    { class: `banner banner--${tone}`, role: live ? 'alert' : null },
    h('span', { class: 'banner__icon' }, icon(iconName, { size: 18 })),
    h('div', { class: 'banner__text' }, title ? h('strong', { class: 'banner__title' }, title) : null, h('div', { class: 'banner__message' }, message)),
    action,
  );
}

/** Text that keeps its line breaks (complaints, notes). Still plain text: nothing is parsed. */
export function longText(text) {
  return h('p', { class: 'long-text' }, text || EMPTY);
}

/** A list of rows separated by lines. Each item is a node. */
export function simpleList(items, { label = null } = {}) {
  return h('ul', { class: 'simple-list', 'aria-label': label }, items.map((item) => h('li', { class: 'simple-list__item' }, item)));
}
