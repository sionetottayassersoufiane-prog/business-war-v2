const { spawn } = require('node:child_process');
const { existsSync } = require('node:fs');
const path = require('node:path');

const binary = process.env.ARENA_CLOUDFLARED || path.join(
  __dirname, '..', '..', 'runtime', process.platform === 'win32' ? 'cloudflared.exe' : 'cloudflared'
);
let active = null;
let error = null;
const available = () => existsSync(binary);
const status = () => ({ running: active !== null, url: active?.ready ? active.url : null, error });

function stop() {
  const previous = active;
  active = null;
  error = null;
  if (previous) {
    clearTimeout(previous.timeout);
    previous.child.kill();
  }
  return status();
}

function start(port) {
  if (active) return status();
  error = null;
  const child = spawn(binary, ['tunnel', '--url', 'http://127.0.0.1:' + port,
    '--protocol', 'http2', '--no-autoupdate'], { windowsHide: true, stdio: ['ignore', 'ignore', 'pipe'] });
  const tunnel = { child, url: null, ready: false, buffer: '' };
  active = tunnel;
  function fail(message) {
    if (active !== tunnel) return;
    stop();
    error = message;
  }
  tunnel.timeout = setTimeout(() => fail('Délai dépassé. Vérifie la connexion Internet de cette machine et réessaie.'), 45000);
  child.stderr.setEncoding('utf8');
  child.stderr.on('data', (chunk) => {
    if (active !== tunnel) return;
    tunnel.buffer += chunk;
    const lines = tunnel.buffer.split('\n');
    tunnel.buffer = lines.pop().slice(-4096);
    for (const line of lines) {
      tunnel.url ||= line.match(/https:\/\/[a-z0-9-]+\.trycloudflare\.com\b/)?.[0] || null;
      if (line.includes('Registered tunnel connection')) tunnel.ready = true;
    }
    if (tunnel.ready && tunnel.url) clearTimeout(tunnel.timeout);
  });
  child.on('error', () => fail('Le composant de connexion Internet est indisponible.'));
  child.on('close', () => fail('Le lien Internet a été interrompu. Rouvre-le pour en créer un nouveau.'));
  return status();
}

process.once('exit', stop);
module.exports = { available, start, status, stop };
