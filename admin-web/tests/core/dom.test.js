import { describe, expect, it, vi } from 'vitest';

import { escapeHtml, focusableElements, h, setChildren, svg, uniqueId, visuallyHidden } from '../../src/core/dom.js';

const ATTACK = '<img src=x onerror="alert(1)"><script>alert(2)</script>';

describe('escapeHtml', () => {
  it('escapes the five characters that matter in HTML', () => {
    expect(escapeHtml(`<a href="x" title='y'>Tom & Jerry</a>`)).toBe('&lt;a href=&quot;x&quot; title=&#39;y&#39;&gt;Tom &amp; Jerry&lt;/a&gt;');
  });

  it('turns null and undefined into an empty string', () => {
    expect(escapeHtml(null)).toBe('');
    expect(escapeHtml(undefined)).toBe('');
  });

  it('makes a script payload harmless when a library parses it as HTML', () => {
    const box = document.createElement('div');
    box.innerHTML = escapeHtml(ATTACK);
    expect(box.querySelector('img, script')).toBeNull();
    expect(box.textContent).toBe(ATTACK);
  });
});

describe('h', () => {
  it('writes strings as text, never as markup', () => {
    const element = h('p', null, ATTACK);
    expect(element.children).toHaveLength(0);
    expect(element.textContent).toBe(ATTACK);
  });

  it('keeps hostile text inert inside attributes', () => {
    const element = h('div', { title: '" onmouseover="alert(1)', 'aria-label': ATTACK });
    expect(element.getAttribute('title')).toBe('" onmouseover="alert(1)');
    expect(element.attributes).toHaveLength(2);
    expect(element.getAttribute('onmouseover')).toBeNull();
  });

  it('refuses to set HTML strings', () => {
    expect(() => h('div', { innerHTML: '<b>x</b>' })).toThrow(/never sets HTML/);
    expect(() => h('div', { outerHTML: '<b>x</b>' })).toThrow(/never sets HTML/);
  });

  it('refuses inline event handler attributes and accepts functions', () => {
    expect(() => h('button', { onclick: 'alert(1)' })).toThrow(/Inline handler/);
    const onClick = vi.fn();
    const button = h('button', { onClick }, 'Go');
    button.click();
    expect(onClick).toHaveBeenCalledTimes(1);
    expect(button.getAttribute('onclick')).toBeNull();
  });

  it('refuses unsafe link targets and accepts the safe ones', () => {
    expect(() => h('a', { href: 'javascript:alert(1)' })).toThrow(/unsafe link/);
    expect(() => h('a', { href: 'data:text/html,<script>alert(1)</script>' })).toThrow(/unsafe link/);
    for (const href of ['#/drivers/3', '/favicon.svg', 'https://www.openstreetmap.org', 'mailto:a@b.lk', 'tel:0771234567', 'blob:http://localhost/1']) {
      expect(h('a', { href }).getAttribute('href')).toBe(href);
    }
  });

  it('flattens children and skips null, undefined and booleans', () => {
    const element = h('ul', null, [h('li', null, 'a'), [h('li', null, 'b')]], null, undefined, false, true, 3);
    expect(element.querySelectorAll('li')).toHaveLength(2);
    expect(element.lastChild.textContent).toBe('3');
  });

  it('accepts a class list with falsy entries', () => {
    expect(h('div', { class: ['card', false, null, 'card--flush'] }).className).toBe('card card--flush');
  });

  it('sets element properties, data attributes and custom style properties', () => {
    const input = h('input', { value: 'abc', disabled: true, hidden: true, dataset: { tripId: 7, empty: null } });
    expect(input.value).toBe('abc');
    expect(input.disabled).toBe(true);
    expect(input.hidden).toBe(true);
    expect(input.dataset.tripId).toBe('7');
    expect('empty' in input.dataset).toBe(false);
    expect(h('span', { style: { width: '40%' } }).style.width).toBe('40%');
  });
});

describe('other helpers', () => {
  it('svg creates namespaced elements with text children', () => {
    const text = svg('text', { x: 1 }, ATTACK);
    expect(text.namespaceURI).toBe('http://www.w3.org/2000/svg');
    expect(text.children).toHaveLength(0);
    expect(text.textContent).toBe(ATTACK);
  });

  it('setChildren replaces the content', () => {
    const box = h('div', null, h('p', null, 'old'));
    setChildren(box, h('p', null, 'new'), 'text');
    expect(box.textContent).toBe('newtext');
  });

  it('uniqueId never repeats', () => {
    expect(uniqueId('field')).not.toBe(uniqueId('field'));
  });

  it('focusableElements lists what the keyboard can reach', () => {
    const box = h('div', null, h('button', null, 'a'), h('button', { disabled: true }, 'b'), h('a', { href: '#/x' }, 'c'), h('input', { type: 'hidden' }), h('span', { tabindex: '0' }, 'd'), h('span', { tabindex: '-1' }, 'e'));
    expect(focusableElements(box).map((element) => element.textContent)).toEqual(['a', 'c', 'd']);
  });

  it('visuallyHidden keeps the text for screen readers', () => {
    const element = visuallyHidden('Loading…');
    expect(element.className).toBe('visually-hidden');
    expect(element.textContent).toBe('Loading…');
  });
});
