// Modal dialog and side drawer.
//
// Accessibility: role="dialog" with aria-modal, a labelled title, focus moved inside on open and
// kept inside while open (Tab wraps around), Escape closes, focus returns to the control that
// opened it, and the page behind is made inert.

import { focusableElements, h, uniqueId } from '../../core/dom.js';
import { iconButton } from './button.js';

const openOverlays = []; // stack: the last one is on top and receives the keyboard

function pageRoot() {
  return document.getElementById('app');
}

function setPageInert(inert) {
  const root = pageRoot();
  if (!root) {
    return;
  }
  if (inert) {
    root.setAttribute('inert', '');
    root.setAttribute('aria-hidden', 'true');
  } else {
    root.removeAttribute('inert');
    root.removeAttribute('aria-hidden');
  }
}

/** The name a control is known by: its aria-label, or else its text. */
function controlName(element) {
  return (element.getAttribute('aria-label') ?? element.textContent ?? '').trim();
}

/**
 * Where the keyboard focus goes when a dialog closes: back to the control that opened it.
 * A page often redraws a list while a dialog is open (after saving, or on a timed refresh), which
 * replaces that control with a new copy. The copy is recognised by its tag and its name. When
 * there is none, or when the control can no longer take the focus (it was disabled or hidden
 * meanwhile), the focus goes to the dialog underneath, or to the heading of the page, so it is
 * never left nowhere.
 */
function returnFocus(opener, openerName) {
  const below = openOverlays[openOverlays.length - 1]?.dialog ?? null;
  const area = below ?? pageRoot() ?? document.body;
  const fallback = below ?? area.querySelector('h1[tabindex="-1"]');
  // document.body as the "opener" means nothing had the focus (a drawer opened from its address).
  const control = opener instanceof Element && opener !== document.body ? opener : null;
  let target = control?.isConnected ? control : null;
  if (!target && control && openerName) {
    target = Array.from(area.querySelectorAll(control.tagName)).find((candidate) => controlName(candidate) === openerName && !candidate.disabled) ?? null;
  }
  target ??= fallback;
  target?.focus();
  if (target && document.activeElement !== target) {
    fallback?.focus();
  }
}

function keepFocusInside(event, container) {
  const focusable = focusableElements(container);
  if (focusable.length === 0) {
    event.preventDefault();
    container.focus();
    return;
  }
  const first = focusable[0];
  const last = focusable[focusable.length - 1];
  const active = document.activeElement;
  if (!container.contains(active)) {
    event.preventDefault();
    first.focus();
  } else if (event.shiftKey && (active === first || active === container)) {
    event.preventDefault();
    last.focus();
  } else if (!event.shiftKey && active === last) {
    event.preventDefault();
    first.focus();
  }
}

/**
 * Opens a dialog and returns a handle: { el, body, close(), setBusy(busy), isOpen() }.
 *
 * @param title     heading of the dialog (also its accessible name)
 * @param subtitle  optional line under the title
 * @param content   node(s) for the body
 * @param footer    optional node(s) for the button row
 * @param size      'sm' | 'md' | 'lg' | 'xl'
 * @param variant   'dialog' (centred) or 'drawer' (panel on the right edge)
 * @param onClose   called once when the dialog has closed, however it was closed
 */
export function openModal({ title, subtitle = null, content, footer = null, size = 'md', variant = 'dialog', onClose = null }) {
  const titleId = uniqueId('dialog-title');
  const opener = document.activeElement;
  const openerName = opener instanceof Element && opener !== document.body ? controlName(opener) : '';
  let open = true;
  let busy = false;

  const body = h('div', { class: 'modal__body' }, content);
  const dialog = h(
    'div',
    {
      class: ['modal', `modal--${variant}`, `modal--${size}`],
      role: 'dialog',
      'aria-modal': 'true',
      'aria-labelledby': titleId,
      tabindex: '-1',
    },
    h(
      'header',
      { class: 'modal__header' },
      h('div', { class: 'modal__titles' }, h('h2', { class: 'modal__title', id: titleId }, title), subtitle ? h('p', { class: 'modal__subtitle' }, subtitle) : null),
      iconButton({ iconName: 'close', label: 'Close', onClick: () => handle.close() }),
    ),
    body,
    footer ? h('footer', { class: 'modal__footer' }, footer) : null,
  );
  const backdrop = h('div', { class: ['modal-backdrop', `modal-backdrop--${variant}`] }, dialog);

  // Close on a click that both starts and ends on the dark area, not on a drag out of the dialog.
  let pressedOnBackdrop = false;
  backdrop.addEventListener('mousedown', (event) => {
    pressedOnBackdrop = event.target === backdrop;
  });
  backdrop.addEventListener('click', (event) => {
    if (pressedOnBackdrop && event.target === backdrop) {
      handle.close();
    }
  });

  function onKeydown(event) {
    if (openOverlays[openOverlays.length - 1] !== handle) {
      return;
    }
    if (event.key === 'Escape') {
      event.preventDefault();
      handle.close();
    } else if (event.key === 'Tab') {
      keepFocusInside(event, dialog);
    }
  }

  const handle = {
    el: backdrop,
    dialog,
    body,
    isOpen: () => open,

    /** While busy (a request is in flight) the dialog cannot be dismissed. */
    setBusy(value) {
      busy = value;
      dialog.classList.toggle('is-busy', value);
    },

    /** Closes the dialog. `force` closes it even while busy (used when the page is left). */
    close({ force = false } = {}) {
      if (!open || (busy && !force)) {
        return;
      }
      open = false;
      document.removeEventListener('keydown', onKeydown, true);
      backdrop.remove();
      const index = openOverlays.indexOf(handle);
      if (index !== -1) {
        openOverlays.splice(index, 1);
      }
      if (openOverlays.length === 0) {
        setPageInert(false);
      }
      returnFocus(opener, openerName);
      onClose?.();
    },
  };

  openOverlays.push(handle);
  setPageInert(true);
  document.body.appendChild(backdrop);
  document.addEventListener('keydown', onKeydown, true);

  // Start in the first field when there is one, otherwise on the dialog so its title is announced.
  const firstField = dialog.querySelector('[data-autofocus], .modal__body input, .modal__body select, .modal__body textarea');
  (firstField ?? dialog).focus();

  return handle;
}

/** Closes every open dialog. Called when the administrator leaves a page or the session ends. */
export function closeAllOverlays() {
  for (const overlay of [...openOverlays].reverse()) {
    overlay.close({ force: true });
  }
}
