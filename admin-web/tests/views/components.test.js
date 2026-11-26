import { beforeEach, describe, expect, it, vi } from 'vitest';

import { h } from '../../src/core/dom.js';
import { ApiError, ErrorKind } from '../../src/core/http.js';
import { axisMaximum, barChart } from '../../src/views/components/barChart.js';
import { button, iconButton } from '../../src/views/components/button.js';
import { confirmDialog } from '../../src/views/components/confirmDialog.js';
import { createForm } from '../../src/views/components/form.js';
import { closeAllOverlays, openModal } from '../../src/views/components/modal.js';
import { createRegion, emptyState, errorState, loadingState } from '../../src/views/components/states.js';
import { statusChip, statusLabel } from '../../src/views/components/statusChip.js';
import { createTable } from '../../src/views/components/table.js';
import { createTabs } from '../../src/views/components/tabs.js';
import { createToaster } from '../../src/views/components/toast.js';
import { emailText, nameCell, oneLine } from '../../src/views/components/ui.js';
import { buttonByText, flush, submit, topDialog, type } from '../helpers.js';

const ATTACK = '<img src=x onerror="alert(1)">';

function press(key, options = {}) {
  const event = new KeyboardEvent('keydown', { key, bubbles: true, cancelable: true, ...options });
  (document.activeElement ?? document.body).dispatchEvent(event);
  return event;
}

function deferred() {
  let resolve;
  let reject;
  const promise = new Promise((resolvePromise, rejectPromise) => {
    resolve = resolvePromise;
    reject = rejectPromise;
  });
  return { promise, resolve, reject };
}

describe('modal', () => {
  let app;
  let opener;

  beforeEach(() => {
    opener = h('button', { type: 'button' }, 'Open');
    app = h('div', { id: 'app' }, opener);
    document.body.appendChild(app);
    opener.focus();
  });

  it('is a labelled dialog and makes the page behind it inert', () => {
    const modal = openModal({ title: 'Suspend driver', content: h('p', null, 'Body') });
    const dialog = topDialog();

    expect(dialog.getAttribute('aria-modal')).toBe('true');
    expect(document.getElementById(dialog.getAttribute('aria-labelledby')).textContent).toBe('Suspend driver');
    expect(app.hasAttribute('inert')).toBe(true);
    expect(app.contains(modal.el)).toBe(false);
    expect(document.activeElement).toBe(dialog);
  });

  it('starts in the first field when there is one', () => {
    const input = h('input', { type: 'text' });
    openModal({ title: 'Reason', content: h('div', null, input) });
    expect(document.activeElement).toBe(input);
  });

  it('closes on Escape, gives focus back to the opener and frees the page', () => {
    const onClose = vi.fn();
    openModal({ title: 'Details', content: 'x', onClose });

    const event = press('Escape');

    expect(event.defaultPrevented).toBe(true);
    expect(topDialog()).toBeUndefined();
    expect(onClose).toHaveBeenCalledTimes(1);
    expect(document.activeElement).toBe(opener);
    expect(app.hasAttribute('inert')).toBe(false);
    expect(document.querySelector('[role="dialog"]')).toBeNull();
  });

  it('keeps Tab inside the dialog', () => {
    const first = h('button', { type: 'button' }, 'First');
    const last = h('button', { type: 'button' }, 'Last');
    openModal({ title: 'Trap', content: 'text only', footer: [first, last] });
    const close = buttonByText(topDialog(), 'Close');

    last.focus();
    expect(press('Tab').defaultPrevented).toBe(true);
    expect(document.activeElement).toBe(close);

    expect(press('Tab', { shiftKey: true }).defaultPrevented).toBe(true);
    expect(document.activeElement).toBe(last);

    // In the middle of the dialog the browser moves focus by itself.
    first.focus();
    expect(press('Tab').defaultPrevented).toBe(false);
  });

  it('cannot be dismissed while a request is in flight', () => {
    const modal = openModal({ title: 'Saving', content: 'x' });
    modal.setBusy(true);
    press('Escape');
    buttonByText(topDialog(), 'Close').click();
    expect(modal.isOpen()).toBe(true);

    modal.setBusy(false);
    buttonByText(topDialog(), 'Close').click();
    expect(modal.isOpen()).toBe(false);
  });

  it('gives the keyboard to the dialog on top only', () => {
    const lower = openModal({ title: 'Drawer', content: 'x', variant: 'drawer' });
    const upper = openModal({ title: 'Confirm', content: 'y' });

    press('Escape');
    expect(upper.isOpen()).toBe(false);
    expect(lower.isOpen()).toBe(true);
    expect(app.hasAttribute('inert')).toBe(true);

    press('Escape');
    expect(lower.isOpen()).toBe(false);
    expect(app.hasAttribute('inert')).toBe(false);
  });

  it('closeAllOverlays closes everything, even a busy dialog', () => {
    const first = openModal({ title: 'One', content: 'x' });
    const second = openModal({ title: 'Two', content: 'y' });
    second.setBusy(true);
    closeAllOverlays();
    expect(first.isOpen()).toBe(false);
    expect(second.isOpen()).toBe(false);
  });

  it('closes on a click on the dark area but not on a drag that started inside', () => {
    const modal = openModal({ title: 'Details', content: 'x' });
    const dialog = topDialog();

    dialog.dispatchEvent(new MouseEvent('mousedown', { bubbles: true }));
    modal.el.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    expect(modal.isOpen()).toBe(true);

    modal.el.dispatchEvent(new MouseEvent('mousedown', { bubbles: true }));
    modal.el.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    expect(modal.isOpen()).toBe(false);
  });

  it('shows a hostile title as text', () => {
    openModal({ title: ATTACK, content: ATTACK });
    expect(topDialog().querySelector('img')).toBeNull();
    expect(topDialog().querySelector('.modal__title').textContent).toBe(ATTACK);
  });

  describe('where the focus goes when the dialog closes', () => {
    it('finds the new copy of the opener when the page redrew it meanwhile', () => {
      const other = h('button', { type: 'button', 'aria-label': 'Suspend Asanka Fernando' }, 'Suspend');
      const original = h('button', { type: 'button', 'aria-label': 'Suspend Ruwan Jayasinghe' }, 'Suspend');
      app.append(other, original);
      original.focus();
      const modal = openModal({ title: 'Suspend Ruwan Jayasinghe?', content: 'x' });

      // The list is drawn again while the dialog is open: same button, new element.
      const copy = h('button', { type: 'button', 'aria-label': 'Suspend Ruwan Jayasinghe' }, 'Suspend');
      original.replaceWith(copy);
      modal.close();

      expect(document.activeElement).toBe(copy);
    });

    it('goes to the heading of the page when the opener is gone for good', () => {
      const heading = h('h1', { tabindex: '-1' }, 'Drivers and vehicles');
      app.append(heading);
      const modal = openModal({ title: 'Approve Ruwan Jayasinghe?', content: 'x' });

      opener.remove();
      modal.close();

      expect(document.activeElement).toBe(heading);
    });

    it('goes to the heading of the page when no control opened the dialog', () => {
      const heading = h('h1', { tabindex: '-1' }, 'Support desk');
      app.append(heading);
      opener.blur();
      expect(document.activeElement).toBe(document.body);

      // A drawer that opens because its address was typed, for example #/support/C-3.
      openModal({ title: 'Ticket C-3', content: 'x', variant: 'drawer' });
      press('Escape');

      expect(document.activeElement).toBe(heading);
    });

    it('stays in the dialog underneath when the control there has gone', () => {
      const lower = openModal({ title: 'Driver', content: 'x', variant: 'drawer' });
      const suspend = h('button', { type: 'button' }, 'Suspend driver');
      lower.body.append(suspend);
      suspend.focus();
      const upper = openModal({ title: 'Suspend Ruwan Jayasinghe?', content: 'y' });

      // After the suspension the drawer shows "Reinstate driver" instead.
      suspend.replaceWith(h('button', { type: 'button' }, 'Reinstate driver'));
      upper.close();

      expect(document.activeElement).toBe(lower.dialog);
      expect(lower.isOpen()).toBe(true);
    });

    it('goes to the heading of the page when the opener can no longer take the focus', () => {
      const heading = h('h1', { tabindex: '-1' }, 'Payments');
      app.append(heading);
      const modal = openModal({ title: 'Mark the settlement as paid?', content: 'x' });

      // The action succeeded and the page disabled the button that started it.
      opener.disabled = true;
      modal.close();

      expect(document.activeElement).toBe(heading);
    });
  });
});

