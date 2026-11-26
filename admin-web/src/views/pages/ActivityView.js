// Activity log page: who did what, and when.

import { h } from '../../core/dom.js';
import { formatDateTime, humanize } from '../../core/format.js';
import { button } from '../components/button.js';
import { createListPanel } from '../components/listPanel.js';
import { nameCell, pageHeader, searchInput, selectFilter, setFilterOptions } from '../components/ui.js';

/**
 * @param events  { onFilter({ search, action }), onRefresh() }
 */
export function createActivityView({ events }) {
  let filter = { search: '', action: '' };
  const change = (patch) => {
    filter = { ...filter, ...patch };
    events.onFilter(filter);
  };
  const actionFilter = selectFilter({ label: 'Action', options: [{ value: '', label: 'Any action' }], onChange: (value) => change({ action: value }) });

  const panel = createListPanel({
    noun: 'entry',
    pluralNoun: 'entries',
    filters: [searchInput({ label: 'Search the activity log', placeholder: 'Search by person, action or details', onInput: (value) => change({ search: value }) }), actionFilter],
    emptyAll: { title: 'No activity recorded yet', message: 'Important operations such as approvals, suspensions, reassignments and payments are recorded here with who did them.', iconName: 'activity' },
    table: {
      caption: 'Activity log',
      pageSize: 50,
      columns: [
        { key: 'createdAt', label: 'When', nowrap: true, sortValue: (entry) => entry.createdAt, render: (entry) => formatDateTime(entry.createdAt) },
        { key: 'actorName', label: 'Who', sortValue: (entry) => entry.actorName, render: (entry) => entry.actorName ?? 'System' },
        { key: 'action', label: 'Action', sortValue: (entry) => entry.action, render: (entry) => humanize(entry.action) },
        { key: 'entity', label: 'Record', render: (entry) => (entry.entityType ? nameCell(humanize(entry.entityType), entry.entityId ? `No. ${entry.entityId}` : null) : '—') },
        { key: 'details', label: 'Details', render: (entry) => entry.details ?? '—' },
      ],
    },
  });

  return {
    el: h(
      'div',
      { class: 'page__content' },
      pageHeader({
        title: 'Activity log',
        subtitle: 'The most recent 300 recorded operations, newest first',
        actions: button({ label: 'Refresh', iconName: 'refresh', onClick: () => events.onRefresh() }),
      }),
      panel.el,
    ),
    region: panel.region,

    /** actions: the action codes present in the log, for the filter. */
    setActions(actions) {
      setFilterOptions(actionFilter, [{ value: '', label: 'Any action' }, ...actions.map((action) => ({ value: action, label: humanize(action) }))], filter.action);
      // An action that is no longer in the log cannot stay selected.
      if (filter.action && !actions.includes(filter.action)) {
        filter = { ...filter, action: '' };
      }
      return filter;
    },
    showEntries: (rows, total) => panel.showRows(rows, total),
  };
}
