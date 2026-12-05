const assert = require('node:assert/strict');
const { once } = require('node:events');
const path = require('node:path');
const WebSocket = require(path.join(process.argv[2], 'node_modules/ws'));
const local = process.env.BASE;
const wait = (ms) => new Promise(resolve => setTimeout(resolve, ms));

async function api(origin, method, route, body, token) {
  const response = await fetch(origin + '/api' + route, {
    method,
    headers: { 'Content-Type': 'application/json', Origin: origin,
      ...(token ? { Authorization: 'Bearer ' + token } : {}) },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(12000),
  });
  const result = await response.json().catch(() => ({}));
  return { status: response.status, ...result };
}

async function publicAddress(share) {
  assert.equal((await share('POST')).running, true);
  let lastObservation = 'aucune adresse annoncée';
  for (let attempt = 0; attempt < 45; attempt++) {
    const { url, error } = await share('GET');
    if (error) throw new Error(error);
    if (url) {
      try {
        const response = await fetch(url + '/health', { signal: AbortSignal.timeout(4000) });
        if (response.ok) {
          await response.body?.cancel();
          return url;
        }
        lastObservation = 'HTTP ' + response.status;
        await response.body?.cancel();
      } catch (error) {
        lastObservation = error.cause?.code || error.name;
      }
    }
    await wait(2000);
  }
  throw new Error('Adresse HTTPS indisponible (' + lastObservation + ').');
}

(async () => {
  const owner = await api(local, 'POST', '/setup/first-access', { password: 'Arena-Test-Internet-2026' });
  assert.equal(owner.status, 200);
  const share = (method) => api(local, method, '/internet-share', method === 'POST' ? {} : null, owner.token);
  let ws;
  try {
    let address;
    for (let attempt = 1; attempt <= 3; attempt++) {
      try {
        address = await publicAddress(share);
        break;
      } catch (error) {
        console.error('Tentative ' + attempt + ' : ' + error.message);
        if (attempt === 3) throw error;
        await share('DELETE');
        await wait(attempt * 15000);
      }
    }
    assert.equal((await fetch(address, { signal: AbortSignal.timeout(12000) })).status, 200);
    assert.equal((await api(address, 'POST', '/setup/first-access', { password: 'Arena-Autre-2026' })).status, 403);
    assert.equal((await api(address, 'POST', '/internet-share', {}, owner.token)).status, 403);
    const code = await api(local, 'POST', '/auth/professor-invitation', { username: 'professeur.distant' }, owner.token);
    const teacher = await api(address, 'POST', '/auth/register-professor', {
      username: 'professeur.distant', name: 'Professeur fictif', password: 'Arena-Prof-Distant-2026', code: code.code,
    });
    assert.equal(teacher.user?.role, 'professor');
    const student = await api(address, 'POST', '/auth/register-student', {
      username: 'eleve.distant', name: 'Élève fictif', password: 'Arena-Eleve-Distant-2026',
    });
    assert.equal(student.user?.role, 'student');
    const game = await api(address, 'POST', '/games', { name: 'Classe fictive à distance', companies: [
      { name: 'Entreprise A' }, { name: 'Entreprise B' },
    ] }, teacher.token);
    assert.equal(game.status, 200);
    const detail = await api(address, 'GET', '/games/' + game.gameId, null, teacher.token);
    ws = new WebSocket(address.replace('https:', 'wss:') + '/ws?token=' + student.token, { handshakeTimeout: 12000 });
    await once(ws, 'open', { signal: AbortSignal.timeout(12000) });
    const event = once(ws, 'message', { signal: AbortSignal.timeout(12000) });
    const invite = await api(address, 'POST', '/games/' + game.gameId + '/student-invitations', {
      username: student.user.username, companyId: detail.companies[0].id, post: 'Finance',
    }, teacher.token);
    assert.equal(invite.status, 201);
    assert.equal(JSON.parse((await event)[0]).type, 'invitations');
    const accepted = await api(address, 'POST', '/student/games/' + game.gameId + '/access', {}, student.token);
    assert.equal(accepted.user?.role, 'member');
    console.log('HTTPS public, ouverture de l’interface, comptes distants, invitation WebSocket et entrée dans la partie : OK.');
  } finally {
    ws?.terminate();
    assert.equal((await share('DELETE')).running, false);
  }
})().catch(error => { console.error(error.message); process.exitCode = 1; });