describe('form', () => {
  function build(onSubmit, extra = {}) {
    const form = createForm({
      fields: [
        { name: 'reason', label: 'Reason', type: 'textarea', required: true, maxLength: 20 },
        { name: 'capacity', label: 'Seats', type: 'number', min: 1, max: 60, integer: true },
        { name: 'notify', label: 'Notify the driver', type: 'checkbox', value: true },
      ],
      submitLabel: 'Suspend driver',
      onSubmit,
      ...extra,
    });
    document.body.appendChild(form.el);
    return form;
  }

  it('labels every input', () => {
    const form = build(vi.fn());
    for (const field of Object.values(form.fields)) {
      const label = form.el.querySelector(`label[for="${field.input.id}"]`);
      expect(label).not.toBeNull();
    }
    expect(form.fields.reason.input.getAttribute('aria-required')).toBe('true');
  });

  it('checks required fields before sending and focuses the first problem', () => {
    const onSubmit = vi.fn();
    const form = build(onSubmit);

    submit(form.el);

    expect(onSubmit).not.toHaveBeenCalled();
    const { input } = form.fields.reason;
    expect(input.getAttribute('aria-invalid')).toBe('true');
    const error = document.getElementById(input.getAttribute('aria-describedby'));
    expect(error.textContent).toBe('Enter reason');
    expect(document.activeElement).toBe(input);
  });

  it('checks numbers', () => {
    const onSubmit = vi.fn();
    const form = build(onSubmit);
    type(form.fields.reason.input, 'Late again');
    const errorOf = () => form.fields.capacity.el.querySelector('.field__error').textContent;

    type(form.fields.capacity.input, '0');
    submit(form.el);
    expect(errorOf()).toBe('Must be at least 1');

    type(form.fields.capacity.input, '2.5');
    submit(form.el);
    expect(errorOf()).toBe('Enter a whole number');

    type(form.fields.capacity.input, '61');
    submit(form.el);
    expect(errorOf()).toBe('Must be at most 60');
    expect(onSubmit).not.toHaveBeenCalled();
  });

  it('clears a field error as soon as the administrator types', () => {
    const form = build(vi.fn());
    submit(form.el);
    type(form.fields.reason.input, 'L');
    expect(form.fields.reason.input.hasAttribute('aria-invalid')).toBe(false);
    expect(form.fields.reason.el.querySelector('.field__error').hidden).toBe(true);
  });

  it('sends the values and stays disabled while the request is in flight', async () => {
    const request = deferred();
    const onSubmit = vi.fn(() => request.promise);
    const form = build(onSubmit);
    const submitButton = buttonByText(form.el, 'Suspend driver');
    type(form.fields.reason.input, 'Late again');

    submit(form.el);
    expect(onSubmit).toHaveBeenCalledWith({ reason: 'Late again', capacity: '', notify: true }, form);
    expect(submitButton.disabled).toBe(true);
    expect(submitButton.getAttribute('aria-busy')).toBe('true');

    // A second Enter while the first request runs must not send it again.
    submit(form.el);
    expect(onSubmit).toHaveBeenCalledTimes(1);

    request.resolve();
    await flush();
    expect(submitButton.disabled).toBe(false);
    expect(submitButton.hasAttribute('aria-busy')).toBe(false);
  });

  it('shows the server message and its field errors under the matching inputs', async () => {
    const error = new ApiError({
      kind: ErrorKind.INVALID,
      status: 400,
      message: 'Validation failed',
      fieldErrors: { reason: 'must not be blank', somethingElse: 'is not allowed' },
    });
    const form = build(() => Promise.reject(error));
    type(form.fields.reason.input, 'x');

    submit(form.el);
    await flush();

    const banner = form.el.querySelector('[role="alert"]');
    expect(banner.hidden).toBe(false);
    expect(banner.textContent).toBe('Validation failed is not allowed');
    expect(form.fields.reason.el.querySelector('.field__error').textContent).toBe('must not be blank');
    expect(document.activeElement).toBe(form.fields.reason.input);
    expect(buttonByText(form.el, 'Suspend driver').disabled).toBe(false);
  });

  it('runs rules that span fields', () => {
    const onSubmit = vi.fn();
    const form = build(onSubmit, { validate: (values) => (values.reason === 'same' ? { reason: 'Give a different reason' } : {}) });
    type(form.fields.reason.input, 'same');
    submit(form.el);
    expect(onSubmit).not.toHaveBeenCalled();
    expect(form.fields.reason.el.querySelector('.field__error').textContent).toBe('Give a different reason');
  });

  it('keeps typed markup as a plain value', () => {
    const form = build(vi.fn());
    form.setValues({ reason: ATTACK });
    expect(form.el.querySelector('img')).toBeNull();
    expect(form.getValues().reason).toBe(ATTACK);
  });
});

