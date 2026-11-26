// Form fields and a small form builder.
//
// A form built here: checks required fields before sending, shows the server's field errors under
// the matching inputs, shows the server's message in a banner, and keeps its buttons disabled
// while a request is in flight so a double click (or a second Enter) cannot repeat the action.

import { h, uniqueId } from '../../core/dom.js';
import { button, setButtonBusy } from './button.js';

function describedBy(...ids) {
  return ids.filter(Boolean).join(' ') || null;
}

/**
 * One labelled input with a hint and an error line.
 *
 * spec: { name, label, type, value, required, requiredMessage, maxLength, min, max, step, integer,
 *         rows, placeholder, hint, options, autocomplete, counter, width, readOnly,
 *         validate(value, values), onInput(value) }
 * type: text | email | password | number | date | month | time | textarea | select | checkbox
 */
export function createField(spec) {
  const type = spec.type ?? 'text';
  const id = uniqueId(`field-${spec.name}`);
  const hintId = spec.hint ? `${id}-hint` : null;
  const errorId = `${id}-error`;
  let input;

  const common = {
    id,
    name: spec.name,
    'aria-required': spec.required ? 'true' : null,
    'aria-describedby': describedBy(hintId),
    autocomplete: spec.autocomplete ?? 'off',
  };

  if (type === 'textarea') {
    input = h('textarea', { ...common, class: 'input input--textarea', rows: spec.rows ?? 4, maxlength: spec.maxLength, placeholder: spec.placeholder });
    input.value = spec.value ?? '';
  } else if (type === 'select') {
    input = h(
      'select',
      { ...common, class: 'input input--select' },
      spec.placeholder ? h('option', { value: '' }, spec.placeholder) : null,
      (spec.options ?? []).map((option) => h('option', { value: option.value, disabled: option.disabled }, option.label)),
    );
    input.value = spec.value ?? '';
  } else if (type === 'checkbox') {
    input = h('input', { ...common, type: 'checkbox', class: 'checkbox' });
    input.checked = Boolean(spec.value);
  } else {
    input = h('input', {
      ...common,
      type,
      class: 'input',
      maxlength: spec.maxLength,
      min: spec.min,
      max: spec.max,
      step: spec.step,
      placeholder: spec.placeholder,
      inputmode: type === 'number' ? 'decimal' : null,
      readOnly: spec.readOnly,
    });
    input.value = spec.value ?? '';
  }

  const error = h('p', { class: 'field__error', id: errorId, hidden: true });
  const counter = spec.counter && spec.maxLength ? h('span', { class: 'field__counter', 'aria-hidden': 'true' }) : null;
  const updateCounter = () => {
    if (counter) {
      counter.textContent = `${input.value.length} / ${spec.maxLength}`;
    }
  };
  updateCounter();

  const field = {
    name: spec.name,
    spec,
    input,
    getValue: () => (type === 'checkbox' ? input.checked : input.value),
    setValue(value) {
      if (type === 'checkbox') {
        input.checked = Boolean(value);
      } else {
        input.value = value ?? '';
      }
      updateCounter();
    },
    /** Shows a message under the input, or clears it when called with null. */
    setError(message) {
      error.textContent = message ?? '';
      error.hidden = !message;
      if (message) {
        input.setAttribute('aria-invalid', 'true');
        input.setAttribute('aria-describedby', describedBy(hintId, errorId));
      } else {
        input.removeAttribute('aria-invalid');
        const ids = describedBy(hintId);
        if (ids) {
          input.setAttribute('aria-describedby', ids);
        } else {
          input.removeAttribute('aria-describedby');
        }
      }
      field.el.classList.toggle('field--invalid', Boolean(message));
    },
    focus: () => input.focus(),
  };

  input.addEventListener(type === 'select' || type === 'checkbox' ? 'change' : 'input', () => {
    updateCounter();
    if (!error.hidden) {
      field.setError(null);
    }
    spec.onInput?.(field.getValue());
  });

  const requiredMark = spec.required ? h('span', { class: 'field__required', 'aria-hidden': 'true' }, ' *') : null;
  if (type === 'checkbox') {
    field.el = h(
      'div',
      { class: 'field field--checkbox' },
      h('label', { class: 'checkbox-label', for: id }, input, h('span', null, spec.label)),
      spec.hint ? h('p', { class: 'field__hint', id: hintId }, spec.hint) : null,
      error,
    );
  } else {
    field.el = h(
      'div',
      { class: ['field', spec.width === 'half' && 'field--half'] },
      h('div', { class: 'field__top' }, h('label', { class: 'field__label', for: id }, spec.label, requiredMark), counter),
      input,
      spec.hint ? h('p', { class: 'field__hint', id: hintId }, spec.hint) : null,
      error,
    );
  }
  return field;
}

