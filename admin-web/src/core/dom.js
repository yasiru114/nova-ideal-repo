// DOM helpers used by every view.
//
// Security rule of the whole application: text that came from the server (names, complaints,
// notes ...) is only ever written through text nodes. h() below is the single place where
// elements are created, and it has no way to turn a string into markup.

const SVG_NAMESPACE = 'http://www.w3.org/2000/svg';

// Properties that must be set on the element object rather than as an attribute.
const ELEMENT_PROPERTIES = new Set(['value', 'checked', 'selected', 'disabled', 'hidden', 'indeterminate', 'readOnly']);

// Link targets a view may use. Anything else (for example "javascript:") is refused.
const SAFE_HREF = /^(#|\/|https?:|mailto:|tel:|blob:)/i;

let idCounter = 0;

/** Escapes text for the rare case where a library insists on an HTML string (Leaflet tooltips). */
export function escapeHtml(value) {
  return String(value ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

/** Returns an id that is unique in the page, for connecting labels, inputs and error messages. */
export function uniqueId(prefix = 'id') {
  idCounter += 1;
  return `${prefix}-${idCounter}`;
}

function appendChildren(parent, children) {
  for (const child of children) {
    if (child === null || child === undefined || child === false || child === true) {
      continue;
    }
    if (Array.isArray(child)) {
      appendChildren(parent, child);
    } else if (child instanceof Node) {
      parent.appendChild(child);
    } else {
      parent.appendChild(document.createTextNode(String(child)));
    }
  }
}

function applyProperty(element, name, value) {
  if (value === null || value === undefined || value === false) {
    return;
  }
  if (name === 'innerHTML' || name === 'outerHTML') {
    throw new Error('h() never sets HTML strings. Pass child nodes or text instead.');
  }
  if (name.startsWith('on')) {
    if (typeof value !== 'function') {
      throw new Error(`Inline handler attributes are not allowed (${name}). Pass a function.`);
    }
    element.addEventListener(name.slice(2).toLowerCase(), value);
    return;
  }
  if (name === 'class') {
    const classes = Array.isArray(value) ? value.filter(Boolean).join(' ') : value;
    if (classes) {
      element.setAttribute('class', classes);
    }
    return;
  }
  if (name === 'text') {
    element.textContent = String(value);
    return;
  }
  if (name === 'dataset') {
    for (const [key, entry] of Object.entries(value)) {
      if (entry !== null && entry !== undefined) {
        element.dataset[key] = String(entry);
      }
    }
    return;
  }
  if (name === 'style') {
    for (const [key, entry] of Object.entries(value)) {
      if (key.startsWith('--')) {
        element.style.setProperty(key, String(entry));
      } else {
        element.style[key] = String(entry);
      }
    }
    return;
  }
  if (name === 'href' && !SAFE_HREF.test(String(value))) {
    throw new Error('Refused an unsafe link target.');
  }
  if (ELEMENT_PROPERTIES.has(name)) {
    element[name] = value;
    return;
  }
  element.setAttribute(name, value === true ? '' : String(value));
}

/**
 * Creates an element: h('button', { class: 'btn', onClick: save }, 'Save').
 * Children may be nodes, strings, numbers, arrays of those, or null/false (ignored).
 * Strings always become text nodes.
 */
export function h(tag, props, ...children) {
  const element = document.createElement(tag);
  for (const [name, value] of Object.entries(props ?? {})) {
    applyProperty(element, name, value);
  }
  appendChildren(element, children);
  return element;
}

/** Creates an SVG element with plain attributes (used by icons and the bar chart). */
export function svg(tag, attributes, ...children) {
  const element = document.createElementNS(SVG_NAMESPACE, tag);
  for (const [name, value] of Object.entries(attributes ?? {})) {
    if (value !== null && value !== undefined && value !== false) {
      element.setAttribute(name, String(value));
    }
  }
  appendChildren(element, children);
  return element;
}

/** Removes every child of an element. */
export function clear(element) {
  element.replaceChildren();
  return element;
}

/** Replaces the content of an element with the given children. */
export function setChildren(element, ...children) {
  element.replaceChildren();
  appendChildren(element, children);
  return element;
}

const FOCUSABLE = [
  'a[href]',
  'button:not([disabled])',
  'input:not([disabled]):not([type="hidden"])',
  'select:not([disabled])',
  'textarea:not([disabled])',
  '[tabindex]:not([tabindex="-1"])',
].join(',');

/** Elements inside a container that can receive keyboard focus, in tab order. */
export function focusableElements(container) {
  return Array.from(container.querySelectorAll(FOCUSABLE)).filter((element) => !element.hidden);
}

/** Text that only screen readers announce. */
export function visuallyHidden(text) {
  return h('span', { class: 'visually-hidden' }, text);
}