describe('confirmDialog', () => {
  it('starts on Cancel when there is nothing to type', () => {
    confirmDialog({ title: 'Disable account?', message: 'They will not be able to sign in.', confirmLabel: 'Disable account', tone: 'danger', onConfirm: vi.fn() });
    expect(document.activeElement).toBe(buttonByText(topDialog(), 'Cancel'));
    expect(buttonByText(topDialog(), 'Disable account').classList.contains('btn--danger')).toBe(true);
  });

  it('does nothing when cancelled', () => {
    const onConfirm = vi.fn();
    confirmDialog({ title: 'Disable account?', onConfirm });
    buttonByText(topDialog(), 'Cancel').click();
    expect(topDialog()).toBeUndefined();
    expect(onConfirm).not.toHaveBeenCalled();
  });

  it('requires the reason before confirming', async () => {
    const onConfirm = vi.fn(async () => true);
    confirmDialog({
      title: 'Suspend Ruwan Jayasinghe?',
      confirmLabel: 'Suspend driver',
      fields: [{ name: 'reason', label: 'Reason', type: 'textarea', required: true, requiredMessage: 'Give a reason' }],
      onConfirm,
    });
    const dialog = topDialog();

    submit(dialog.querySelector('form'));
    expect(onConfirm).not.toHaveBeenCalled();
    expect(dialog.querySelector('.field__error').textContent).toBe('Give a reason');

    type(dialog.querySelector('textarea'), 'Repeated lateness');
    submit(dialog.querySelector('form'));
    await flush();

    expect(onConfirm).toHaveBeenCalledWith({ reason: 'Repeated lateness' }, expect.any(Object));
    expect(topDialog()).toBeUndefined();
  });

  it('stays open, disabled, while the request runs and when it fails', async () => {
    const request = deferred();
    confirmDialog({ title: 'Send to everyone?', confirmLabel: 'Send', onConfirm: () => request.promise });
    const dialog = topDialog();
    const confirm = buttonByText(dialog, 'Send');

    submit(dialog.querySelector('form'));
    expect(confirm.disabled).toBe(true);
    expect(buttonByText(dialog, 'Cancel').disabled).toBe(true);
    press('Escape');
    expect(topDialog()).toBe(dialog);

    request.resolve(false);
    await flush();
    expect(topDialog()).toBe(dialog);
    expect(confirm.disabled).toBe(false);
  });

  it('shows a server error inside the dialog', async () => {
    let handle;
    handle = confirmDialog({
      title: 'End assignment?',
      fields: [{ name: 'reason', label: 'Reason', required: true }],
      onConfirm: async () => {
        handle.showError(new ApiError({ kind: ErrorKind.CONFLICT, status: 409, message: 'This assignment has already ended.' }));
        return false;
      },
    });
    const dialog = topDialog();
    type(dialog.querySelector('input'), 'Moved');
    submit(dialog.querySelector('form'));
    await flush();
    expect(dialog.querySelector('[role="alert"]').textContent).toBe('This assignment has already ended.');
  });
});

