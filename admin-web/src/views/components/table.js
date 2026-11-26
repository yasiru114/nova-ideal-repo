// Data table with optional sorting, paging, clickable rows and a built-in empty state.
// Cell content is added through h(), so text from the server is never parsed as markup.
//
// The table is redrawn whenever its rows, sort order or page change. Two things survive a redraw:
// the keyboard focus (on the same row, sort button or pager button) and the selected row.

import { focusableElements, h, setChildren, visuallyHidden } from '../../core/dom.js';
import { button } from './button.js';
import { emptyState } from './states.js';

function compare(a, b) {
  if (a === null || a === undefined || a === '') {
    return b === null || b === undefined || b === '' ? 0 : 1;
  }
  if (b === null || b === undefined || b === '') {
    return -1;
  }
  if (typeof a === 'number' && typeof b === 'number') {
    return a - b;
  }
  return String(a).localeCompare(String(b), 'en', { numeric: true, sensitivity: 'base' });
}

/**
 * @param caption     accessible name of the table (read by screen readers, not shown)
 * @param columns     [{ key, label, render(row), sortValue(row), align: 'right', nowrap: true }]
 *                    render returns a node or text; without it the cell shows row[key].
 *                    nowrap keeps the cells of a column on one line (dates, amounts, numbers).
 * @param rows        the records
 * @param rowKey      (row) => unique key, used to mark the selected row
 * @param onRowClick  (row) => void; makes rows focusable and clickable
 * @param rowLabel    (row) => accessible name of a clickable row ("Open Sanuli Perera")
 * @param selectedKey key of the row to highlight
 * @param empty       { title, message } shown when there are no rows
 * @param pageSize    rows per page; paging controls appear only when needed
 */
