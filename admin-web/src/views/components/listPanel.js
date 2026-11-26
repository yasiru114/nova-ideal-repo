// The standard list of a page: a card with filters, a result count and a table that can be
// loading, failed, empty, or showing rows.

import { createRegion } from './states.js';
import { createTable } from './table.js';
import { card, filterBar, resultCount } from './ui.js';

/**
 * @param filters        filter controls shown above the table
 * @param noun           what one row is ("student"), for the result count
 * @param table          options for createTable (caption, columns, onRowClick, rowLabel, pageSize)
 * @param emptyAll       { title, message } when there is no data at all
 * @param emptyFiltered  { title, message } when the filters hide every row
 */
export function createListPanel({ title = null, subtitle = null, actions = null, filters = [], noun, pluralNoun = `${noun}s`, table: tableOptions, emptyAll, emptyFiltered = null }) {
  const inner = createRegion({ loading: 'table', label: `Loading ${pluralNoun}` });
  const count = resultCount();
  const table = createTable({ ...tableOptions, rows: [], empty: emptyAll });
  const noMatch = emptyFiltered ?? { title: `No ${pluralNoun} match`, message: 'Change or clear the search and filters to see more.', iconName: 'search' };

  // The count belongs to the rows, so it is cleared whenever the table is not on screen.
  const region = {
    el: inner.el,
    showLoading() {
      count.clear();
      inner.showLoading();
    },
    showError(error, onRetry) {
      count.clear();
      inner.showError(error, onRetry);
    },
  };

  return {
    el: card({ title, subtitle, actions, flush: true, content: [filters.length > 0 ? filterBar(...filters) : null, count.el, inner.el] }),
    region,

    /** rows: the rows after filtering; total: how many there are before filtering. */
    showRows(rows, total = rows.length) {
      count.set(rows.length, total, noun, pluralNoun);
      table.setRows(rows, { empty: total === 0 ? emptyAll : noMatch });
      if (table.el.parentNode !== inner.el) {
        inner.show(table.el);
      }
    },

    setSelected(key) {
      table.setSelected(key);
    },
  };
}
