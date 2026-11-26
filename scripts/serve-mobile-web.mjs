// Serves the web build of the mobile app, so it can be tried in a browser without Flutter tooling.
//
//   node scripts/serve-mobile-web.mjs            -> http://localhost:8090
//   node scripts/serve-mobile-web.mjs 8091
//
// Build it first if mobile/build/web does not exist:  cd mobile ; flutter build web --release
// Listens on localhost only. Stop it with Ctrl+C.

import { createServer } from 'node:http';
import { readFile, access } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..', 'mobile', 'build', 'web');
const port = Number(process.argv[2] || 8090);

const TYPES = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.png': 'image/png', '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon', '.wasm': 'application/wasm', '.ttf': 'font/ttf', '.otf': 'font/otf', '.woff2': 'font/woff2',
};

try {
  await access(path.join(root, 'index.html'));
} catch {
  console.error(`No web build found in ${root}\nRun:  cd mobile ; flutter build web --release`);
  process.exit(1);
}

createServer(async (req, res) => {
  const requested = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
  const file = path.normalize(path.join(root, requested === '/' ? 'index.html' : requested));
  if (!file.startsWith(root)) {
    res.writeHead(403).end();
    return;
  }
  try {
    const body = await readFile(file);
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(file)] || 'application/octet-stream', 'Cache-Control': 'no-cache' }).end(body);
  } catch {
    // Unknown paths fall back to the app, which shows its own "not found" screen.
    res.writeHead(200, { 'Content-Type': TYPES['.html'] }).end(await readFile(path.join(root, 'index.html')));
  }
}).listen(port, '127.0.0.1', () => {
  console.log(`NovaSys mobile app (web build): http://localhost:${port}`);
  console.log('Use a normal window for one account and an InPrivate window for another (for example parent and driver).');
});