export function createTable({
  caption,
  columns,
  rows = [],
  rowKey = (row) => row.id,
  onRowClick = null,
  rowLabel = null,
  selectedKey = null,
  empty = { title: 'Nothing to show yet' },
  pageSize = 25,
}) {
  const element = h('div', { class: 'table-block' });
  let currentRows = rows;
  let emptyOptions = empty;
  let selected = selectedKey;
  let sort = null; // { key, direction: 1 | -1 }
  let page = 0;

  const isSelected = (key) => selected !== null && selected !== undefined && String(key) === String(selected);
  const rowElements = () => Array.from(element.querySelectorAll('tr[data-row-key]'));

  function sortedRows() {
    if (!sort) {
      return currentRows;
    }
    const column = columns.find((candidate) => candidate.key === sort.key);
    const valueOf = column.sortValue ?? ((row) => row[column.key]);
    return [...currentRows].sort((a, b) => compare(valueOf(a), valueOf(b)) * sort.direction);
  }

  function toggleSort(column) {
    sort = sort && sort.key === column.key ? { key: column.key, direction: -sort.direction } : { key: column.key, direction: 1 };
    page = 0;
    render();
  }

  function headerCell(column) {
    const sortable = Boolean(column.sortValue) || column.sortable === true;
    const active = sort && sort.key === column.key;
    const ariaSort = active ? (sort.direction === 1 ? 'ascending' : 'descending') : sortable ? 'none' : null;
    const content = sortable
      ? h(
          'button',
          { type: 'button', class: 'table__sort', dataset: { sortKey: column.key }, onClick: () => toggleSort(column) },
          column.label,
          h('span', { class: 'table__sort-mark', 'aria-hidden': 'true' }, active ? (sort.direction === 1 ? ' ▲' : ' ▼') : ''),
        )
      : column.label;
    return h('th', { scope: 'col', class: column.align === 'right' ? 'is-right' : null, 'aria-sort': ariaSort }, content);
  }

  /** aria-current marks the row whose detail is open; aria-selected is only valid inside a grid. */
  function markSelected(tr) {
    const on = isSelected(tr.dataset.rowKey);
    tr.classList.toggle('is-selected', on);
    if (on) {
      tr.setAttribute('aria-current', 'true');
    } else {
      tr.removeAttribute('aria-current');
    }
  }

  function bodyRow(row) {
    const cells = columns.map((column) =>
      h('td', { class: [column.align === 'right' && 'is-right', column.nowrap && 'is-nowrap'] }, column.render ? column.render(row) : row[column.key]),
    );
    const tr = h('tr', { class: onRowClick ? 'is-clickable' : null, dataset: { rowKey: rowKey(row) } }, cells);
    markSelected(tr);
    if (onRowClick) {
      tr.tabIndex = 0;
      if (rowLabel) {
        tr.setAttribute('aria-label', rowLabel(row));
      }
      tr.addEventListener('click', (event) => {
        // Buttons and links inside the row do their own thing.
        if (!event.target.closest('button, a, input, select, label')) {
          onRowClick(row);
        }
      });
      tr.addEventListener('keydown', (event) => {
        if (event.target === tr && (event.key === 'Enter' || event.key === ' ')) {
          event.preventDefault();
          onRowClick(row);
        }
      });
    }
    return tr;
  }

  function goToPage(next) {
    page = next;
    render();
  }

  function pager(total) {
    const pages = Math.ceil(total / pageSize);
    if (pages <= 1) {
      return null;
    }
    const first = page * pageSize + 1;
    const last = Math.min(total, (page + 1) * pageSize);
    const previous = button({ label: 'Previous', size: 'sm', disabled: page === 0, onClick: () => goToPage(page - 1) });
    const next = button({ label: 'Next', size: 'sm', disabled: page >= pages - 1, onClick: () => goToPage(page + 1) });
    previous.dataset.pager = 'previous';
    next.dataset.pager = 'next';
    return h('div', { class: 'table__pager' }, h('span', { class: 'table__pager-text', role: 'status' }, `Showing ${first}–${last} of ${total}`), previous, next);
  }

  // ---- keyboard focus across a redraw

  /** Describes the part of the table that has the keyboard focus, or null when the focus is elsewhere. */
  function focusedPart() {
    const active = document.activeElement;
    if (!active || !element.contains(active)) {
      return null;
    }
    const row = active.closest('tr[data-row-key]');
    if (row) {
      // The row itself, or the n-th control inside it (an action button).
      return { rowKey: row.dataset.rowKey, control: active === row ? -1 : focusableElements(row).indexOf(active) };
    }
    if (active.dataset.sortKey) {
      return { sortKey: active.dataset.sortKey };
    }
    if (active.dataset.pager) {
      return { pager: active.dataset.pager };
    }
    return active.classList.contains('table-wrap') ? { scrollArea: true } : null;
  }

  /** Finds the same part in the redrawn table. */
  function partElement(part) {
    if (part.rowKey !== undefined) {
      const row = rowElements().find((candidate) => candidate.dataset.rowKey === part.rowKey);
      return row ? focusableElements(row)[part.control] ?? row : null;
    }
    if (part.sortKey) {
      return Array.from(element.querySelectorAll('[data-sort-key]')).find((candidate) => candidate.dataset.sortKey === part.sortKey);
    }
    if (part.pager) {
      // On the first or last page one of the two buttons is disabled: use the other one.
      const buttons = Array.from(element.querySelectorAll('[data-pager]'));
      return buttons.find((candidate) => candidate.dataset.pager === part.pager && !candidate.disabled) ?? buttons.find((candidate) => !candidate.disabled);
    }
    return element.querySelector('.table-wrap');
  }

  // ---- sideways scrolling

  /**
   * A table wider than its card scrolls sideways inside it. While it does, the scrolling area can
   * be reached with Tab so that the arrow keys scroll it; otherwise it is not a tab stop.
   */
  function updateScrollArea() {
    const wrap = element.querySelector('.table-wrap');
    if (!wrap) {
      return;
    }
    if (wrap.scrollWidth > wrap.clientWidth + 1) {
      wrap.tabIndex = 0;
      wrap.setAttribute('role', 'region');
      wrap.setAttribute('aria-label', `${caption} (scrolls sideways)`);
    } else if (document.activeElement !== wrap) {
      wrap.removeAttribute('tabindex');
      wrap.removeAttribute('role');
      wrap.removeAttribute('aria-label');
    }
  }
  if (typeof ResizeObserver === 'function') {
    new ResizeObserver(updateScrollArea).observe(element);
  }

  function render() {
    const focused = focusedPart();
    if (currentRows.length === 0) {
      setChildren(element, emptyState(emptyOptions));
      return;
    }
    const all = sortedRows();
    const lastPage = Math.max(0, Math.ceil(all.length / pageSize) - 1);
    page = Math.min(page, lastPage);
    const visible = all.slice(page * pageSize, (page + 1) * pageSize);
    setChildren(
      element,
      h(
        'div',
        { class: 'table-wrap' },
        h(
          'table',
          { class: 'table' },
          h('caption', null, visuallyHidden(caption)),
          h('thead', null, h('tr', null, columns.map(headerCell))),
          h('tbody', null, visible.map(bodyRow)),
        ),
      ),
      pager(all.length),
    );
    updateScrollArea();
    if (focused) {
      partElement(focused)?.focus();
    }
  }

  render();

  return {
    el: element,
    /** Replaces the rows. `empty` may change the message shown when there are none. */
    setRows(nextRows, { empty: nextEmpty = null } = {}) {
      currentRows = nextRows;
      if (nextEmpty) {
        emptyOptions = nextEmpty;
      }
      render();
    },
    /** Highlights one row. The rows stay in place, so a row that opened a drawer can take the focus back. */
    setSelected(key) {
      selected = key;
      rowElements().forEach(markSelected);
    },
  };
}
