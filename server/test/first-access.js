const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const base = process.env.BASE;
const key = process.env.BUSINESS_WAR_RECOVERY_KEY;
const initial = 'Arena-premier-acces-2026';
const renewed = 'Arena-recuperation-2026';

async function request(route, { method = 'GET', body, headers = {} } = {}) {
  const response = await fetch(base + '/api' + route, {
    method, headers: { 'Content-Type': 'application/json', ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  return { status: response.status, data: await response.json() };
}

const configure = (password, headers = { Origin: base }) =>
  request('/setup/first-access', { method: 'POST', body: { password }, headers });
const recover = (proof) => request('/setup/recover', {
  method: 'POST', body: {}, headers: { 'X-Arena-Recovery': proof },
});

(async () => {
  assert.deepEqual((await request('/setup/first-access')).data, { username: 'professeur' });
  assert.equal(fs.existsSync(path.join(process.env.DATA_DIR, 'PREMIER-MOT-DE-PASSE.txt')), false);
  assert.equal((await configure(initial, {})).status, 403);
  assert.deepEqual((await request('/setup/first-access', { headers: { 'X-Forwarded-For': '192.0.2.10' } })).data, {});
  assert.equal((await configure(initial, { Origin: 'http://example.invalid' })).status, 403);
  assert.equal((await configure('court')).status, 400);
  const first = await configure(initial);
  assert.equal(first.status, 200);
  assert.equal(first.data.user.username, 'professeur');
  assert.equal(first.data.user.mustChange, false);
  assert.equal((await configure(renewed)).status, 409);
  const authorization = { Authorization: 'Bearer ' + first.data.token };
  const game = await request('/games', { method: 'POST', headers: authorization,
    body: { name: 'Partie conservée', companies: [{ name: 'Alpha' }, { name: 'Bêta' }] } });
  assert.equal(game.status, 200);
  assert.equal((await recover('incorrecte')).status, 403);
  assert.equal((await recover(key)).status, 200);
  assert.equal((await request('/me', { headers: authorization })).status, 401);
  assert.equal((await request('/auth/login', { method: 'POST', body: { username: 'professeur', password: initial } })).status, 401);
  const reset = await configure(renewed);
  assert.equal(reset.status, 200);
  const savedGames = await request('/games', { headers: { Authorization: 'Bearer ' + reset.data.token } });
  assert.ok(savedGames.data.games.some(entry => entry.name === 'Partie conservée'));
  console.log('Premier accès local, refus des autres origines, récupération et conservation des parties : OK.');
})().catch(error => { console.error(error); process.exitCode = 1; });
