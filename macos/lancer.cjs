const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawn } = require('node:child_process');
const { randomBytes } = require('node:crypto');
const { createInterface } = require('node:readline');

const data = process.env.DATA_DIR;
const sessionFile = path.join(data, 'session.lock');

function open(port) {
  const url = `http://localhost:${port}/`;
  const browser = spawn('/usr/bin/open', [url], { stdio: 'ignore' });
  browser.on('error', () => console.log(`Ouvre ${url} dans ton navigateur.`));
  browser.on('exit', (code) => {
    if (code) console.log(`Ouvre ${url} dans ton navigateur.`);
  });
}

function acquireSession() {
  try {
    fs.writeFileSync(sessionFile, String(process.pid), { flag: 'wx' });
    process.once('exit', () => fs.rmSync(sessionFile, { force: true }));
    return true;
  } catch (error) {
    if (error.code !== 'EEXIST') throw error;
  }

  const [pidText, portText] = fs.readFileSync(sessionFile, 'utf8').trim().split(/\s+/);
  const pid = Number(pidText);
  const port = Number(portText);
  if (!Number.isInteger(pid) || pid <= 0) {
    console.log('Business War est en cours de démarrage.');
    return false;
  }
  try {
    process.kill(pid, 0);
  } catch (error) {
    if (error.code !== 'ESRCH') throw error;
    fs.rmSync(sessionFile, { force: true });
    return acquireSession();
  }
  if (Number.isInteger(port) && port >= 3000 && port <= 3009) open(port);
  else console.log('Business War est en cours de démarrage.');
  return false;
}

function launch() {
  fs.mkdirSync(data, { recursive: true });
  if (!acquireSession()) return;

  process.env.PORT = '3000';
  process.env.BUSINESS_WAR_DESKTOP = '1';
  const recoveryKey = randomBytes(32).toString('base64');
  process.env.BUSINESS_WAR_RECOVERY_KEY = recoveryKey;
  for (const signal of ['SIGINT', 'SIGHUP', 'SIGTERM']) {
    process.once(signal, () => process.exit(0));
  }

  const server = require('./server/src/index');
  server.once('listening', () => {
    const port = server.address().port;
    fs.appendFileSync(sessionFile, ` ${port}`);
    const addresses = Object.values(os.networkInterfaces()).flat().filter((entry) =>
      entry.family === 'IPv4' && !entry.internal && !entry.address.startsWith('169.254.'));
    for (const address of new Set(addresses.map((entry) => entry.address))) {
      console.log(`Adresse pour les élèves sur le même réseau : http://${address}:${port}/`);
    }
    console.log(`Guide de présentation : http://localhost:${port}/guide.html`);
    console.log('Garde cette fenêtre ouverte pendant la partie. Pour quitter, appuie sur Ctrl+C.\n');
    if (process.stdin.isTTY) enableRecovery(port, recoveryKey);
    open(port);
  });
}

function enableRecovery(port, recoveryKey) {
  const terminal = createInterface({ input: process.stdin, output: process.stdout });
  console.log('Mot de passe du professeur oublié ? Tape R puis Entrée.');
  let awaitingConfirmation = false;
  terminal.on('line', async (line) => {
    const answer = line.trim().toUpperCase();
    if (!awaitingConfirmation) {
      if (answer !== 'R') return;
      awaitingConfirmation = true;
      console.log('Tape OUI puis Entrée pour choisir un nouveau mot de passe. Les parties sont conservées.');
      return;
    }
    awaitingConfirmation = false;
    if (answer !== 'OUI') return;
    try {
      const response = await fetch(`http://127.0.0.1:${port}/api/setup/recover`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Arena-Recovery': recoveryKey },
        body: '{}',
      });
      if (!response.ok) throw new Error('Accès refusé.');
      open(port);
    } catch (error) {
      console.log('Impossible de récupérer le compte. Relance Arena et réessaie.');
    }
  });
}

launch();
