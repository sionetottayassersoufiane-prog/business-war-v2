const { execFile } = require('node:child_process');
const { randomUUID } = require('node:crypto');
const { existsSync } = require('node:fs');
const path = require('node:path');
const { promisify } = require('node:util');

const instance = randomUUID();
const run = promisify(execFile);
const defaultPort = 39172;

function tailscaleCommand() {
  if (process.env.ARENA_TAILSCALE) return process.env.ARENA_TAILSCALE;
  const candidates = process.platform === 'win32'
    ? [path.join(process.env.ProgramFiles || 'C:\\Program Files', 'Tailscale', 'tailscale.exe')]
    : ['/usr/bin/tailscale', '/usr/local/bin/tailscale', '/opt/homebrew/bin/tailscale'];
  return candidates.find(existsSync) || 'tailscale';
}

function configuredUrl(config, port) {
  for (const [endpoint, allowed] of Object.entries(config?.AllowFunnel ?? {})) {
    if (allowed !== true ||
        !/^(?:[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.){2,}ts\.net:(443|8443|10000)$/i.test(endpoint)) continue;
    const proxy = config.Web?.[endpoint]?.Handlers?.['/']?.Proxy;
    if (proxy === 'http://127.0.0.1:' + port || proxy === 'http://localhost:' + port) {
      return new URL('https://' + endpoint);
    }
  }
  return null;
}

async function getClassLink(port) {
  if (!port) return { error: 'Le serveur de lien de classe ne fonctionne pas sur cet ordinateur.' };
  let config;
  try {
    const { stdout } = await run(tailscaleCommand(), ['funnel', 'status', '--json'], {
      windowsHide: true, timeout: 3500, maxBuffer: 128 * 1024,
    });
    config = JSON.parse(stdout);
  } catch (error) {
    return { port, error: error.code === 'ENOENT'
      ? 'Installe Tailscale et connecte ton compte sur la machine qui héberge Arena.'
      : 'Vérifie que Tailscale est démarré et connecté sur cette machine.' };
  }
  const url = configuredUrl(config, port);
  if (!url) return { port, error: 'Active Tailscale Funnel pour le port Arena indiqué, puis vérifie le lien.' };
  try {
    const health = new URL('/health', url);
    const response = await fetch(health, { signal: AbortSignal.timeout(5500), redirect: 'error' });
    const sameServer = response.ok && response.headers.get('x-arena-instance') === instance;
    await response.body?.cancel();
    if (sameServer) {
      url.searchParams.set('espace', 'etudiant');
      return { port, url: url.href };
    }
    return { port, error: 'Le lien HTTPS ne renvoie pas vers cette instance Arena. Vérifie la destination dans Funnel.' };
  } catch (_) {
    return { port, error: 'Le lien HTTPS n’est pas joignable pour le moment. Attends la mise en service de Funnel, puis réessaie.' };
  }
}

module.exports = { configuredUrl, defaultPort, getClassLink, instance };