describe('toasts', () => {
  it('announces success politely and failures assertively', () => {
    const toaster = createToaster();
    document.body.appendChild(toaster.el);

    toaster.success('Driver approved.');
    toaster.error('The server had a problem.');

    const polite = toaster.el.querySelector('[role="status"]');
    const assertive = toaster.el.querySelector('[role="alert"]');
    expect(polite.getAttribute('aria-live')).toBe('polite');
    expect(polite.textContent).toContain('Driver approved.');
    expect(assertive.getAttribute('aria-live')).toBe('assertive');
    expect(assertive.textContent).toContain('The server had a problem.');
  });

  it('disappears by itself, unless it is sticky', () => {
    vi.useFakeTimers();
    const toaster = createToaster();
    toaster.success('Saved.');
    toaster.error('SOS raised', { sticky: true });

    vi.advanceTimersByTime(10_000);

    expect(toaster.el.textContent).not.toContain('Saved.');
    expect(toaster.el.textContent).toContain('SOS raised');
  });

  it('can be dismissed and can carry an action', () => {
    const toaster = createToaster();
    const onAction = vi.fn();
    toaster.info('New notification', { actionLabel: 'View', onAction });
    toaster.info('Another one');

    buttonByText(toaster.el, 'View').click();
    expect(onAction).toHaveBeenCalledTimes(1);
    expect(toaster.el.textContent).not.toContain('New notification');

    buttonByText(toaster.el, 'Dismiss message').click();
    expect(toaster.el.querySelectorAll('.toast')).toHaveLength(0);
  });

  it('keeps at most three on screen: the oldest makes room, an alert that stays until closed goes last', () => {
    const toaster = createToaster();
    const messages = () => Array.from(toaster.el.querySelectorAll('.toast__message'), (message) => message.textContent);

    toaster.error('SOS raised', { sticky: true });
    toaster.info('First notification');
    toaster.info('Second notification');
    expect(messages()).toHaveLength(3);

    // A fourth arrives: the oldest one that would have gone away by itself is removed, not the alert.
    toaster.info('Third notification');
    expect(messages().sort()).toEqual(['SOS raised', 'Second notification', 'Third notification']);

    // Dismissing one frees its place, so the next arrival removes nothing.
    buttonByText(toaster.el.querySelector('.toast--info'), 'Dismiss message').click();
    toaster.success('Saved.');
    expect(messages().sort()).toEqual(['SOS raised', 'Saved.', 'Third notification']);

    // Only alerts on screen: the oldest alert gives way to the newest.
    toaster.error('Second SOS', { sticky: true });
    toaster.error('Third SOS', { sticky: true });
    toaster.error('Fourth SOS', { sticky: true });
    expect(messages().sort()).toEqual(['Fourth SOS', 'Second SOS', 'Third SOS']);

    toaster.clear();
    toaster.info('After clearing');
    expect(messages()).toEqual(['After clearing']);
  });

  it('shows a hostile message as text', () => {
    const toaster = createToaster();
    toaster.error(ATTACK);
    expect(toaster.el.querySelector('img')).toBeNull();
    expect(toaster.el.querySelector('.toast__message').textContent).toBe(ATTACK);
    toaster.clear();
    expect(toaster.el.querySelectorAll('.toast')).toHaveLength(0);
  });
});

