const http = require('http');
const path = require('path');
const express = require('express');
const cors = require('cors');
const { verifyToken } = require('./auth');
const routes = require('./routes');
const hub = require('./hub');
const game = require('./game');
require('./setup').ensureOwner();

const app = express();
app.set('trust proxy', process.env.TRUST_PROXY === '1' ? 1 : false);
app.disable('x-powered-by');
app.use(cors());
app.use(express.json({ limit: '200kb' }));
app.get('/health', (req, res) => res.json({ ok: true, now: Date.now() }));
app.use('/api', routes);
app.use('/api', require('./routes2'));
app.use(express.static(path.join(__dirname, '..', 'public')));

const server = http.createServer(app);

setInterval(() => {
  try {
    game.tick();
  } catch (e) {
    console.error(e);
  }
}, 1000);

const desktop = process.env.BUSINESS_WAR_DESKTOP === '1';
let port = Number(process.env.PORT || 3000);
if (desktop) {
  process.stdin.resume();
  process.stdin.once('end', () => process.exit(0));
}

server.on('error', (error) => {
  if (desktop && error.code === 'EADDRINUSE' && port < 3009) {
    port += 1;
    server.listen(port, process.env.BUSINESS_WAR_HOST || '0.0.0.0');
    return;
  }
  console.error(error);
  process.exit(1);
});
server.once('listening', () => {
  hub.attach(server, verifyToken);
  const actualPort = server.address().port;
  console.log(`Business War : serveur dÃ©marrÃ© sur le port ${actualPort}`);
  if (desktop && process.platform === 'win32') console.log(`BUSINESS_WAR_READY ${actualPort}`);
});
server.listen(port, process.env.BUSINESS_WAR_HOST || '0.0.0.0');

module.exports = server;
