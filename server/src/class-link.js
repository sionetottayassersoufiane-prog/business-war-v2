const { execFile } = require('node:child_process');
const { randomUUID } = require('node:crypto');
const { existsSync } = require('node:fs');
const { request } = require('node:https');
const { BlockList, isIPv4 } = require('node:net');
const path = require('node:path');
const { promisify } = require('node:util');

const instance = randomUUID();
const run = promisify(execFile);
const defaultPort = 39172;
const privateAddresses = new BlockList();
for (const [address, bits] of [
  ['0.0.0.0', 8], ['10.0.0.0', 8], ['100.64.0.0', 10], ['127.0.0.0', 8],
  ['169.254.0.0', 16], ['172.16.0.0', 12], ['192.0.0.0', 24], ['192.0.2.0', 24],
  ['192.168.0.0', 16], ['198.18.0.0', 15], ['198.51.100.0', 24], ['203.0.113.0', 24],
  ['224.0.0.0', 3],
]) privateAddresses.addSubnet(address, bits);

let enabling = false;

function tailscaleCommand() {
  if (process.env.ARENA_TAILSCALE) return process.env.ARENA_TAILSCALE;
  const candidates = process.platform === 'win32'
    ? [path.join(process.env.ProgramFiles || 'C:\\Program Files', 'Tailscale', 'tailscale.exe')]
    : ['/usr/bin/tailscale', '/usr/local/bin/tailscale', '/opt/homebrew/bin/tailscale',
      '/Applications/Tailscale.app/Contents/MacOS/Tailscale'];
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

function portInUse(config, port) {
  for (const entry of [config, ...Object.values(config?.Foreground ?? {})]) {
    const web = Object.entries(entry?.Web ?? {}).filter(([host]) => host.endsWith(':443'));
    if (entry?.TCP?.['443'] && (!entry.TCP['443'].HTTPS || !web.length)) return true;
    if (web.some(([, config]) => {
      const handlers = config.Handlers ?? {};
      return Object.keys(handlers).length !== 1 ||
        !['http://127.0.0.1:' + port, 'http://localhost:' + port].includes(handlers['/']?.Proxy);
    })) return true;
  }
  return false;
}

async function tailscale(args) {
  return run(tailscaleCommand(), args, { windowsHide: true, timeout: 3500, maxBuffer: 128 * 1024 });
}

function publicAddresses(answers) {
  return (answers ?? []).filter(record => record.type === 1 &&
    isIPv4(record.data) && !privateAddresses.check(record.data)).map(record => record.data);
}

function verifyPublicEdge(url, address) {
  return new Promise((resolve, reject) => {
    const probe = request(new URL('/health', url), {
      agent: false, family: 4, autoSelectFamily: false,
      lookup: (_, __, done) => done(null, address, 4),
      signal: AbortSignal.timeout(4000),
    }, response => {
      response.resume();
      if (response.statusCode === 200 && response.headers['x-arena-instance'] === instance) resolve();
      else reject(new Error('La destination publique ne correspond pas à ce serveur Arena.'));
    });
    probe.on('error', reject);
    probe.end();
  });
}

async function getClassLink(port, activate = false) {
  if (!port) return { error: 'Le serveur de lien de classe ne fonctionne pas sur cet ordinateur.' };
  let config;
  try {
    const { stdout } = await tailscale(['funnel', 'status', '--json']);
    config = JSON.parse(stdout.trim() || '{}');
  } catch (error) {
    return { installTailscale: error.code === 'ENOENT', error: error.code === 'ENOENT'
      ? 'Installe Tailscale et connecte-toi sur l’ordinateur du professeur, puis reviens ici.'
      : 'Démarre Tailscale et connecte-toi sur cet ordinateur, puis vérifie à nouveau.' };
  }
  const url = configuredUrl(config, port);
  if (!url) {
    if (portInUse(config, port)) {
      return { error: 'Le port HTTPS de Tailscale sert déjà à un autre partage. Vérifie sa destination dans Tailscale.' };
    }
    if (!activate) return { canActivate: true, error: 'Active le partage HTTPS pour obtenir le lien à envoyer.' };
    if (enabling) return { error: 'Le partage est en cours d’activation. Vérifie le lien dans quelques instants.' };
    enabling = true;
    let output;
    let failed = false;
    try {
      output = await tailscale(['funnel', '--bg', 'http://127.0.0.1:' + port]);
    } catch (error) {
      output = error;
      failed = true;
    } finally {
      enabling = false;
    }
    const approval = (String(output.stdout ?? '') + '\n' + String(output.stderr ?? ''))
      .match(/https:\/\/login\.tailscale\.com\/[a-zA-Z0-9_?&=%./-]+/)?.[0];
    if (approval) return {
      canActivate: true, approval,
      error: 'Ouvre le lien d’autorisation Tailscale dans ton navigateur, puis clique à nouveau sur Activer le lien HTTPS.',
    };
    if (failed) return {
      canActivate: true, error: 'Tailscale a bloqué l’activation. Vérifie que Funnel est autorisé, puis réessaie.',
    };
    return { error: 'Partage demandé. Attends la disponibilité publique, puis clique sur Vérifier le lien.' };
  }
  try {
    const dns = new URL('https://dns.google/resolve');
    dns.searchParams.set('name', url.hostname);
    dns.searchParams.set('type', 'A');
    const response = await fetch(dns, { signal: AbortSignal.timeout(3000), redirect: 'error' });
    if (!response.ok) throw new Error('DNS public indisponible');
    const addresses = publicAddresses((await response.json()).Answer).slice(0, 4);
    await Promise.any(addresses.map(address => verifyPublicEdge(url, address)));
    url.searchParams.set('espace', 'etudiant');
    return { url: url.href };
  } catch (_) {
    return { error: 'Le lien ne répond pas encore sur Internet. Laisse Arena et Tailscale ouverts, puis vérifie à nouveau.' };
  }
}

module.exports = { configuredUrl, defaultPort, getClassLink, instance, publicAddresses, portInUse };