describe('table', () => {
  const rows = [
    { id: 1, name: 'Ruwan Jayasinghe', seats: 12 },
    { id: 2, name: ATTACK, seats: 8 },
    { id: 3, name: 'Asanka Fernando', seats: 30 },
  ];
  const columns = [
    { key: 'name', label: 'Driver', sortable: true },
    { key: 'seats', label: 'Seats', align: 'right', sortValue: (row) => row.seats, render: (row) => String(row.seats) },
  ];
  const names = (table) => Array.from(table.el.querySelectorAll('tbody tr td:first-child')).map((cell) => cell.textContent);

  it('renders server text as text', () => {
    const table = createTable({ caption: 'Drivers', columns, rows });
    expect(table.el.querySelector('img')).toBeNull();
    expect(names(table)).toContain(ATTACK);
    expect(table.el.querySelector('caption').textContent).toBe('Drivers');
  });

  it('sorts by a column and says so to screen readers', () => {
    const table = createTable({ caption: 'Drivers', columns, rows });
    const sortBy = (label) => buttonByText(table.el, label) ?? Array.from(table.el.querySelectorAll('.table__sort')).find((element) => element.textContent.startsWith(label));

    sortBy('Seats').click();
    expect(Array.from(table.el.querySelectorAll('tbody tr td:last-child')).map((cell) => cell.textContent)).toEqual(['8', '12', '30']);
    expect(table.el.querySelectorAll('th')[1].getAttribute('aria-sort')).toBe('ascending');

    sortBy('Seats').click();
    expect(Array.from(table.el.querySelectorAll('tbody tr td:last-child')).map((cell) => cell.textContent)).toEqual(['30', '12', '8']);
    expect(table.el.querySelectorAll('th')[1].getAttribute('aria-sort')).toBe('descending');
    expect(table.el.querySelectorAll('th')[0].getAttribute('aria-sort')).toBe('none');
  });

  it('opens a row by click or keyboard, but not when a button inside it is used', () => {
    const onRowClick = vi.fn();
    const onAction = vi.fn();
    const table = createTable({
      caption: 'Drivers',
      columns: [...columns, { key: 'actions', label: 'Actions', render: () => button({ label: 'Suspend', onClick: onAction }) }],
      rows,
      onRowClick,
      rowLabel: (row) => `Open ${row.id}`,
      selectedKey: 3,
    });
    document.body.appendChild(table.el);
    const [first, , third] = table.el.querySelectorAll('tbody tr');

    expect(first.tabIndex).toBe(0);
    expect(first.getAttribute('aria-label')).toBe('Open 1');
    expect(third.getAttribute('aria-current')).toBe('true');
    expect(first.hasAttribute('aria-current')).toBe(false);

    first.querySelector('td').click();
    expect(onRowClick).toHaveBeenLastCalledWith(rows[0]);

    first.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }));
    expect(onRowClick).toHaveBeenCalledTimes(2);

    buttonByText(first, 'Suspend').click();
    expect(onAction).toHaveBeenCalledTimes(1);
    expect(onRowClick).toHaveBeenCalledTimes(2);
  });

  it('pages long lists', () => {
    const many = Array.from({ length: 23 }, (unused, index) => ({ id: index + 1, name: `Driver ${index + 1}`, seats: index }));
    const table = createTable({ caption: 'Drivers', columns, rows: many, pageSize: 10 });

    expect(table.el.querySelectorAll('tbody tr')).toHaveLength(10);
    expect(table.el.querySelector('.table__pager-text').textContent).toBe('Showing 1–10 of 23');
    expect(buttonByText(table.el, 'Previous').disabled).toBe(true);

    buttonByText(table.el, 'Next').click();
    buttonByText(table.el, 'Next').click();
    expect(table.el.querySelectorAll('tbody tr')).toHaveLength(3);
    expect(table.el.querySelector('.table__pager-text').textContent).toBe('Showing 21–23 of 23');
    expect(buttonByText(table.el, 'Next').disabled).toBe(true);

    // A filter that leaves fewer rows brings the table back to a page that exists.
    table.setRows(many.slice(0, 4));
    expect(table.el.querySelectorAll('tbody tr')).toHaveLength(4);
    expect(table.el.querySelector('.table__pager')).toBeNull();
  });

  it('marks the columns whose cells stay on one line', () => {
    const table = createTable({
      caption: 'Drivers',
      rows,
      columns: [
        { key: 'name', label: 'Driver' },
        { key: 'since', label: 'Since', nowrap: true, render: () => '12 Nov 2026' },
        { key: 'seats', label: 'Seats', align: 'right', render: (row) => String(row.seats) },
      ],
    });
    const [name, since, seats] = table.el.querySelectorAll('tbody tr:first-child td');

    // Names may wrap between words; a date and a figure may not (see .table td.is-nowrap, td.is-right).
    expect(name.className).toBe('');
    expect(since.className).toBe('is-nowrap');
    expect(seats.className).toBe('is-right');
  });

  it('marks the selected row without replacing the rows', () => {
    const table = createTable({ caption: 'Drivers', columns, rows, onRowClick: () => {}, rowLabel: (row) => `Open ${row.id}` });
    document.body.appendChild(table.el);
    const before = Array.from(table.el.querySelectorAll('tbody tr'));
    before[1].focus();

    table.setSelected(2);

    const after = Array.from(table.el.querySelectorAll('tbody tr'));
    expect(after).toEqual(before);
    expect(after.map((row) => row.getAttribute('aria-current'))).toEqual([null, 'true', null]);
    expect(after[1].classList.contains('is-selected')).toBe(true);
    // The row that opened a drawer is still there to take the focus back when the drawer closes.
    expect(document.activeElement).toBe(before[1]);

    table.setSelected(null);
    expect(table.el.querySelector('[aria-current]')).toBeNull();
    expect(table.el.querySelector('.is-selected')).toBeNull();
  });

  describe('keyboard focus across a redraw', () => {
    const withActions = [...columns, { key: 'actions', label: 'Actions', render: (row) => button({ label: 'Suspend', ariaLabel: `Suspend ${row.id}`, onClick: () => {} }) }];
    const build = (options = {}) => {
      const table = createTable({ caption: 'Drivers', columns: withActions, rows, onRowClick: () => {}, rowLabel: (row) => `Open ${row.id}`, ...options });
      document.body.appendChild(table.el);
      return table;
    };
    const focusedName = () => document.activeElement.getAttribute('aria-label') ?? document.activeElement.textContent.trim();

    it('stays on the same row when the rows are loaded again', () => {
      const table = build();
      table.el.querySelectorAll('tbody tr')[2].focus();

      // A timed refresh brings the same records in another order, as new objects.
      table.setRows([{ ...rows[2] }, { ...rows[0] }, { ...rows[1] }]);

      expect(focusedName()).toBe('Open 3');
      expect(document.activeElement).toBe(table.el.querySelector('tbody tr'));
    });

    it('stays on the same button inside a row', () => {
      const table = build();
      buttonByText(table.el, 'Suspend 2').focus();

      table.setRows(rows.map((row) => ({ ...row })));

      expect(focusedName()).toBe('Suspend 2');
      expect(document.activeElement.isConnected).toBe(true);
    });

    it('stays on the column heading that was used to sort', () => {
      const table = build();
      const seats = () => Array.from(table.el.querySelectorAll('.table__sort')).find((element) => element.textContent.startsWith('Seats'));
      seats().focus();

      seats().click();

      expect(document.activeElement).toBe(seats());
      expect(document.activeElement.closest('th').getAttribute('aria-sort')).toBe('ascending');
    });

    it('stays on the paging buttons, and moves to the other one on the last page', () => {
      const many = Array.from({ length: 23 }, (unused, index) => ({ id: index + 1, name: `Driver ${index + 1}`, seats: index }));
      const table = build({ rows: many, pageSize: 10 });
      buttonByText(table.el, 'Next').focus();

      buttonByText(table.el, 'Next').click();
      expect(focusedName()).toBe('Next');

      // On the last page "Next" is switched off, so the focus moves to "Previous" instead of being lost.
      buttonByText(table.el, 'Next').click();
      expect(buttonByText(table.el, 'Next').disabled).toBe(true);
      expect(focusedName()).toBe('Previous');
    });

    it('does not take the focus from somewhere else on the page', () => {
      const table = build();
      const search = h('input', { type: 'search' });
      document.body.appendChild(search);
      search.focus();

      table.setRows(rows.slice(0, 2));

      expect(document.activeElement).toBe(search);
    });

    it('lets the focus go when the focused row is no longer in the list', () => {
      const table = build();
      table.el.querySelectorAll('tbody tr')[2].focus();

      table.setRows(rows.slice(0, 2));

      expect(table.el.contains(document.activeElement)).toBe(false);
    });
  });

  describe('a table wider than its card', () => {
    const widths = (scrollWidth, clientWidth) => {
      vi.spyOn(Element.prototype, 'scrollWidth', 'get').mockReturnValue(scrollWidth);
      vi.spyOn(Element.prototype, 'clientWidth', 'get').mockReturnValue(clientWidth);
    };

    it('scrolls sideways in an area that the keyboard can reach and that has a name', () => {
      widths(940, 700);
      const table = createTable({ caption: 'Invoices', columns, rows });
      const area = table.el.querySelector('.table-wrap');

      expect(area.tabIndex).toBe(0);
      expect(area.getAttribute('role')).toBe('region');
      expect(area.getAttribute('aria-label')).toBe('Invoices (scrolls sideways)');
      vi.restoreAllMocks();
    });

    it('is not a tab stop while the table fits', () => {
      widths(700, 700);
      const table = createTable({ caption: 'Invoices', columns, rows });
      const area = table.el.querySelector('.table-wrap');

      expect(area.hasAttribute('tabindex')).toBe(false);
      expect(area.hasAttribute('role')).toBe(false);
      expect(area.hasAttribute('aria-label')).toBe(false);
      vi.restoreAllMocks();
    });
  });

  it('says what would appear when there are no rows', () => {
    const table = createTable({ caption: 'Drivers', columns, rows: [], empty: { title: 'No drivers yet', message: 'Drivers appear here after they register in the mobile app.' } });
    expect(table.el.querySelector('table')).toBeNull();
    expect(table.el.textContent).toContain('No drivers yet');
    expect(table.el.textContent).toContain('Drivers appear here after they register in the mobile app.');

    table.setRows([], { empty: { title: 'No drivers match your search' } });
    expect(table.el.textContent).toContain('No drivers match your search');
  });
});

