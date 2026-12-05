const assert = require('node:assert/strict');
const { configuredUrl } = require('../src/class-link');

const endpoint = 'arena.classe.ts.net:443';
const config = {
  AllowFunnel: { [endpoint]: true },
  Web: { [endpoint]: { Handlers: { '/': { Proxy: 'http://127.0.0.1:39172' } } } },
};
assert.equal(configuredUrl(config, 39172).origin, 'https://arena.classe.ts.net');
assert.equal(configuredUrl(config, 39173), null);
assert.equal(configuredUrl({ ...config, AllowFunnel: { [endpoint]: false } }, 39172), null);
assert.equal(configuredUrl({ AllowFunnel: { 'arena.example.org:443': true }, Web: config.Web }, 39172), null);
console.log('OK    Le lien doit être un Funnel public dirigé vers le port de cette classe.');
