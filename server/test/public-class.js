const assert = require('node:assert/strict');
const { resolve4 } = require('node:dns/promises');
const { once } = require('node:events');
const WebSocket = require('ws');
const { publicAddresses, verifyPublicEdge } = require('../src/class-link');

const local = process.env.BASE;
const publicUrl = new URL(process.env.ARENA_TEST_PUBLIC_URL);
assert.equal(publicUrl.protocol, 'https:');

async function api(origin, route, method = 'GET', data, token) {
  const result = await fetch(new URL('/api' + route, origin), {
    method,
    headers: {
      'Content-Type': 'application/json', Origin: new URL(origin).origin,
      ...(token ? { Authorization: 'Bearer ' + token } : {}),
    },
    body: data === undefined ? undefined : JSON.stringify(data),
    signal: AbortSignal.timeout(15000),
  });
  return { status: result.status, ...await result.json() };
}

async function main() {
  const health = await fetch(local + '/health', { signal: AbortSignal.timeout(5000) });
  const instance = health.headers.get('x-arena-instance');
  assert.ok(instance);
  const addresses = publicAddresses((await resolve4(publicUrl.hostname)).map(data => ({ type: 1, data })));
  assert.ok(addresses.length, 'Le relais doit être accessible avec une adresse publique IPv4.');
  await Promise.any(addresses.map(address => verifyPublicEdge(publicUrl, address, instance)));
  const landing = await fetch(publicUrl, { redirect: 'manual', signal: AbortSignal.timeout(10000) });
  assert.equal(landing.status, 302);
  assert.equal(landing.headers.get('location'), '/?espace=etudiant');

  const password = 'Arena-Test-Public-Uniquement-2026';
  assert.equal((await api(publicUrl, '/setup/first-access', 'POST', { password })).status, 403);
  const owner = await api(local, '/setup/first-access', 'POST', { password });
  assert.equal(owner.status, 200);
  const game = await api(local, '/games', 'POST', {
    name: 'Classe de vérification', companies: [{ name: 'Alpha' }, { name: 'Bêta' }],
  }, owner.token);
  assert.equal(game.status, 200);
  const { companies } = await api(local, '/games/' + game.gameId, 'GET', undefined, owner.token);
  const username = 'etudiant.verification';
  assert.equal((await api(publicUrl, '/auth/register-student', 'POST', {
    username, name: 'Étudiant fictif', password,
  })).status, 201);
  const student = await api(publicUrl, '/auth/login', 'POST', { username, password });
  assert.equal(student.user.role, 'student');
  const live = new URL('/ws', publicUrl);
  live.protocol = 'wss:';
  live.searchParams.set('token', student.token);
  const ws = new WebSocket(live, { handshakeTimeout: 10000 });
  try {
    await once(ws, 'open', { signal: AbortSignal.timeout(10000) });
    const [notification, invitation] = await Promise.all([
      once(ws, 'message', { signal: AbortSignal.timeout(12000) }),
      api(local, '/games/' + game.gameId + '/student-invitations', 'POST', {
        username, companyId: companies[0].id, post: 'Finance',
      }, owner.token),
    ]);
    assert.equal(invitation.status, 201);
    assert.equal(JSON.parse(notification[0]).type, 'invitations');
    const entered = await api(publicUrl, '/student/games/' + game.gameId + '/access', 'POST', {}, student.token);
    assert.equal(entered.user?.role, 'member');
    console.log('OK    HTTPS public, page étudiante, création de profil, connexion, invitation WSS et accès à la partie.');
  } finally {
    ws.terminate();
  }
}

main().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
