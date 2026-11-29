import fs from 'node:fs/promises';
import path from 'node:path';
import { createHash } from 'node:crypto';

const root = path.resolve(process.argv[2] ?? 'build/web');
const hash = createHash('sha256');
const files = [];

async function list(directory) {
  for (const item of (await fs.readdir(path.resolve(root, directory), { withFileTypes: true }))
    .sort((a, b) => a.name.localeCompare(b.name))) {
    const file = path.posix.join(directory, item.name);
    if (item.isDirectory()) await list(file);
    else if (!['bw-worker.js', '.last_build_id'].includes(file)) {
      files.push('./' + file);
      hash.update(file).update(await fs.readFile(path.resolve(root, file)));
    }
  }
}
await list('');
const version = hash.digest('hex').slice(0, 20);
const worker = [
  "const prefix = 'business-war-pwa:' + self.registration.scope + ':';",
  "const version = prefix + " + JSON.stringify(version) + ";",
  "const files = " + JSON.stringify(files) + ";",
  "const scope = new URL(self.registration.scope);",
  "const resources = new Set(files.map(file => new URL(file, scope).pathname));",
  "self.addEventListener('install', event => {",
  "  event.waitUntil(caches.open(version).then(cache => cache.addAll(files)));",
  "});",
  "self.addEventListener('activate', event => {",
  "  event.waitUntil((async () => {",
  "    for (const key of await caches.keys()) {",
  "      if (key.startsWith(prefix) && key !== version) await caches.delete(key);",
  "    }",
  "    await self.clients.claim();",
  "  })());",
  "});",
  "self.addEventListener('fetch', event => {",
  "  const url = new URL(event.request.url);",
  "  if (event.request.method !== 'GET' || url.origin !== scope.origin) return;",
  "  const home = event.request.mode === 'navigate' &&",
  "    (url.pathname === scope.pathname || url.pathname === scope.pathname + 'index.html');",
  "  if (!home && !resources.has(url.pathname)) return;",
  "  const key = home ? new URL('index.html', scope) : url;",
  "  key.search = '';",
  "  event.respondWith(caches.open(version).then(async cache =>",
  "    await cache.match(key.href) || fetch(event.request)));",
  "});",
].join('\n');
await fs.writeFile(path.join(root, 'bw-worker.js'), worker + '\n');
console.log('PWA préparée : ' + files.length + ' fichiers, version ' + version + '.');
