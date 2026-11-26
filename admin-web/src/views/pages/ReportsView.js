// Reports page: choose a report type and a date range, preview the table, export it as CSV.

import { h, setChildren, uniqueId } from '../../core/dom.js';
import { formatDate, formatDateTime, plural } from '../../core/format.js';
import { button } from '../components/button.js';
import { icon } from '../components/icons.js';
import { createRegion } from '../components/states.js';
import { createTable } from '../components/table.js';
import { card, dateFilter, filterBar, longText, oneLine, pageHeader } from '../components/ui.js';

/** The report types as a group of radio buttons drawn as cards. */
function typePicker(types, selected, onChange) {
  const name = uniqueId('report-type');
  return h(
    'fieldset',
    { class: 'choice-group' },
    h('legend', { class: 'choice-group__legend' }, 'Report type'),
    h(
      'div',
      { class: 'choice-group__options choice-group__options--3' },
      types.map((type) => {
        const input = h('input', { type: 'radio', name, value: type.type, class: 'choice__input', checked: type.type === selected });
        input.addEventListener('change', () => onChange(type.type));
        return h('label', { class: 'choice' }, input, h('span', { class: 'choice__text' }, h('span', { class: 'choice__title' }, type.title), h('span', { class: 'choice__description' }, type.description)));
      }),
    ),
  );
}

const SHORT_CELL = 32;

/**
 * One cell of a report. Short values (dates, number plates, names, amounts) stay on one line;
 * longer text, such as the message of an incident, wraps between words.
 */
function reportCell(value) {
  const text = String(value ?? '');
  return text.length <= SHORT_CELL ? oneLine(text) : longText(text);
}

/**
 * @param types   [{ type, title, description }]
 * @param filter  { type, from, to } the starting choice
 * @param events  { onChange({ type, from, to }), onRefresh(), onExport() }
 */
export function createReportsView({ types, filter: initialFilter, events }) {
  let filter = { ...initialFilter };
  const change = (patch) => {
    filter = { ...filter, ...patch };
    events.onChange(filter);
  };

  const problem = h('p', { class: 'filter-bar__problem', role: 'alert', hidden: true });
  const preview = createRegion({ loading: 'table', label: 'Generating the report' });
  const refreshButton = button({ label: 'Refresh', iconName: 'refresh', onClick: () => events.onRefresh() });
  const exportButton = button({ label: 'Export CSV', variant: 'primary', iconName: 'download', onClick: () => events.onExport() });

  return {
    el: h(
      'div',
      { class: 'page__content' },
      pageHeader({ title: 'Reports', subtitle: 'Preview a report on screen, then export it as a CSV file for a spreadsheet' }),
      card({
        title: 'Choose a report',
        content: [
          typePicker(types, filter.type, (type) => change({ type })),
          filterBar(
            dateFilter({ label: 'From', value: filter.from, onChange: (value) => change({ from: value }) }),
            dateFilter({ label: 'To', value: filter.to, onChange: (value) => change({ to: value }) }),
            h('div', { class: 'filter-bar__actions' }, refreshButton, exportButton),
          ),
          problem,
          h('p', { class: 'muted card__note' }, 'The preview below follows your choices. Each CSV export is recorded in the activity log.'),
        ],
      }),
      card({ flush: true, content: preview.el }),
    ),
    regions: { preview },

    /** Shows or clears the message about the chosen dates, and blocks the buttons while it shows. */
    showProblem(message) {
      problem.hidden = !message;
      setChildren(problem, message ? [icon('alert', { size: 14 }), ' ', message] : null);
      refreshButton.disabled = Boolean(message);
      exportButton.disabled = Boolean(message);
    },

    /**
     * report: { title, from, to, columns: string[], rows: string[][], generatedAt }
     * The title is the server's whole heading ("Trip report"), so it is shown as it is.
     */
    showReport(report) {
      const heading = h(
        'div',
        { class: 'report__head' },
        h('h2', { class: 'card__title' }, report.title),
        h('p', { class: 'card__subtitle' }, `${formatDate(report.from)} to ${formatDate(report.to)} · ${plural(report.rows.length, 'row')} · generated ${formatDateTime(report.generatedAt)}`),
      );
      const table = createTable({
        caption: report.title,
        rows: report.rows.map((cells, index) => ({ index, cells })),
        rowKey: (row) => row.index,
        empty: { title: 'No rows in this period', message: 'Nothing was recorded for this report between the chosen dates. Try a wider date range.', iconName: 'reports' },
        columns: report.columns.map((label, column) => ({
          key: `column-${column}`,
          label,
          sortValue: (row) => row.cells[column],
          render: (row) => reportCell(row.cells[column]),
        })),
      });
      preview.show(heading, table.el);
    },
  };
}
