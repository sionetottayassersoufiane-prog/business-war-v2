const { WebSocketServer } = require('ws');
const clients = new Set();

function attach(server, verify) {
  const wss = new WebSocketServer({ server, path: '/ws' });
  wss.on('connection', (ws, req) => {
    const token = new URL(req.url, 'http://localhost').searchParams.get('token') || '';
    const u = verify(token);
    if (!u) {
      ws.close(1008, 'Session requise');
      return;
    }
    const c = { ws, meta: { userId: u.id, role: u.role, gameId: u.game_id, companyId: u.company_id, profileId: u.student_profile_id } };
    clients.add(c);
    ws.on('close', () => clients.delete(c));
    ws.on('error', () => clients.delete(c));
  });
}

function notify(g) {
  if (!g) return;
  const msg = JSON.stringify({ type: 'refresh', gameId: g.id });
  for (const c of clients) {
    if (c.ws.readyState !== 1) continue;
    const mine = c.meta.role === 'professor' && c.meta.userId === g.professor_id;
    if (mine || c.meta.gameId === g.id) c.ws.send(msg);
  }
}

function isOnline(companyId) {
  for (const c of clients) if (c.meta.companyId === companyId && c.ws.readyState === 1) return true;
  return false;
}

function disconnectUser(userId) {
  for (const client of clients) {
    if (client.meta.userId === userId || client.meta.profileId === userId) client.ws.close();
  }
}

function notifyProfile(studentId) {
  for (const client of clients) {
    if (client.meta.userId === studentId && client.ws.readyState === 1) {
      client.ws.send(JSON.stringify({ type: 'invitations' }));
    }
  }
}

module.exports = { attach, notify, isOnline, disconnectUser, notifyProfile };