describe('tabs', () => {
  function build(onSelect) {
    const tabs = createTabs({
      label: 'Payments',
      tabs: [
        { id: 'invoices', label: 'Invoices', panel: h('p', null, 'Invoice list') },
        { id: 'transactions', label: 'Transactions', panel: h('p', null, 'Transaction list') },
        { id: 'settlements', label: 'Driver settlements', panel: h('p', null, 'Settlement list') },
      ],
      selected: 'transactions',
      onSelect,
    });
    document.body.appendChild(tabs.el);
    return tabs;
  }
  const selectedTab = (tabs) => tabs.el.querySelector('[role="tab"][aria-selected="true"]').textContent;
  const visiblePanels = (tabs) => Array.from(tabs.el.querySelectorAll('[role="tabpanel"]')).filter((panel) => !panel.hidden).map((panel) => panel.textContent);

  it('shows one panel and links each tab to its panel', () => {
    const tabs = build();
    expect(selectedTab(tabs)).toBe('Transactions');
    expect(visiblePanels(tabs)).toEqual(['Transaction list']);
    for (const tab of tabs.el.querySelectorAll('[role="tab"]')) {
      const panel = document.getElementById(tab.getAttribute('aria-controls'));
      expect(panel.getAttribute('aria-labelledby')).toBe(tab.id);
    }
    expect(tabs.el.querySelector('[role="tablist"]').getAttribute('aria-label')).toBe('Payments');
  });

  it('changes tab on click and tells the controller once', () => {
    const onSelect = vi.fn();
    const tabs = build(onSelect);
    const invoices = Array.from(tabs.el.querySelectorAll('[role="tab"]'))[0];

    invoices.click();
    invoices.click();

    expect(visiblePanels(tabs)).toEqual(['Invoice list']);
    expect(onSelect).toHaveBeenCalledTimes(1);
    expect(onSelect).toHaveBeenCalledWith('invoices');
  });

  it('moves with the arrow keys, Home and End', () => {
    const onSelect = vi.fn();
    const tabs = build(onSelect);
    const list = tabs.el.querySelector('[role="tablist"]');
    const key = (name) => list.dispatchEvent(new KeyboardEvent('keydown', { key: name, bubbles: true, cancelable: true }));

    key('ArrowRight');
    expect(selectedTab(tabs)).toBe('Driver settlements');
    expect(document.activeElement.textContent).toBe('Driver settlements');
    key('ArrowRight');
    expect(selectedTab(tabs)).toBe('Invoices');
    key('ArrowLeft');
    expect(selectedTab(tabs)).toBe('Driver settlements');
    key('Home');
    expect(selectedTab(tabs)).toBe('Invoices');
    key('End');
    expect(selectedTab(tabs)).toBe('Driver settlements');
    // Only the selected tab is in the Tab order.
    expect(Array.from(tabs.el.querySelectorAll('[role="tab"]')).map((tab) => tab.tabIndex)).toEqual([-1, -1, 0]);
  });

  it('show() follows the address without notifying', () => {
    const onSelect = vi.fn();
    const tabs = build(onSelect);
    tabs.show('settlements');
    tabs.show('no-such-tab');
    expect(tabs.current()).toBe('settlements');
    expect(onSelect).not.toHaveBeenCalled();
  });
});

