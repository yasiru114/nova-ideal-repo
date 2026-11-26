// The MVC split and the security rules are requirements of this project, so they are tested like
// behaviour: these tests read the source text and fail when a file reaches across a layer boundary
// or uses an API that the rules reserve for one module.

import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

const projectDir = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const srcDir = join(projectDir, 'src');

const LAYERS = ['core', 'models', 'views', 'controllers'];

function listFiles(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const path = join(dir, entry.name);
    return entry.isDirectory() ? listFiles(path) : [path];
  });
}

const toSlashes = (path) => path.replaceAll('\\', '/');

/**
 * Removes comments, so that a rule written about code is not tripped by a sentence about it.
 * A comment starts a line or follows a space; that keeps 'http://...' and the Accept header's
 * star-slash-star inside their strings.
 */
function withoutComments(text) {
  return text.replace(/(^|\s)\/\*[\s\S]*?\*\//gm, '$1').replace(/(^|\s)\/\/.*$/gm, '$1');
}

/** Calls made directly to the network, whatever the API. "http." is the client object, not the file name http.js. */
const NETWORK_CALLS = /\bfetch\b|(?<![/.\w])http\.(?!js\b)|XMLHttpRequest|\bWebSocket\b|EventSource|sendBeacon/;

/** 'views/pages/LoginView.js' -> 'views'; files directly in src (app.js, config.js ...) -> 'root'. */
function layerOf(path) {
  const first = path.split('/')[0];
  return LAYERS.includes(first) ? first : 'root';
}

const IMPORT_PATTERN = /(?:\bimport\s+(?:[^'"()]*?\sfrom\s+)?|\bexport\s+[^'"]*?\sfrom\s+|\bimport\s*\(\s*)['"]([^'"]+)['"]/g;

/** Every module a file imports: { target, layer } for files of this project, { package } for npm packages. */
function importsOf(file) {
  return Array.from(file.code.matchAll(IMPORT_PATTERN), (match) => {
    const specifier = match[1];
    if (!specifier.startsWith('.')) {
      const parts = specifier.split('/');
      return { package: specifier.startsWith('@') ? parts.slice(0, 2).join('/') : parts[0] };
    }
    const target = toSlashes(relative(srcDir, resolve(dirname(join(srcDir, file.path)), specifier)));
    return { target, layer: layerOf(target) };
  });
}

const sources = listFiles(srcDir)
  .filter((path) => path.endsWith('.js'))
  .map((path) => {
    const text = readFileSync(path, 'utf8');
    const file = { path: toSlashes(relative(srcDir, path)), text, code: withoutComments(text) };
    file.layer = layerOf(file.path);
    file.imports = importsOf(file);
    return file;
  });

const inLayer = (layer) => sources.filter((file) => file.layer === layer);

/** The paths of the files whose code matches the pattern, for readable failure messages. */
const filesMatching = (files, pattern) => files.filter((file) => pattern.test(file.code)).map((file) => file.path);

/** 'views/pages/LoginView.js -> models/AuthModel.js' for every import the rule does not allow. */
function forbiddenImports(files, isAllowed) {
  return files.flatMap((file) => file.imports
    .filter((imported) => !isAllowed(imported, file))
    .map((imported) => `${file.path} -> ${imported.target ?? imported.package}`));
}

describe('architecture', () => {
  it('reads the source of every layer', () => {
    // Guards the tests below: an empty file list would make every rule pass without checking anything.
    expect(inLayer('core').length).toBeGreaterThanOrEqual(7);
    expect(inLayer('models').length).toBeGreaterThanOrEqual(16);
    expect(inLayer('views').length).toBeGreaterThanOrEqual(40);
    expect(inLayer('controllers').length).toBeGreaterThanOrEqual(18);
    expect(sources.every((file) => file.imports.length > 0 || file.layer !== 'controllers')).toBe(true);
    expect(sources.find((file) => file.path === 'views/pages/LoginView.js').imports).toContainEqual({ target: 'core/dom.js', layer: 'core' });
    expect(sources.find((file) => file.path === 'core/realtime.js').imports).toContainEqual({ package: '@stomp/stompjs' });
  });

  describe('MVC layers', () => {
    it('core depends on nothing but core and the configuration', () => {
      expect(forbiddenImports(inLayer('core'), (imported, file) => {
        if (imported.package) {
          return imported.package === '@stomp/stompjs' && file.path === 'core/realtime.js';
        }
        return imported.layer === 'core' || imported.target === 'config.js';
      })).toEqual([]);
    });

    it('models use core and other models only, and never the DOM helpers', () => {
      expect(forbiddenImports(inLayer('models'), (imported) => {
        if (imported.package) {
          return false;
        }
        return (imported.layer === 'core' && imported.target !== 'core/dom.js') || imported.layer === 'models';
      })).toEqual([]);
    });

    it('models never touch the page', () => {
      // "slot.document" is a field of the API; the browser's document is the bare word.
      expect(filesMatching(inLayer('models'), /(?<![.\w$])(document|window|navigator|HTMLElement|Element)\b/)).toEqual([]);
      expect(filesMatching(inLayer('models'), /querySelector|createElement|addEventListener|classList|textContent/)).toEqual([]);
    });

    it('views use core helpers and other views only: no model, no controller, no HTTP, no session', () => {
      const helpers = ['core/dom.js', 'core/format.js', 'core/router.js'];
      expect(forbiddenImports(inLayer('views'), (imported, file) => {
        if (imported.package) {
          return imported.package === 'leaflet' && file.path === 'views/components/mapWidget.js';
        }
        return imported.layer === 'views' || helpers.includes(imported.target);
      })).toEqual([]);
    });

    it('views never request data themselves', () => {
      expect(filesMatching(inLayer('views'), NETWORK_CALLS)).toEqual([]);
      // DriverModel, TripModel ...: no view names a model in its code.
      expect(filesMatching(inLayer('views'), /\b[A-Z]\w*Model\b/)).toEqual([]);
    });

    it('controllers reach the server through models only', () => {
      expect(forbiddenImports(inLayer('controllers'), (imported) => {
        if (imported.package) {
          return false;
        }
        return LAYERS.includes(imported.layer) || ['config.js', 'routes.js'].includes(imported.target);
      })).toEqual([]);
      expect(filesMatching(inLayer('controllers'), NETWORK_CALLS)).toEqual([]);
      expect(filesMatching(inLayer('controllers'), /import\s*{[^}]*\bhttp\b[^}]*}\s*from/)).toEqual([]);
      // The same patterns do find the calls where they belong: in every ...Model.js file.
      const dataModels = inLayer('models').filter((file) => file.path.endsWith('Model.js'));
      expect(dataModels.length).toBeGreaterThanOrEqual(16);
      expect(filesMatching(dataModels, NETWORK_CALLS)).toHaveLength(dataModels.length);
    });

    it('keeps the road path decoder in the model layer as plain calculation', () => {
      // models/roadPath.js turns the server's encoded road paths into lines. It is data logic,
      // so it lives with the models, but it requests nothing and imports nothing.
      const calculations = inLayer('models').filter((file) => !file.path.endsWith('Model.js'));
      expect(calculations.map((file) => file.path)).toEqual(['models/roadPath.js']);
      expect(filesMatching(calculations, NETWORK_CALLS)).toEqual([]);
      expect(calculations[0].imports).toEqual([]);
      // Nobody else decodes a path: views and controllers receive finished lines.
      expect(filesMatching([...inLayer('views'), ...inLayer('controllers'), ...inLayer('core')], /charCodeAt|decodePolyline/)).toEqual([]);
    });

    it('controllers leave building the page to views', () => {
      expect(filesMatching(inLayer('controllers'), /\bh\(|\bsvg\(|createElement|querySelector|\.classList\b|\.textContent\b|\.append\(/)).toEqual([]);
    });

    it('has one controller class per page, each extending BaseController and created by the router', () => {
      const routes = sources.find((file) => file.path === 'routes.js');
      const pageControllers = inLayer('controllers').filter((file) => !['controllers/BaseController.js', 'controllers/ShellController.js'].includes(file.path));
      for (const file of pageControllers) {
        const name = file.path.split('/').pop().replace('.js', '');
        expect(file.code, file.path).toMatch(new RegExp(`export class ${name} extends BaseController\\b`));
        expect(routes.imports.map((imported) => imported.target), file.path).toContain(file.path);
      }
    });

    it('only the entry files wire the layers together', () => {
      expect(inLayer('root').map((file) => file.path).sort()).toEqual(['app.js', 'config.js', 'main.js', 'routes.js']);
      expect(sources.find((file) => file.path === 'config.js').imports).toEqual([]);
    });
  });

  describe('security rules', () => {
    it('never writes HTML strings into the page', () => {
      const htmlSinks = /innerHTML|outerHTML|insertAdjacentHTML|document\.write|createContextualFragment|DOMParser|srcdoc|\beval\(|new Function\b|setAttribute\(\s*['"]on/;
      // core/dom.js names innerHTML and outerHTML once, in the guard that refuses them.
      expect(filesMatching(sources, htmlSinks)).toEqual(['core/dom.js']);
      const dom = sources.find((file) => file.path === 'core/dom.js');
      const mentions = dom.code.split('\n').filter((line) => htmlSinks.test(line));
      expect(mentions).toHaveLength(1);
      expect(mentions[0]).toContain("name === 'innerHTML' || name === 'outerHTML'");
      expect(dom.code).not.toMatch(/\.(innerHTML|outerHTML)\b/);
    });

    it('keeps Leaflet, whose tooltips take HTML strings, inside the map widget', () => {
      expect(filesMatching(sources, /bindTooltip|bindPopup|divIcon|setPrefix|attribution/i)).toEqual(['views/components/mapWidget.js']);
      const map = sources.find((file) => file.path === 'views/components/mapWidget.js');
      // Every tooltip text goes through escapeHtml; nothing else is given to bindTooltip.
      const tooltips = Array.from(map.code.matchAll(/\bbindTooltip\(([^,)]*)/g), (match) => match[1].trim());
      expect(tooltips).toHaveLength(2);
      for (const argument of tooltips) {
        expect(argument).toMatch(/^escapeHtml\(/);
      }
      expect(map.code).not.toMatch(/bindPopup/);
    });

    it('reads and writes browser storage in the session store only', () => {
      expect(filesMatching(sources, /localStorage|sessionStorage|document\.cookie|indexedDB/)).toEqual(['core/session.js']);
    });

    it('calls fetch in the HTTP client only and opens the WebSocket in the realtime client only', () => {
      expect(filesMatching(sources, /\bfetch\b/)).toEqual(['core/http.js']);
      expect(filesMatching(sources, /@stomp\/stompjs|\bWebSocket\b/)).toEqual(['core/realtime.js']);
    });

    it('creates object URLs for downloaded files in one module, which also revokes them', () => {
      expect(filesMatching(sources, /createObjectURL|revokeObjectURL/)).toEqual(['core/files.js']);
      const files = sources.find((file) => file.path === 'core/files.js');
      expect(files.code).toMatch(/revokeObjectURL/);
    });

    it('writes to the browser console in one place only: the handler for unexpected errors', () => {
      const consoleCall = /\bconsole\.\w+\s*\(/g;
      expect(sources.filter((file) => file.code.match(consoleCall)).map((file) => file.path)).toEqual(['app.js']);
      const app = sources.find((file) => file.path === 'app.js');
      expect(app.code.match(consoleCall)).toEqual(['console.error(']);
    });

    it('loads nothing from another site except the OpenStreetMap tiles', () => {
      const addresses = sources.flatMap((file) => Array.from(file.code.matchAll(/(?:https?|wss?):\/\/[^\s'"`<)]+/g), (match) => `${file.path}: ${match[0]}`));
      expect(addresses.sort()).toEqual([
        'config.js: http://localhost:8085',
        'core/dom.js: http://www.w3.org/2000/svg',
        'views/components/mapWidget.js: https://leafletjs.com',
        'views/components/mapWidget.js: https://tile.openstreetmap.org/{z}/{x}/{y}.png',
        'views/components/mapWidget.js: https://www.openstreetmap.org/copyright',
      ]);

      const styles = listFiles(join(srcDir, 'styles')).map((path) => readFileSync(path, 'utf8')).join('\n');
      expect(styles).not.toMatch(/https?:\/\/|url\(\s*['"]?\/\//);
    });

    it('has a page shell without inline scripts, inline handlers or outside resources', () => {
      const page = readFileSync(join(projectDir, 'index.html'), 'utf8');
      expect(page).not.toMatch(/\son\w+\s*=/i);
      expect(page).not.toMatch(/https?:\/\/|\ssrc="\/\//);
      expect(page).not.toMatch(/\sstyle\s*=/i);
      expect(page.match(/<script\b[^>]*>/g)).toEqual(['<script type="module" src="/src/main.js">']);
    });
  });

  describe('technology rules', () => {
    const manifest = JSON.parse(readFileSync(join(projectDir, 'package.json'), 'utf8'));

    it('ships two runtime libraries only: Leaflet and the STOMP client', () => {
      expect(Object.keys(manifest.dependencies).sort()).toEqual(['@stomp/stompjs', 'leaflet']);
    });

    it('uses no UI framework, CSS framework or TypeScript', () => {
      const banned = /^(react|react-dom|preact|vue|svelte|jquery|bootstrap|tailwindcss|typescript|lit|alpinejs)$|^@angular\//;
      const installed = [...Object.keys(manifest.dependencies), ...Object.keys(manifest.devDependencies)];
      expect(installed.filter((name) => banned.test(name))).toEqual([]);
      expect(listFiles(srcDir).filter((path) => /\.(ts|tsx|jsx|vue|svelte)$/.test(path))).toEqual([]);
    });

    it('leaves no unfinished work markers in the source', () => {
      const markers = /\b(TODO|FIXME|XXX|HACK)\b|not implemented|coming soon/i;
      expect(sources.filter((file) => markers.test(file.text)).map((file) => file.path)).toEqual([]);
    });
  });

  describe('layout rules of the style sheets', () => {
    const sheets = listFiles(join(srcDir, 'styles'))
      .filter((path) => path.endsWith('.css'))
      .map((path) => ({ file: toSlashes(relative(srcDir, path)), css: readFileSync(path, 'utf8').replace(/\/\*[\s\S]*?\*\//g, '').replace(/\s+/g, ' ') }));
    const components = sheets.find((sheet) => sheet.file === 'styles/components.css').css;

    it('reads every style sheet', () => {
      // Guards the tests below: an empty text would pass every "does not contain" rule.
      const long = sheets.filter((sheet) => sheet.css.length > 1000).map((sheet) => sheet.file);
      expect(long).toEqual(expect.arrayContaining(['styles/base.css', 'styles/components.css', 'styles/layout.css', 'styles/pages.css']));
    });

    // "anywhere" lets a table column shrink below its longest word, which cut surnames in two
    // ("Wickramasingh" / "e"). "break-word" cuts a word only when it is wider than the whole box.
    it('never cuts a word just to make a column narrower', () => {
      expect(sheets.filter((sheet) => /overflow-wrap: ?anywhere|word-break: ?break-all|hyphens: ?auto/.test(sheet.css)).map((sheet) => sheet.file)).toEqual([]);
      expect(sheets.filter((sheet) => /overflow-wrap: ?break-word/.test(sheet.css)).length).toBeGreaterThanOrEqual(4);
    });

    it('lets a wide table scroll inside its card, with dates and figures on one line', () => {
      expect(components).toContain('.table-wrap { overflow-x: auto; }');
      expect(components).toContain('.table td.is-nowrap, .table td.is-right { white-space: nowrap; }');
      expect(sheets.find((sheet) => sheet.file === 'styles/base.css').css).toContain('.nowrap { white-space: nowrap; }');
    });

    it('does not show an up-and-down scroll bar on a row of tabs', () => {
      // A negative margin under the tabs made the row one pixel taller than its box.
      expect(components).toMatch(/\.tabs__list \{[^}]*overflow-x: auto;[^}]*overflow-y: hidden;[^}]*\}/);
      expect(components.match(/\.tabs__tab \{[^}]*\}/)[0]).not.toContain('margin-bottom');
    });
  });
});
