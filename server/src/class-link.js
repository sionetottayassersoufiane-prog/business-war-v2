const { execFile } = require('node:child_process');
const { randomUUID } = require('node:crypto');
const { existsSync } = require('node:fs');
const { request } = require('node:https');
const { BlockList, isIPv4 } = require('node:net');
const path = require('node:path');
const { promisify } = require('node:util');
const WebSocket = require('ws');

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

function publicOptions(address) {
  return {
    agent: false, family: 4, autoSelectFamily: false,
    lookup: (_, __, done) => done(null, address, 4),
    signal: AbortSignal.timeout(6000),
  };
}

function checkPage(url, address, expectedInstance, { method = 'GET', contentType, marker }) {
  return new Promise((resolve, reject) => {
    const probe = request(url, { ...publicOptions(address), method }, response => {
      const type = response.headers['content-type'] || '';
      if (response.statusCode !== 200 || response.headers['x-arena-instance'] !== expectedInstance || !contentType.test(type)) {
        response.resume();
        reject(new Error('Réponse incorrecte pour ' + url.pathname));
        return;
      }
      if (!marker) {
        response.resume();
        resolve();
        return;
      }
      let content = '';
      response.setEncoding('utf8');
      response.on('data', chunk => {
        content += chunk;
        if (content.length > 32000) response.destroy(new Error('Page de connexion inattendue'));
      });
      response.on('error', reject);
      response.on('end', () => {
        if (content.includes(marker)) resolve();
        else reject(new Error('Page de connexion Arena introuvable'));
      });
    });
    probe.on('error', reject);
    probe.end();
  });
}

async function verifyPublicEdge(url, address, expectedInstance = instance) {
  const assets = { method: 'HEAD', contentType: /(?:java|ecma)script/i };
  const live = new URL('/ws', url);
  live.protocol = 'wss:';
  const liveCheck = new Promise((resolve, reject) => {
    const socket = new WebSocket(live, {
      ...publicOptions(address), handshakeTimeout: 6000,
    });
    const timeout = setTimeout(() => socket.terminate(), 6000);
    socket.on('error', reject);
    socket.on('close', code => {
      clearTimeout(timeout);
      if (code === 1008) resolve();
      else reject(new Error('Connexion temps réel Arena inaccessible'));
    });
  });
  await Promise.all([
    checkPage(new URL('/health', url), address, expectedInstance, { contentType: /application\/json/i }),
    checkPage(new URL('/?espace=etudiant', url), address, expectedInstance, {
      contentType: /text\/html/i, marker: '<title>Business War Arena</title>',
    }),
    checkPage(new URL('/arena-final-bootstrap.js', url), address, expectedInstance, assets),
    checkPage(new URL('/arena-final.dart.js', url), address, expectedInstance, assets),
    liveCheck,
  ]);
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
    return { pending: true, error: 'Tailscale prépare le lien public. La vérification continue automatiquement.' };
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
    return { pending: true, error: 'Arena attend la page de connexion et le temps réel sur Internet. Laisse Arena et Tailscale ouverts.' };
  }
}

module.exports = { configuredUrl, defaultPort, getClassLink, instance, publicAddresses, portInUse, verifyPublicEdge };
