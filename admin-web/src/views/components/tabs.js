// Tabs: a row of tab buttons and one visible panel.
// Keyboard: Left/Right move between tabs, Home/End jump to the first/last tab.

import { h, uniqueId } from '../../core/dom.js';

/**
 * @param label     accessible name of the tab list
 * @param tabs      [{ id, label, panel }] - panel is the element shown when the tab is selected
 * @param selected  id of the tab shown first
 * @param onSelect  (id) => void, called when the administrator changes tab
 */
export function createTabs({ label, tabs, selected = tabs[0]?.id, onSelect = null }) {
  const prefix = uniqueId('tabs');
  let current = selected;

  const buttons = tabs.map((tab) =>
    h(
      'button',
      {
        type: 'button',
        class: 'tabs__tab',
        role: 'tab',
        id: `${prefix}-tab-${tab.id}`,
        'aria-controls': `${prefix}-panel-${tab.id}`,
        onClick: () => select(tab.id, true),
      },
      tab.label,
    ),
  );
  const panels = tabs.map((tab) =>
    h('div', { class: 'tabs__panel', role: 'tabpanel', id: `${prefix}-panel-${tab.id}`, 'aria-labelledby': `${prefix}-tab-${tab.id}`, tabindex: '0' }, tab.panel),
  );
  const list = h('div', { class: 'tabs__list', role: 'tablist', 'aria-label': label }, buttons);

  function paint() {
    tabs.forEach((tab, index) => {
      const active = tab.id === current;
      buttons[index].setAttribute('aria-selected', String(active));
      buttons[index].tabIndex = active ? 0 : -1;
      buttons[index].classList.toggle('is-active', active);
      panels[index].hidden = !active;
    });
  }

  function select(id, notify) {
    if (!tabs.some((tab) => tab.id === id)) {
      return;
    }
    const changed = id !== current;
    current = id;
    paint();
    if (notify && changed) {
      onSelect?.(id);
    }
  }

  list.addEventListener('keydown', (event) => {
    const index = tabs.findIndex((tab) => tab.id === current);
    let next = null;
    if (event.key === 'ArrowRight') {
      next = (index + 1) % tabs.length;
    } else if (event.key === 'ArrowLeft') {
      next = (index - 1 + tabs.length) % tabs.length;
    } else if (event.key === 'Home') {
      next = 0;
    } else if (event.key === 'End') {
      next = tabs.length - 1;
    }
    if (next !== null) {
      event.preventDefault();
      select(tabs[next].id, true);
      buttons[next].focus();
    }
  });

  paint();

  return {
    el: h('div', { class: 'tabs' }, list, panels),
    /** Shows a tab without calling onSelect (used when the address already says which tab). */
    show: (id) => select(id, false),
    current: () => current,
  };
}