describe('loading, empty and error states', () => {
  it('announces loading to screen readers', () => {
    const state = loadingState({ variant: 'cards', label: 'Loading payments' });
    expect(state.getAttribute('role')).toBe('status');
    expect(state.getAttribute('aria-busy')).toBe('true');
    expect(state.textContent).toBe('Loading payments…');
  });

  it('says what would appear in an empty panel', () => {
    const state = emptyState({ title: 'No open alerts', message: 'Emergency alerts raised by drivers appear here.' });
    expect(state.textContent).toContain('No open alerts');
    expect(state.textContent).toContain('Emergency alerts raised by drivers appear here.');
  });

  it('shows the server message with a Retry button', () => {
    const onRetry = vi.fn();
    const state = errorState({ error: new ApiError({ kind: ErrorKind.SERVER, status: 500, message: 'Database is restarting' }), onRetry });
    expect(state.getAttribute('role')).toBe('alert');
    expect(state.textContent).toContain('The server had a problem');
    expect(state.textContent).toContain('Database is restarting');
    buttonByText(state, 'Retry').click();
    expect(onRetry).toHaveBeenCalledTimes(1);
  });

  it('names the address of a server that cannot be reached', () => {
    const state = errorState({ error: new ApiError({ kind: ErrorKind.NETWORK, message: 'Cannot reach the NovaSys server at http://localhost:8085.' }), onRetry: vi.fn() });
    expect(state.textContent).toContain('Cannot reach the server');
    expect(state.textContent).toContain('http://localhost:8085');
  });

  it('a region shows exactly one state at a time', () => {
    const region = createRegion({ loading: 'list', label: 'Loading trips' });
    region.showLoading();
    expect(region.el.querySelector('[aria-busy="true"]')).not.toBeNull();

    region.showError(new ApiError({ kind: ErrorKind.FORBIDDEN, status: 403, message: ATTACK }), vi.fn());
    expect(region.el.querySelector('[aria-busy="true"]')).toBeNull();
    expect(region.el.querySelector('img')).toBeNull();
    expect(region.el.textContent).toContain('Access denied');

    region.showEmpty({ title: 'No trips today' });
    expect(region.el.querySelector('[role="alert"]')).toBeNull();

    region.show(h('p', null, 'Content'));
    expect(region.el.textContent).toBe('Content');
    region.clear();
    expect(region.el.childNodes).toHaveLength(0);
  });
});

