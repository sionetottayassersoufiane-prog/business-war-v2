const assert = require('node:assert/strict');
const { configuredUrl, publicAddresses, portInUse } = require('../src/class-link');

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
assert.deepEqual(publicAddresses(['127.0.0.1', '192.168.1.8', '100.100.100.100', '8.8.8.8']
  .map(data => ({ type: 1, data }))), ['8.8.8.8']);
console.log('OK    Une adresse de boucle locale, Wi-Fi ou Tailscale privée ne peut pas être validée comme lien public.');
assert.equal(portInUse(config, 39172), false);
assert.equal(portInUse(config, 39173), true);
assert.equal(portInUse({ TCP: { 443: { TCPForward: '127.0.0.1:3000' } } }, 39172), true);
console.log('OK    Activer Arena ne remplace pas le partage d’un autre site.');