/** The checks a field can do by itself. Returns a message or null. */
function builtInProblem(field, value) {
  const { spec } = field;
  const type = spec.type ?? 'text';
  if (type === 'checkbox') {
    return null;
  }
  const text = String(value ?? '').trim();
  if (!text) {
    return spec.required ? spec.requiredMessage ?? `Enter ${spec.label.toLowerCase()}` : null;
  }
  if (spec.maxLength && text.length > spec.maxLength) {
    return `At most ${spec.maxLength} characters`;
  }
  if (type === 'number') {
    const number = Number(text);
    if (Number.isNaN(number)) {
      return 'Enter a number';
    }
    if (spec.integer && !Number.isInteger(number)) {
      return 'Enter a whole number';
    }
    if (spec.min !== undefined && number < Number(spec.min)) {
      return `Must be at least ${spec.min}`;
    }
    if (spec.max !== undefined && number > Number(spec.max)) {
      return `Must be at most ${spec.max}`;
    }
  }
  return null;
}

/**
 * Builds a form.
 *
 * @param fields       field specs (see createField)
 * @param onSubmit     (values, form) => promise | void. Called only when the checks pass.
 * @param validate     optional (values) => { fieldName: message } for rules that span fields
 * @param submitLabel  text of the submit button
 * @param submitVariant 'primary' | 'danger'
 * @param cancelLabel  when given, a second button that calls onCancel
 * @param intro        optional node shown above the fields
 */
export function createForm({
  fields: specs,
  onSubmit,
  validate = null,
  submitLabel = 'Save',
  submitVariant = 'primary',
  submitIcon = null,
  cancelLabel = null,
  onCancel = null,
  intro = null,
  className = '',
  label = null,
}) {
  const fields = specs.map(createField);
  const byName = new Map(fields.map((field) => [field.name, field]));
  const banner = h('div', { class: 'form__error', role: 'alert', hidden: true });
  const submitButton = button({ label: submitLabel, type: 'submit', variant: submitVariant, iconName: submitIcon });
  const cancelButton = cancelLabel ? button({ label: cancelLabel, variant: 'secondary', onClick: () => onCancel?.() }) : null;
  let busy = false;

  const element = h(
    'form',
    { class: `form ${className}`.trim(), novalidate: true, 'aria-label': label },
    intro,
    banner,
    h('div', { class: 'form__fields' }, fields.map((field) => field.el)),
    h('div', { class: 'form__actions' }, cancelButton, submitButton),
  );

  const form = {
    el: element,
    fields: Object.fromEntries(byName),
    isBusy: () => busy,

    getValues() {
      return Object.fromEntries(fields.map((field) => [field.name, field.getValue()]));
    },

    setValues(values) {
      for (const [name, value] of Object.entries(values)) {
        byName.get(name)?.setValue(value);
      }
    },

    clearErrors() {
      banner.hidden = true;
      banner.textContent = '';
      fields.forEach((field) => field.setError(null));
    },

    /** Shows field messages ({ name: message }) and moves focus to the first invalid field. */
    showFieldErrors(problems) {
      let first = null;
      for (const field of fields) {
        const message = problems[field.name];
        field.setError(message ?? null);
        if (message && !first) {
          first = field;
        }
      }
      first?.focus();
      return first !== null;
    },

    /**
     * Shows a failed request: the server's message in the banner and its fieldErrors under the
     * matching inputs. Field errors for names this form does not have are added to the banner.
     */
    showError(error) {
      const fieldErrors = error?.fieldErrors ?? {};
      const unmatched = Object.entries(fieldErrors)
        .filter(([name]) => !byName.has(name))
        .map(([, message]) => message);
      form.showFieldErrors(fieldErrors);
      banner.textContent = [error?.message || 'The request failed. Please try again.', ...unmatched].join(' ');
      banner.hidden = false;
    },

    /** Disables the buttons while a request is in flight. */
    setBusy(value) {
      busy = value;
      setButtonBusy(submitButton, value);
      if (cancelButton) {
        cancelButton.disabled = value;
      }
      element.classList.toggle('is-busy', value);
    },

    setSubmitLabel(text) {
      submitButton.querySelector('.btn__label').textContent = text;
    },

    focusFirst() {
      fields[0]?.focus();
    },
  };

  element.addEventListener('submit', (event) => {
    event.preventDefault();
    if (busy) {
      return;
    }
    form.clearErrors();
    const values = form.getValues();
    const problems = {};
    for (const field of fields) {
      const message = builtInProblem(field, values[field.name]) ?? field.spec.validate?.(values[field.name], values) ?? null;
      if (message) {
        problems[field.name] = message;
      }
    }
    Object.assign(problems, validate?.(values) ?? {});
    const hasFieldProblem = form.showFieldErrors(problems);
    // A rule about something that is not one of this form's inputs is explained in the banner.
    const otherProblems = Object.entries(problems)
      .filter(([name]) => !byName.has(name))
      .map(([, message]) => message);
    if (otherProblems.length > 0) {
      banner.textContent = otherProblems.join(' ');
      banner.hidden = false;
    }
    if (hasFieldProblem || otherProblems.length > 0) {
      return;
    }
    const result = onSubmit?.(values, form);
    if (result && typeof result.then === 'function') {
      form.setBusy(true);
      const done = () => form.setBusy(false);
      result.then(done, (error) => {
        done();
        form.showError(error);
      });
    }
  });

  return form;
}