describe('buttons, chips and the chart', () => {
  it('stays disabled until the promise of its handler settles', async () => {
    const request = deferred();
    const onClick = vi.fn(() => request.promise);
    const element = button({ label: 'Send reminder', onClick });
    document.body.appendChild(element);

    element.click();
    element.click();

    expect(onClick).toHaveBeenCalledTimes(1);
    expect(element.disabled).toBe(true);
    expect(element.getAttribute('aria-busy')).toBe('true');

    request.resolve();
    await flush();
    expect(element.disabled).toBe(false);
  });

  it('gives an icon-only button an accessible name', () => {
    const element = iconButton({ iconName: 'close', label: 'Close' });
    expect(element.getAttribute('aria-label')).toBe('Close');
    expect(element.type).toBe('button');
  });

  it('writes a status as text, with the colour only as reinforcement', () => {
    const chipElement = statusChip('verification', 'UNDER_REVIEW');
    expect(chipElement.textContent).toBe('Under review');
    expect(chipElement.className).toBe('chip chip--warning');
    expect(statusChip('sos', 'ACTIVE').textContent).toBe('Open');
    expect(statusChip('account', 'ACTIVE').className).toBe('chip chip--success');
    expect(statusChip('trip', 'SOMETHING_NEW').className).toBe('chip chip--neutral');
    expect(statusLabel('ticket', 'REJECTED')).toBe('Declined');
  });

  it('chooses a round top value for the chart axis', () => {
    expect(axisMaximum([])).toBe(2);
    expect(axisMaximum([1, 2])).toBe(2);
    expect(axisMaximum([3])).toBe(4);
    expect(axisMaximum([7, 4])).toBe(8);
    expect(axisMaximum([10])).toBe(10);
    expect(axisMaximum([14])).toBe(20);
    expect(axisMaximum([37])).toBe(40);
    expect(axisMaximum([120])).toBe(200);
  });

  it('draws one pair of bars per day and describes the figures in words', () => {
    const chart = barChart({
      description: 'Trips completed out of trips planned for the last 7 days.',
      legend: { value: 'Completed', total: 'Planned' },
      bars: [
        { label: 'Mon 23', value: 3, total: 4 },
        { label: 'Tue 24', value: 0, total: 4, highlight: true },
      ],
    });
    const drawing = chart.querySelector('svg');
    expect(drawing.getAttribute('role')).toBe('img');
    expect(drawing.getAttribute('aria-label')).toBe('Trips completed out of trips planned for the last 7 days. Mon 23: 3 of 4; Tue 24: 0 of 4.');
    expect(chart.querySelectorAll('rect')).toHaveLength(4);
    expect(chart.querySelectorAll('.is-highlight')).toHaveLength(1);
    expect(chart.querySelector('figcaption').textContent).toBe('CompletedPlanned');
  });
});

describe('text that stays in one piece', () => {
  it('wraps a number plate or an invoice number as a whole', () => {
    const plate = oneLine('WP CAB-1234');
    expect(plate.tagName).toBe('SPAN');
    expect(plate.className).toBe('nowrap');
    expect(plate.textContent).toBe('WP CAB-1234');
  });

  it('adds nothing for a value that is missing', () => {
    expect(oneLine(null)).toBeNull();
    expect(oneLine(undefined)).toBeNull();
    expect(oneLine('')).toBeNull();
  });

  it('shows hostile text as text', () => {
    const element = oneLine(ATTACK);
    expect(element.querySelector('img')).toBeNull();
    expect(element.textContent).toBe(ATTACK);
  });

  it('puts the two lines of a name cell in elements that wrap between words', () => {
    const cell = nameCell('Chathura Wickramasinghe', oneLine('+94771234567'));
    expect(cell.querySelector('.name-cell__name').textContent).toBe('Chathura Wickramasinghe');
    expect(cell.querySelector('.name-cell__secondary .nowrap').textContent).toBe('+94771234567');
  });
});

describe('e-mail address', () => {
  // The pieces between the places where a line may end.
  const pieces = (element) => Array.from(element.childNodes).filter((node) => node.nodeType === Node.TEXT_NODE).map((node) => node.data);

  it('may wrap after the @ and before each dot, and reads the same', () => {
    const element = emailText('kamal.perera@novasys.lk');

    expect(element.textContent).toBe('kamal.perera@novasys.lk');
    expect(pieces(element)).toEqual(['kamal', '.perera@', 'novasys', '.lk']);
    expect(element.querySelectorAll('wbr')).toHaveLength(3);
    // No break is offered before the first piece.
    expect(element.firstChild.nodeType).toBe(Node.TEXT_NODE);
  });

  it('leaves a value without @ or dots in one piece', () => {
    const element = emailText('admin');
    expect(pieces(element)).toEqual(['admin']);
    expect(element.querySelector('wbr')).toBeNull();
  });

  it('adds nothing for a value that is missing', () => {
    expect(emailText(null)).toBeNull();
    expect(emailText(undefined)).toBeNull();
    expect(emailText('')).toBeNull();
  });

  it('shows hostile text as text', () => {
    const element = emailText(`${ATTACK}@example.com`);
    expect(element.querySelector('img')).toBeNull();
    expect(element.textContent).toBe(`${ATTACK}@example.com`);
  });
});
