// Application shell: sidebar, top bar, banners and the outlet where the current page is shown.
// The shell only renders and reports clicks; the ShellController decides what happens.

import { h, setChildren, visuallyHidden } from '../../core/dom.js';
import { routeHref } from '../../core/router.js';
import { icon } from './icons.js';
import { createTopbar } from './topbar.js';

function brand() {
  return h(
    'a',
    { class: 'brand', href: routeHref('/overview'), 'aria-label': 'NovaSys admin console, go to overview' },
    h('span', { class: 'brand__mark', 'aria-hidden': 'true' }, 'N'),
    h('span', { class: 'brand__text' }, h('span', { class: 'brand__name' }, 'NovaSys'), h('span', { class: 'brand__tag' }, 'Admin console')),
  );
}

/**
 * @param navigation  [{ title, items: [{ page, path, label, iconName, badge }] }]
 *                    `badge` names a counter passed to setBadges (for example 'live')
 * @param user        { fullName, email }
 * @param events      { onSignOut, onChangePassword, onOpenNotifications }
 */
export function createShellView({ navigation, user, apiBaseUrl, events }) {
  const links = new Map(); // page name -> link element
  const badges = new Map(); // badge name -> { element, label }

  function navLink(item) {
    const badge = item.badge ? h('span', { class: 'nav__badge', hidden: true }) : null;
    const link = h('a', { class: 'nav__link', href: routeHref(item.path) }, icon(item.iconName, { size: 18 }), h('span', { class: 'nav__label' }, item.label), badge);
    links.set(item.page, link);
    if (badge) {
      badges.set(item.badge, { element: badge, label: item.badgeLabel ?? 'items' });
    }
    return h('li', null, link);
  }

  const sidebar = h(
    'aside',
    { class: 'sidebar', id: 'sidebar' },
    brand(),
    h(
      'nav',
      { class: 'nav', 'aria-label': 'Main' },
      navigation.map((section) => h('div', { class: 'nav__section' }, section.title ? h('p', { class: 'nav__heading' }, section.title) : null, h('ul', { class: 'nav__list' }, section.items.map(navLink)))),
    ),
    h('p', { class: 'sidebar__foot' }, 'Server: ', h('span', { class: 'sidebar__server' }, apiBaseUrl)),
  );
  const scrim = h('div', { class: 'sidebar-scrim', hidden: true });

  const topbar = createTopbar({ user, events, onToggleMenu: () => setMenuOpen(!menuOpen) });
  const offlineBanner = h(
    'div',
    { class: 'offline-banner', role: 'status', hidden: true },
    icon('offline', { size: 16 }),
    h('span', null, 'You are offline. The console will show the last data it loaded until the connection returns.'),
  );
  const outlet = h('main', { class: 'page', id: 'main', tabindex: '-1' });
  const element = h(
    'div',
    { class: 'shell' },
    h('a', { class: 'skip-link', href: '#main', onClick: (event) => { event.preventDefault(); outlet.focus(); } }, 'Skip to content'),
    sidebar,
    scrim,
    h('div', { class: 'shell__main' }, topbar.el, offlineBanner, outlet),
  );

  // Below tablet width the sidebar is off-canvas and opened with the menu button.
  let menuOpen = false;
  function setMenuOpen(open) {
    menuOpen = open;
    element.classList.toggle('is-menu-open', open);
    scrim.hidden = !open;
    topbar.setMenuExpanded(open);
    if (open) {
      sidebar.querySelector('.nav__link.is-active, .nav__link')?.focus();
    }
  }
  scrim.addEventListener('click', () => setMenuOpen(false));
  sidebar.addEventListener('click', (event) => {
    if (event.target.closest('a')) {
      setMenuOpen(false);
    }
  });
  element.addEventListener('keydown', (event) => {
    if (event.key === 'Escape' && menuOpen) {
      setMenuOpen(false);
      topbar.focusMenuButton();
    }
  });

  return {
    el: element,
    outlet,
    topbar,

    /** Marks the link of the current page. */
    setActivePage(page) {
      for (const [name, link] of links) {
        const active = name === page;
        link.classList.toggle('is-active', active);
        if (active) {
          link.setAttribute('aria-current', 'page');
        } else {
          link.removeAttribute('aria-current');
        }
      }
    },

    /** Counters next to sidebar items, for example { live: 1, verification: 2, support: 0 }. */
    setBadges(counts) {
      for (const [name, { element: badge, label }] of badges) {
        const count = counts[name] ?? 0;
        badge.hidden = count <= 0;
        setChildren(badge, String(count), visuallyHidden(` ${label}`));
        badge.classList.toggle('nav__badge--danger', name === 'live');
      }
    },

    setOffline(offline) {
      offlineBanner.hidden = !offline;
    },

    /** Moves keyboard focus to the page after navigation so screen readers start at its top. */
    focusPage() {
      (outlet.querySelector('h1') ?? outlet).focus({ preventScroll: true });
      outlet.scrollTop = 0;
      window.scrollTo?.(0, 0);
    },
  };
}
