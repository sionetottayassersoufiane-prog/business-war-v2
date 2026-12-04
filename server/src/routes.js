const express = require('express');
const bcrypt = require('bcryptjs');
const crypto = require('crypto');
const db = require('./db');
const { sign, auth, limiter, signShort, verifyShort } = require('./auth');
const { randomPassword, slug, clamp, num } = require('./util');
const game = require('./game');
const hub = require('./hub');
const engine = require('./engine');
const reports = require('./reports');
const extras = require('./extras');
const { primaryProfessor, removeOwnerPasswordFile } = require('./setup');

const r = express.Router();
const now = () => Date.now();
const COLORS = ['#1e88e5', '#e53935', '#43a047', '#fb8c00', '#8e24aa', '#00acc1', '#d81b60', '#6d4c41', '#546e7a', '#c0ca33'];
const POSTS = ['Marketing', 'Finance', 'Production', 'Ressources humaines', 'Informatique', 'Commercial', 'Juridique', 'Qualité et environnement', 'Recherche et développement', 'Communication', 'Autre'];
const STRATEGIES = ['prudent', 'audacieux'];
const PRIORITIES = ['treso', 'parts', 'reputation'];
const TIERS = ['or', 'argent', 'bronze', 'special'];
const FORMATS = ['tex', 'pdf', 'pdfsimple', 'docx'];

const isPrimaryProfessor = (u) => u.role === 'professor' &&
  primaryProfessor()?.id === u.id;

const pub = (u) => ({
  id: u.id,
  username: u.username,
  role: u.role,
  name: u.name,
  post: u.post,
  companyId: u.company_id,
  gameId: u.game_id,
  mustChange: !!u.must_change,
  canInviteProfessors: isPrimaryProfessor(u),
});

const wrap = (fn) => async (req, res) => {
  try {
    await fn(req, res);
  } catch (e) {
    console.error(e);
    if (!res.headersSent) res.status(500).json({ error: 'Erreur serveur' });
  }
};

function localSetup(req) {
  if (process.env.BUSINESS_WAR_HOSTED === '1' || process.env.TRUST_PROXY === '1') return false;
  if (!['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(req.socket.remoteAddress)) return false;
  if (req.get('forwarded') || req.get('x-forwarded-for') || req.get('x-forwarded-host')) return false;
  return /^(?:localhost|127\.0\.0\.1|\[::1\])(?::\d{1,5})?$/i.test(req.get('host') || '');
}

r.get('/setup/first-access', wrap((req, res) => {
  res.set('Cache-Control', 'no-store');
  const origin = req.get('origin');
  const owner = localSetup(req) && (!origin || origin === 'http://' + req.get('host')) && primaryProfessor();
  res.json(owner?.must_change ? { username: owner.username } : {});
}));

r.post('/setup/first-access', wrap((req, res) => {
  if (!localSetup(req) || req.get('origin') !== 'http://' + req.get('host')) {
    return res.status(403).json({ error: 'Ouvre Arena sur l’appareil qui héberge le jeu.' });
  }
  const owner = primaryProfessor();
  if (!owner?.must_change) return res.status(409).json({ error: 'Ce compte a déjà été configuré. Actualise la page.' });
  const password = req.body?.password;
  if (typeof password !== 'string' || password.length < 8 || Buffer.byteLength(password, 'utf8') > 72) {
    return res.status(400).json({ error: 'Choisis un mot de passe d’au moins 8 caractères et de 72 octets au maximum.' });
  }
  const changed = db.prepare('UPDATE users SET hash=?, tv=tv+1, must_change=0 WHERE id=? AND must_change=1')
    .run(bcrypt.hashSync(password, 10), owner.id);
  if (!changed.changes) return res.status(409).json({ error: 'Ce compte a déjà été configuré. Actualise la page.' });
  removeOwnerPasswordFile();
  hub.disconnectUser(owner.id);
  const user = db.prepare('SELECT * FROM users WHERE id=?').get(owner.id);
  res.set('Cache-Control', 'no-store').json({ token: sign(user), user: pub(user) });
}));

r.post('/setup/recover', wrap((req, res) => {
  const expected = Buffer.from(process.env.BUSINESS_WAR_RECOVERY_KEY || '');
  const proof = Buffer.from(req.get('x-arena-recovery') || '');
  if (!localSetup(req) || req.get('origin') || expected.length < 32 ||
      proof.length !== expected.length || !crypto.timingSafeEqual(proof, expected)) {
    return res.status(403).json({ error: 'Utilise la fenêtre de lancement pour récupérer ce compte.' });
  }
  const owner = primaryProfessor();
  if (!owner) return res.status(404).json({ error: 'Compte professeur introuvable.' });
  db.prepare('UPDATE users SET hash=?, tv=tv+1, must_change=1 WHERE id=?')
    .run(bcrypt.hashSync(randomPassword(32), 10), owner.id);
  removeOwnerPasswordFile();
  hub.disconnectUser(owner.id);
  res.set('Cache-Control', 'no-store').json({ ok: true });
}));

function uniqueUsername(base) {
  let u;
  do {
    u = base + Math.floor(100 + Math.random() * 900);
  } while (db.prepare('SELECT 1 FROM users WHERE username=?').get(u));
  return u;
}

function gameCode() {
  const A = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  let c;
  do {
    const b = crypto.randomBytes(6);
    c = Array.from(b, (x) => A[x % A.length]).join('');
  } while (db.prepare('SELECT 1 FROM games WHERE code=?').get(c));
  return c;
}

function own(req, res) {
  const g = db.prepare('SELECT * FROM games WHERE id=?').get(Number(req.params.id));
  if (!g || g.professor_id !== req.user.id) {
    res.status(404).json({ error: 'Partie introuvable' });
    return null;
  }
  return g;
}

function createAccount({ username, name, role, companyId, gameId, post }) {
  const pw = randomPassword();
  const un = uniqueUsername(username);
  const info = db
    .prepare('INSERT INTO users(username,hash,role,name,company_id,game_id,post,must_change,created_at) VALUES(?,?,?,?,?,?,?,1,?)')
    .run(un, bcrypt.hashSync(pw, 8), role, name, companyId, gameId, post, now());
  return { id: Number(info.lastInsertRowid), username: un, password: pw };
}

r.get(
  '/join/:code',
  wrap((req, res) => {
    const g = db.prepare('SELECT name, theme, status FROM games WHERE code=?').get(String(req.params.code || '').toUpperCase());
    if (!g) return res.status(404).json({ error: 'Code de partie inconnu' });
    res.json({ name: g.name, theme: g.theme, status: g.status });
  })
);

r.post(
  '/auth/professor-invitation',
  auth(['professor']),
  wrap((req, res) => {
    if (!isPrimaryProfessor(req.user)) {
      return res.status(403).json({ error: 'Seul le professeur responsable du serveur peut créer une invitation.' });
    }
    const code = crypto.randomBytes(18).toString('base64url');
    const digest = crypto.createHash('sha256').update(code).digest('hex');
    db.prepare(
      'INSERT INTO professor_invitation(slot,digest) VALUES(1,?) ON CONFLICT(slot) DO UPDATE SET digest=excluded.digest'
    ).run(digest);
    res.set('Cache-Control', 'no-store').json({ code });
  })
);

r.post(
  '/auth/register-professor',
  wrap((req, res) => {
    const asText = (value) => typeof value === 'string' ? value : '';
    const b = req.body || {};
    const username = asText(b.username).trim().toLowerCase();
    const name = asText(b.name).trim();
    const password = asText(b.password);
    if (!/^[a-z0-9][a-z0-9._-]{2,31}$/.test(username)) {
      return res.status(400).json({ error: 'Utilise entre 3 et 32 caractères pour ton identifiant, avec des lettres sans accent, des chiffres, un point, un tiret ou un trait bas.' });
    }
    if (name.length < 2 || name.length > 60) {
      return res.status(400).json({ error: 'Ton nom doit compter entre 2 et 60 caractères.' });
    }
    if (password.length < 8 || Buffer.byteLength(password, 'utf8') > 72) {
      return res.status(400).json({ error: 'Choisis un mot de passe de 8 caractères minimum et 72 octets maximum.' });
    }

    const key = 'professor-registration|' + req.ip;
    if (limiter.blocked(key)) {
      return res.status(429).json({ error: 'Trop d’essais, réessaie dans 10 minutes.' });
    }
    const invitation = asText(b.code).trim();
    const stored = db.prepare('SELECT digest FROM professor_invitation WHERE slot=1').get();
    const candidate = crypto.createHash('sha256').update(invitation).digest();
    if (!stored || !crypto.timingSafeEqual(candidate, Buffer.from(stored.digest, 'hex'))) {
      limiter.fail(key);
      return res.status(403).json({ error: 'Invitation invalide. Demande le code au professeur responsable du serveur.' });
    }
    limiter.ok(key);
    if (db.prepare('SELECT id FROM users WHERE username=?').get(username)) {
      return res.status(409).json({ error: 'Cet identifiant est déjà pris.' });
    }
    const hash = bcrypt.hashSync(password, 10);
    const created = db.prepare(
      "INSERT INTO users(username,hash,role,name,must_change,created_at) VALUES(?,?,'professor',?,0,?)"
    ).run(username, hash, name, now());
    const user = db.prepare('SELECT * FROM users WHERE id=?').get(Number(created.lastInsertRowid));
    res.set('Cache-Control', 'no-store').status(201).json({ token: sign(user), user: pub(user) });
  })
);

r.post(
  '/auth/login',
  wrap((req, res) => {
    const un = String((req.body || {}).username || '').trim().toLowerCase();
    const pw = String((req.body || {}).password || '');
    const key = un + '|' + req.ip;
    if (limiter.blocked(key)) return res.status(429).json({ error: 'Trop d’essais, réessaie dans 10 minutes' });
    const u = db.prepare('SELECT * FROM users WHERE username=?').get(un);
    const good = !!u && !u.suspended && bcrypt.compareSync(pw, u.hash);
    db.prepare('INSERT INTO logins(user_id,username,ip,at,ok) VALUES(?,?,?,?,?)').run(u ? u.id : null, un, req.ip, now(), good ? 1 : 0);
    if (!good) {
      limiter.fail(key);
      const msg = u && u.suspended ? 'Ce compte est suspendu. Contacte le professeur.' : 'Identifiant ou mot de passe incorrect';
      return res.status(401).json({ error: msg });
    }
    limiter.ok(key);
    res.json({ token: sign(u), user: pub(u) });
  })
);

r.post(
  '/auth/change-password',
  auth(),
  wrap((req, res) => {
    const { oldPassword, newPassword } = req.body || {};
    if (!bcrypt.compareSync(String(oldPassword || ''), req.user.hash)) return res.status(400).json({ error: 'Ancien mot de passe incorrect' });
    if (!newPassword || String(newPassword).length < 8) return res.status(400).json({ error: '8 caractères minimum' });
    if (String(newPassword) === String(oldPassword)) return res.status(400).json({ error: 'Choisis un mot de passe différent' });
    db.prepare('UPDATE users SET hash=?, tv=tv+1, must_change=0 WHERE id=?').run(bcrypt.hashSync(String(newPassword), 10), req.user.id);
    if (req.user.role === 'professor' && req.user.must_change) removeOwnerPasswordFile();
    const u = db.prepare('SELECT * FROM users WHERE id=?').get(req.user.id);
    res.json({ token: sign(u), user: pub(u) });
  })
);

r.get('/me', auth(), (req, res) => res.json({ user: pub(req.user), serverNow: now() }));

r.put(
  '/me',
  auth(['professor']),
  wrap((req, res) => {
    const b = req.body || {};
    const name = String(b.name || req.user.name).trim().slice(0, 60);
    const un = String(b.username || req.user.username).trim().toLowerCase();
    if (un.length < 3) return res.status(400).json({ error: 'Identifiant trop court' });
    const clash = db.prepare('SELECT id FROM users WHERE username=? AND id<>?').get(un, req.user.id);
    if (clash) return res.status(409).json({ error: 'Cet identifiant est déjà pris' });
    db.prepare('UPDATE users SET name=?, username=? WHERE id=?').run(name, un, req.user.id);
    res.json({ user: pub(db.prepare('SELECT * FROM users WHERE id=?').get(req.user.id)) });
  })
);

r.get(
  '/games',
  auth(['professor']),
  wrap((req, res) => {
    const rows = db
      .prepare('SELECT g.*, (SELECT COUNT(*) FROM companies c WHERE c.game_id=g.id) AS companies FROM games g WHERE professor_id=? ORDER BY id DESC')
      .all(req.user.id);
    res.json({ games: rows, serverNow: now() });
  })
);

r.post(
  '/games',
  auth(['professor']),
  wrap((req, res) => {
    const b = req.body || {};
    const list = Array.isArray(b.companies) ? b.companies : [];
    if (!b.name || list.length < 2 || list.length > 20) return res.status(400).json({ error: 'Un nom et entre 2 et 20 entreprises sont requis' });
    const years = clamp(Math.round(num(b.years, 6)), 1, 30);
    const ys = clamp(Math.round(num(b.yearSeconds, 600)), 30, 7200);
    const marketBase = Math.max(100000, num(b.marketBase, 6000000));
    const level = b.level === 'decouverte' ? 'decouverte' : 'complet';
    const out = db.transaction(() => {
      const code = gameCode();
      const gi = db
        .prepare(
          'INSERT INTO games(professor_id,name,theme,years,year_seconds,status,year,briefing,market_base,growth,created_at,level,code,help,notes) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)'
        )
        .run(req.user.id, String(b.name).trim(), b.theme || 'Libre', years, ys, 'draft', 0, String(b.briefing || ''), marketBase, clamp(num(b.growth, 3) / 100, -0.5, 1), now(), level, code, b.help ? 1 : 0, String(b.notes || '').slice(0, 2000));
      const gid = Number(gi.lastInsertRowid);
      db.prepare('UPDATE games SET dossier_load=?, vacant_policy=?, hide_end=?, board_on=?, board_growth=? WHERE id=?').run(
        clamp(Math.round(num(b.dossierLoad, 3)), 0, 20),
        b.vacantPolicy === 'auto' ? 'auto' : 'cumul',
        b.hideEnd ? 1 : 0,
        b.boardOn === false ? 0 : 1,
        clamp(num(b.boardGrowth, 3) / 100, -0.5, 1),
        gid
      );
      const credentials = [];
      list.forEach((c, i) => {
        const name = String(c.name || `Entreprise ${i + 1}`).trim();
        const co = {
          capacity: (marketBase / list.length) * 1.35,
          brand: 400000,
          quality: 50,
          cash: num(c.cash, 1000000),
          debt: Math.max(0, num(c.debt, 0)),
        };
        const startNet = co.cash - co.debt + engine.initialAssets(co);
        const ci = db
          .prepare(
            'INSERT INTO companies(game_id,name,color,cash,debt,reputation,share,workforce,climate,quality,capacity,brand,distrib,productivity,wage_level,start_net) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)'
          )
          .run(gid, name, c.color || COLORS[i % COLORS.length], co.cash, co.debt, clamp(num(c.reputation, 50), 0, 100), 100 / list.length, Math.max(5, Math.round(num(c.workforce, 50))), clamp(num(c.climate, 60), 0, 100), 50, co.capacity, 400000, 333333, 12.5, 1, startNet);
        const newId = Number(ci.lastInsertRowid);
        extras.createStaff(newId, `${gid}:${i}`);
        if (['agressif', 'prudent', 'imitateur'].includes(c.bot)) {
          db.prepare('UPDATE companies SET bot=? WHERE id=?').run(c.bot, newId);
          return;
        }
        const acc = createAccount({ username: slug(name), name: `PDG ${name}`, role: 'ceo', companyId: Number(ci.lastInsertRowid), gameId: gid, post: 'PDG' });
        credentials.push({ companyId: Number(ci.lastInsertRowid), company: name, username: acc.username, password: acc.password });
      });
      return { gameId: gid, code, credentials };
    })();
    res.json(out);
  })
);

function gameDetail(g) {
  const companies = db.prepare('SELECT * FROM companies WHERE game_id=? ORDER BY id').all(g.id);
  const dec = {};
  db.prepare('SELECT company_id, submitted, updated_by, updated_at FROM decisions WHERE year=? AND company_id IN (SELECT id FROM companies WHERE game_id=?)')
    .all(g.year, g.id)
    .forEach((d) => (dec[d.company_id] = d));
  const ceoName = {};
  db.prepare("SELECT company_id, username FROM users WHERE role='ceo' AND game_id=?").all(g.id).forEach((u) => (ceoName[u.company_id] = u.username));
  const results = db
    .prepare('SELECT r.*, c.name AS company FROM results r JOIN companies c ON c.id=r.company_id WHERE c.game_id=? ORDER BY r.year, r.pos')
    .all(g.id)
    .map((x) => ({ ...x, breakdown: x.breakdown ? JSON.parse(x.breakdown) : null }));
  const events = db.prepare('SELECT * FROM events WHERE game_id=? ORDER BY year, id').all(g.id).map((e) => ({ ...e, effects: JSON.parse(e.effects || '{}') }));
  const logins = db
    .prepare('SELECT l.username, l.ip, l.at, l.ok FROM logins l WHERE l.username IN (SELECT username FROM users WHERE game_id=?) ORDER BY l.id DESC LIMIT 60')
    .all(g.id);
  const medals = db.prepare('SELECT m.*, c.name AS company FROM medals m JOIN companies c ON c.id=m.company_id WHERE m.game_id=? ORDER BY m.year DESC, m.id DESC').all(g.id);
  const macros = db.prepare('SELECT * FROM macros WHERE game_id=? ORDER BY year').all(g.id);
  const proposals = db
    .prepare("SELECT p.*, c.name AS company FROM proposals p JOIN companies c ON c.id=p.company_id WHERE p.game_id=? AND p.status='pending' ORDER BY p.id")
    .all(g.id);
  return {
    game: g,
    serverNow: now(),
    companies: companies.map((c) => ({ ...c, decision: dec[c.id] || null, online: hub.isOnline(c.id), ceoUsername: ceoName[c.id] || null })),
    results,
    events,
    logins,
    medals,
    macros,
    proposals,
    posts: POSTS,
    announcements: db.prepare('SELECT a.*, c.name AS company FROM announcements a LEFT JOIN companies c ON c.id=a.company_id WHERE a.game_id=? ORDER BY a.id DESC LIMIT 40').all(g.id),
    settlements: db.prepare('SELECT s.*, c.name AS company FROM settlements s JOIN companies c ON c.id=s.company_id WHERE s.game_id=? ORDER BY s.final_net DESC').all(g.id),
    dossierStats: db
      .prepare("SELECT company_id, SUM(status='answered') AS answered, SUM(status='open') AS open FROM dossiers WHERE game_id=? AND year=? GROUP BY company_id")
      .all(g.id, g.year),
  };
}

r.get(
  '/games/:id',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (g) res.json(gameDetail(g));
  })
);

const act = (name, fn) =>
  r.post(
    `/games/:id/${name}`,
    auth(['professor']),
    wrap((req, res) => {
      const g = own(req, res);
      if (!g) return;
      const err = fn(g, req.body || {});
      if (err) return res.status(400).json({ error: err });
      hub.notify(game.get(g.id));
      res.json({ ok: true });
    })
  );

act('start', (g, b) => {
  if (g.status !== 'draft') return 'La partie a déjà commencé';
  game.openYear(g, 1, String(b.briefing || g.briefing || ''));
});
act('pause', (g) => {
  if (g.status !== 'running') return 'Aucune année en cours';
  db.prepare("UPDATE games SET status='paused', remaining_ms=?, ends_at=NULL WHERE id=?").run(Math.max(0, g.ends_at - now()), g.id);
});
act('resume', (g) => {
  if (g.status !== 'paused') return 'La partie n’est pas en pause';
  db.prepare("UPDATE games SET status='running', ends_at=?, remaining_ms=NULL WHERE id=?").run(now() + g.remaining_ms, g.id);
});
act('extend', (g, b) => {
  const s = clamp(Math.round(num(b.seconds, 60)), -600, 3600) * 1000;
  if (g.status === 'running') db.prepare('UPDATE games SET ends_at=? WHERE id=?').run(Math.max(now() + 1000, g.ends_at + s), g.id);
  else if (g.status === 'paused') db.prepare('UPDATE games SET remaining_ms=? WHERE id=?').run(Math.max(1000, g.remaining_ms + s), g.id);
  else return 'Aucune année en cours';
});
act('close-year', (g) => {
  if (g.status !== 'running' && g.status !== 'paused') return 'Aucune année à clôturer';
  game.closeYear(g.id);
});
act('next-year', (g, b) => {
  if (g.status !== 'between') return 'Clôture d’abord l’année en cours';
  game.openYear(g, g.year + 1, String(b.briefing || ''));
});
act('finish', (g) => {
  game.finishGame(g.id);
});
act('briefing', (g, b) => {
  db.prepare('UPDATE games SET briefing=? WHERE id=?').run(String(b.briefing || ''), g.id);
});
act('settings', (g, b) => {
  if (b.help !== undefined) db.prepare('UPDATE games SET help=? WHERE id=?').run(b.help ? 1 : 0, g.id);
  if (b.notes !== undefined) db.prepare('UPDATE games SET notes=? WHERE id=?').run(String(b.notes).slice(0, 2000), g.id);
  if (b.years !== undefined) db.prepare('UPDATE games SET years=? WHERE id=?').run(clamp(Math.round(num(b.years, g.years)), Math.max(1, g.year), 30), g.id);
  if (b.dossier_load !== undefined) db.prepare('UPDATE games SET dossier_load=? WHERE id=?').run(clamp(Math.round(num(b.dossier_load, 3)), 0, 20), g.id);
  if (b.vacant_policy !== undefined) db.prepare('UPDATE games SET vacant_policy=? WHERE id=?').run(b.vacant_policy === 'auto' ? 'auto' : 'cumul', g.id);
  if (b.hide_end !== undefined) db.prepare('UPDATE games SET hide_end=? WHERE id=?').run(b.hide_end ? 1 : 0, g.id);
  if (b.board_on !== undefined) db.prepare('UPDATE games SET board_on=? WHERE id=?').run(b.board_on ? 1 : 0, g.id);
  if (b.board_growth !== undefined) db.prepare('UPDATE games SET board_growth=? WHERE id=?').run(clamp(num(b.board_growth, 3) / 100, -0.5, 1), g.id);
  if (b.level !== undefined) {
    if (g.status !== 'draft') return 'Le niveau ne se change qu’avant le début de la partie';
    db.prepare('UPDATE games SET level=? WHERE id=?').run(b.level === 'decouverte' ? 'decouverte' : 'complet', g.id);
  }
});
act('block', (g, b) => {
  const c = db.prepare('SELECT * FROM companies WHERE id=? AND game_id=?').get(Number(b.companyId), g.id);
  if (!c) return 'Entreprise introuvable';
  db.prepare('UPDATE companies SET blocked=? WHERE id=?').run(b.blocked ? 1 : 0, c.id);
});
act('block-all', (g, b) => {
  db.prepare('UPDATE companies SET blocked=? WHERE game_id=?').run(b.blocked ? 1 : 0, g.id);
});

r.put(
  '/games/:id/macro',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const b = req.body || {};
    const from = clamp(Math.round(num(b.fromYear, Math.max(1, g.year))), 1, g.years);
    const to = clamp(Math.round(num(b.toYear, from)), from, g.years);
    const m = {
      interest_add: clamp(num(b.interest_add, 0), -0.05, 0.2),
      tax_rate: clamp(num(b.tax_rate, 0.25), 0, 0.6),
      demand_mult: clamp(num(b.demand_mult, 1), 0.3, 1.7),
      cogs_mult: clamp(num(b.cogs_mult, 1), 0.5, 2),
      wage_mult: clamp(num(b.wage_mult, 1), 0.9, 1.3),
      loans_blocked: b.loans_blocked ? 1 : 0,
      note: String(b.note || '').slice(0, 200),
    };
    for (let y = from; y <= to; y++) {
      db.prepare(
        `INSERT INTO macros(game_id,year,interest_add,tax_rate,demand_mult,cogs_mult,wage_mult,loans_blocked,note) VALUES(?,?,?,?,?,?,?,?,?)
         ON CONFLICT(game_id,year) DO UPDATE SET interest_add=excluded.interest_add, tax_rate=excluded.tax_rate, demand_mult=excluded.demand_mult,
         cogs_mult=excluded.cogs_mult, wage_mult=excluded.wage_mult, loans_blocked=excluded.loans_blocked, note=excluded.note`
      ).run(g.id, y, m.interest_add, m.tax_rate, m.demand_mult, m.cogs_mult, m.wage_mult, m.loans_blocked, m.note);
    }
    hub.notify(game.get(g.id));
    res.json({ ok: true });
  })
);

r.delete(
  '/games/:id/macro/:year',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    db.prepare('DELETE FROM macros WHERE game_id=? AND year=?').run(g.id, Number(req.params.year));
    res.json({ ok: true });
  })
);

r.post(
  '/games/:id/medals',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const b = req.body || {};
    const c = db.prepare('SELECT id FROM companies WHERE id=? AND game_id=?').get(Number(b.companyId), g.id);
    if (!c || !b.title) return res.status(400).json({ error: 'Entreprise et titre requis' });
    db.prepare('INSERT INTO medals(game_id,company_id,year,kind,title,tier,note,manual,created_at) VALUES(?,?,?,?,?,?,?,1,?)').run(
      g.id,
      c.id,
      clamp(Math.round(num(b.year, Math.max(1, g.year))), 1, g.years),
      'manuelle',
      String(b.title).slice(0, 80),
      TIERS.includes(b.tier) ? b.tier : 'special',
      String(b.note || '').slice(0, 200),
      now()
    );
    hub.notify(game.get(g.id));
    res.json({ ok: true });
  })
);

r.delete(
  '/games/:id/medals/:mid',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    db.prepare('DELETE FROM medals WHERE id=? AND game_id=?').run(Number(req.params.mid), g.id);
    hub.notify(game.get(g.id));
    res.json({ ok: true });
  })
);

r.get(
  '/games/:id/history',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const rows = db
      .prepare(
        `SELECT l.id, l.year, l.user_name, l.action, l.at, c.name AS company FROM decision_log l JOIN companies c ON c.id=l.company_id
         WHERE c.game_id=? ORDER BY l.id DESC LIMIT 200`
      )
      .all(g.id);
    res.json({ history: rows });
  })
);

r.get(
  '/games/:id/accounts',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const rows = db
      .prepare(
        `SELECT u.id, u.username, u.name, u.role, u.post, u.suspended, u.must_change, u.company_id, c.name AS company,
         (SELECT MAX(at) FROM logins l WHERE l.user_id=u.id AND l.ok=1) AS last_login
         FROM users u LEFT JOIN companies c ON c.id=u.company_id WHERE u.game_id=? ORDER BY u.company_id, u.id`
      )
      .all(g.id);
    res.json({ accounts: rows });
  })
);

r.post(
  '/games/:id/accounts',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const b = req.body || {};
    const c = db.prepare('SELECT * FROM companies WHERE id=? AND game_id=?').get(Number(b.companyId), g.id);
    if (!c || !b.name || String(b.name).trim().length < 2) return res.status(400).json({ error: 'Entreprise et nom requis' });
    const acc = createAccount({ username: slug(c.name) + slug(b.name).slice(0, 4), name: String(b.name).trim(), role: 'member', companyId: c.id, gameId: g.id, post: POSTS.includes(b.post) ? b.post : 'Autre' });
    res.json({ company: `${String(b.name).trim()} (${c.name})`, username: acc.username, password: acc.password });
  })
);

function ownAccount(req, res) {
  const u = db.prepare('SELECT * FROM users WHERE id=?').get(Number(req.params.uid));
  const g = u && u.game_id ? db.prepare('SELECT * FROM games WHERE id=?').get(u.game_id) : null;
  if (!u || u.role === 'professor' || !g || g.professor_id !== req.user.id) {
    res.status(404).json({ error: 'Compte introuvable' });
    return null;
  }
  return u;
}

r.put(
  '/accounts/:uid',
  auth(['professor']),
  wrap((req, res) => {
    const u = ownAccount(req, res);
    if (!u) return;
    db.prepare('UPDATE users SET suspended=?, tv=tv+1 WHERE id=?').run((req.body || {}).suspended ? 1 : 0, u.id);
    res.json({ ok: true });
  })
);

r.post(
  '/accounts/:uid/reset-password',
  auth(['professor']),
  wrap((req, res) => {
    const u = ownAccount(req, res);
    if (!u) return;
    const pw = randomPassword();
    db.prepare('UPDATE users SET hash=?, tv=tv+1, must_change=1, suspended=0 WHERE id=?').run(bcrypt.hashSync(pw, 8), u.id);
    res.json({ company: u.name, username: u.username, password: pw });
  })
);

r.post(
  '/accounts/:uid/revoke-sessions',
  auth(['professor']),
  wrap((req, res) => {
    const u = ownAccount(req, res);
    if (!u) return;
    db.prepare('UPDATE users SET tv=tv+1 WHERE id=?').run(u.id);
    res.json({ ok: true });
  })
);

r.delete(
  '/accounts/:uid',
  auth(['professor']),
  wrap((req, res) => {
    const u = ownAccount(req, res);
    if (!u) return;
    if (u.role === 'ceo') return res.status(400).json({ error: 'Un PDG ne se supprime pas : réinitialise ou suspends son compte' });
    db.prepare('DELETE FROM users WHERE id=?').run(u.id);
    res.json({ ok: true });
  })
);

r.post(
  '/proposals/:pid/approve',
  auth(['professor']),
  wrap((req, res) => {
    const p = db.prepare('SELECT * FROM proposals WHERE id=?').get(Number(req.params.pid));
    const g = p ? db.prepare('SELECT * FROM games WHERE id=?').get(p.game_id) : null;
    if (!p || !g || g.professor_id !== req.user.id || p.status !== 'pending') return res.status(404).json({ error: 'Demande introuvable' });
    const c = db.prepare('SELECT * FROM companies WHERE id=?').get(p.company_id);
    const acc = createAccount({ username: slug(c.name) + slug(p.name).slice(0, 4), name: p.name, role: 'member', companyId: c.id, gameId: g.id, post: p.post });
    db.prepare("UPDATE proposals SET status='approved' WHERE id=?").run(p.id);
    hub.notify(g);
    res.json({ company: `${p.name} (${c.name})`, username: acc.username, password: acc.password });
  })
);

r.post(
  '/proposals/:pid/reject',
  auth(['professor']),
  wrap((req, res) => {
    const p = db.prepare('SELECT * FROM proposals WHERE id=?').get(Number(req.params.pid));
    const g = p ? db.prepare('SELECT * FROM games WHERE id=?').get(p.game_id) : null;
    if (!p || !g || g.professor_id !== req.user.id) return res.status(404).json({ error: 'Demande introuvable' });
    db.prepare("UPDATE proposals SET status='rejected' WHERE id=?").run(p.id);
    hub.notify(g);
    res.json({ ok: true });
  })
);

r.post(
  '/games/:id/companies/:cid/reset-password',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const u = db.prepare("SELECT * FROM users WHERE role='ceo' AND company_id=?").get(Number(req.params.cid));
    if (!u || u.game_id !== g.id) return res.status(404).json({ error: 'PDG introuvable' });
    const pw = randomPassword();
    db.prepare('UPDATE users SET hash=?, tv=tv+1, must_change=1, suspended=0 WHERE id=?').run(bcrypt.hashSync(pw, 8), u.id);
    const c = db.prepare('SELECT name FROM companies WHERE id=?').get(u.company_id);
    res.json({ company: c.name, username: u.username, password: pw });
  })
);

r.put(
  '/games/:id/companies/:cid',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const c = db.prepare('SELECT * FROM companies WHERE id=? AND game_id=?').get(Number(req.params.cid), g.id);
    if (!c) return res.status(404).json({ error: 'Entreprise introuvable' });
    const b = req.body || {};
    db.prepare('UPDATE companies SET cash=?, debt=?, reputation=?, workforce=?, climate=?, capacity=?, bankrupt=? WHERE id=?').run(
      num(b.cash, c.cash),
      Math.max(0, num(b.debt, c.debt)),
      clamp(num(b.reputation, c.reputation), 0, 100),
      Math.max(5, Math.round(num(b.workforce, c.workforce))),
      clamp(num(b.climate, c.climate), 0, 100),
      Math.max(0, num(b.capacity, c.capacity)),
      b.bankrupt === undefined ? c.bankrupt : b.bankrupt ? 1 : 0,
      c.id
    );
    hub.notify(game.get(g.id));
    res.json({ ok: true });
  })
);

r.post(
  '/games/:id/events',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const b = req.body || {};
    if (!b.title) return res.status(400).json({ error: 'Titre requis' });
    let cid = null;
    if (b.companyId) {
      const c = db.prepare('SELECT id FROM companies WHERE id=? AND game_id=?').get(Number(b.companyId), g.id);
      if (!c) return res.status(400).json({ error: 'Entreprise introuvable' });
      cid = c.id;
    }
    const year = clamp(Math.round(num(b.year, Math.max(1, g.year))), 1, g.years);
    const x = b.effects || {};
    const effects = {
      marketMult: clamp(num(x.marketMult, 1), 0.1, 3),
      attractMult: clamp(num(x.attractMult, 1), 0.1, 3),
      costMult: clamp(num(x.costMult, 1), 0.1, 3),
      cashDelta: num(x.cashDelta, 0),
      repDelta: clamp(num(x.repDelta, 0), -100, 100),
      climateDelta: clamp(num(x.climateDelta, 0), -100, 100),
    };
    db.prepare('INSERT INTO events(game_id,company_id,year,type,title,description,effects,announced,created_at) VALUES(?,?,?,?,?,?,?,?,?)').run(
      g.id,
      cid,
      year,
      String(b.type || 'perso'),
      String(b.title).slice(0, 120),
      String(b.description || '').slice(0, 600),
      JSON.stringify(effects),
      b.announced === false ? 0 : 1,
      now()
    );
    hub.notify(game.get(g.id));
    res.json({ ok: true });
  })
);

r.delete(
  '/games/:id/events/:eid',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    db.prepare('DELETE FROM events WHERE id=? AND game_id=?').run(Number(req.params.eid), g.id);
    hub.notify(game.get(g.id));
    res.json({ ok: true });
  })
);

const player = auth(['ceo', 'member']);

function eventVisible(e, g) {
  if (e.announced) return e.year <= g.year;
  return e.year < g.year || (e.year === g.year && (g.status === 'between' || g.status === 'finished'));
}

function currentDecision(c, g) {
  let d = db.prepare('SELECT * FROM decisions WHERE company_id=? AND year=?').get(c.id, g.year);
  const submitted = !!(d && d.submitted);
  const updatedBy = d ? d.updated_by : null;
  if (!d && g.year > 1) d = db.prepare('SELECT * FROM decisions WHERE company_id=? AND year=?').get(c.id, g.year - 1);
  const out = { ...engine.DEF };
  if (d) for (const k of game.DEC_COLS) if (d[k] !== null && d[k] !== undefined) out[k] = d[k];
  return { ...out, submitted, updatedBy };
}

const MOODS = ['serein', 'attentif', 'inquiet', 'très mécontent'];

function companyPayload(c, g, user) {
  const results = db
    .prepare('SELECT * FROM results WHERE company_id=? ORDER BY year')
    .all(c.id)
    .map((x) => ({ ...x, breakdown: g.help && x.breakdown ? JSON.parse(x.breakdown) : undefined }));
  const events = db
    .prepare('SELECT * FROM events WHERE game_id=? AND (company_id IS NULL OR company_id=?) ORDER BY year, id')
    .all(g.id, c.id)
    .filter((e) => eventVisible(e, g))
    .map((e) => ({ id: e.id, year: e.year, title: e.title, description: e.description, scope: e.company_id ? 'entreprise' : 'marché' }));
  const maxYear = db.prepare('SELECT MAX(r.year) AS y FROM results r JOIN companies c2 ON c2.id=r.company_id WHERE c2.game_id=?').get(g.id).y;
  const standings = maxYear
    ? db
        .prepare('SELECT c2.id, c2.name, c2.color, c2.bot, r.share, r.pos FROM results r JOIN companies c2 ON c2.id=r.company_id WHERE c2.game_id=? AND r.year=? ORDER BY r.pos')
        .all(g.id, maxYear)
        .map((s) => ({ ...s, me: s.id === c.id }))
    : [];
  const members = db
    .prepare('SELECT id, username, name, post, role, observer FROM users WHERE company_id=? ORDER BY id')
    .all(c.id)
    .map((u) => ({ id: u.id, name: u.name, post: u.post, role: u.role, observer: !!u.observer }));
  const medals = db
    .prepare('SELECT m.id, m.year, m.title, m.tier, m.note, m.company_id, c2.name AS company FROM medals m JOIN companies c2 ON c2.id=m.company_id WHERE m.game_id=? ORDER BY m.year DESC, m.id DESC')
    .all(g.id);
  const proposals = db.prepare('SELECT id, name, post, status FROM proposals WHERE company_id=? ORDER BY id DESC LIMIT 20').all(c.id);
  const dossiers = db
    .prepare('SELECT id, post, kind, title, body, options, status, choice, answered_by FROM dossiers WHERE company_id=? AND year=? ORDER BY id')
    .all(c.id, g.year)
    .map((d) => ({ id: d.id, post: d.post, kind: d.kind, title: d.title, body: d.body, options: JSON.parse(d.options).map((o) => o.l), status: d.status, choice: d.choice, answeredBy: d.answered_by }));
  const staff = db
    .prepare("SELECT id, name, post, salary, loyalty FROM staff WHERE company_id=? AND status='active' ORDER BY id")
    .all(c.id)
    .map((s) => {
      const rr = extras.rng(extras.hash(`mood:${g.id}:${g.year}:${s.id}`))();
      const m = s.loyalty + (rr - 0.5) * 40;
      return { id: s.id, name: s.name, post: s.post, salary: s.salary, mood: m > 70 ? MOODS[0] : m > 55 ? MOODS[1] : m > 40 ? MOODS[2] : MOODS[3] };
    });
  const lastNet = db.prepare('SELECT net FROM results WHERE company_id=? ORDER BY year DESC LIMIT 1').get(c.id);
  const baseNet = lastNet && lastNet.net !== null ? lastNet.net : c.start_net;
  const board = {
    on: !!g.board_on && !c.bot,
    growth: g.board_growth,
    target: baseNet > 0 ? baseNet * (1 + g.board_growth) : baseNet,
    strikes: c.strikes,
    alert: !!c.board_alert,
  };
  const announcements = db
    .prepare('SELECT id, text, at FROM announcements WHERE game_id=? AND (company_id IS NULL OR company_id=?) ORDER BY id DESC LIMIT 15')
    .all(g.id, c.id);
  const holdings = db
    .prepare('SELECT h.issuer, h.shares, c2.name AS issuerName FROM holdings h JOIN companies c2 ON c2.id=h.issuer WHERE h.holder=? AND h.shares>0')
    .all(c.id);
  return {
    serverNow: now(),
    user: pub(user),
    observer: !!user.observer,
    company: {
      id: c.id,
      name: c.name,
      color: c.color,
      cash: c.cash,
      debt: c.debt,
      reputation: c.reputation,
      share: c.share,
      workforce: c.workforce,
      climate: c.climate,
      capacity: c.capacity,
      blocked: !!c.blocked,
      bankrupt: !!c.bankrupt,
      strategy: c.declared_strategy,
    },
    game: {
      id: g.id,
      name: g.name,
      theme: g.theme,
      status: g.status,
      year: g.year,
      years: g.hide_end && g.status !== 'finished' ? null : g.years,
      endsAt: g.ends_at,
      remainingMs: g.remaining_ms,
      briefing: g.briefing,
      level: g.level,
      help: !!g.help,
      notes: g.help ? g.notes : '',
    },
    decision: currentDecision(c, g),
    limits: engine.LIMITS,
    results,
    events,
    standings,
    members,
    medals,
    proposals,
    posts: POSTS,
    dossiers,
    staff,
    board,
    announcements,
    holdings,
  };
}

r.get(
  '/company',
  player,
  wrap((req, res) => {
    const c = db.prepare('SELECT * FROM companies WHERE id=?').get(req.user.company_id);
    res.json(companyPayload(c, game.get(c.game_id), req.user));
  })
);

r.get(
  '/games/:id/view-as/:cid',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const c = db.prepare('SELECT * FROM companies WHERE id=? AND game_id=?').get(Number(req.params.cid), g.id);
    if (!c) return res.status(404).json({ error: 'Entreprise introuvable' });
    const ceo = db.prepare("SELECT * FROM users WHERE role='ceo' AND company_id=?").get(c.id) || req.user;
    res.json({ ...companyPayload(c, g, ceo), viewAs: true });
  })
);

function canDecide(c, g) {
  if (c.bankrupt) return 'Ton entreprise est en faillite';
  if (g.status !== 'running' || !g.ends_at || g.ends_at <= now()) return 'Les décisions sont fermées';
  if (c.blocked) return 'Ton entreprise est bloquée par le professeur';
  const d = db.prepare('SELECT submitted FROM decisions WHERE company_id=? AND year=?').get(c.id, g.year);
  if (d && d.submitted) return 'Les décisions ont déjà été envoyées';
  return null;
}

function parseDecision(b, cur, level) {
  const d = {};
  for (const k of Object.keys(engine.DEF)) d[k] = cur[k];
  for (const k of Object.keys(engine.LIMITS)) {
    if (b[k] !== undefined) {
      const [lo, hi] = engine.LIMITS[k];
      d[k] = clamp(num(b[k], cur[k]), lo, hi);
    }
  }
  d.hiring = Math.round(d.hiring);
  if (STRATEGIES.includes(b.strategy)) d.strategy = b.strategy;
  if (PRIORITIES.includes(b.priority)) d.priority = b.priority;
  if (level === 'decouverte') for (const k of Object.keys(engine.DEF)) if (!engine.BASE_KEYS.includes(k)) d[k] = engine.DEF[k];
  return d;
}

function saveDecision(c, g, d, user, submitted) {
  const cols = game.DEC_COLS;
  db.prepare(
    `INSERT INTO decisions(company_id,year,${cols.join(',')},submitted,updated_by,updated_at)
     VALUES(?,?,${cols.map(() => '?').join(',')},?,?,?)
     ON CONFLICT(company_id,year) DO UPDATE SET ${cols.map((k) => `${k}=excluded.${k}`).join(', ')},
       submitted=excluded.submitted, updated_by=excluded.updated_by, updated_at=excluded.updated_at`
  ).run(c.id, g.year, ...cols.map((k) => d[k]), submitted ? 1 : 0, user.name || user.username, now());
  db.prepare('INSERT INTO decision_log(company_id,year,user_name,action,snapshot,at) VALUES(?,?,?,?,?,?)').run(
    c.id,
    g.year,
    user.name || user.username,
    submitted ? 'envoi' : 'brouillon',
    JSON.stringify(d),
    now()
  );
}

r.put(
  '/company/decision',
  player,
  wrap((req, res) => {
    const c = db.prepare('SELECT * FROM companies WHERE id=?').get(req.user.company_id);
    const g = game.get(c.game_id);
    const err = canDecide(c, g);
    if (err) return res.status(400).json({ error: err });
    if (req.user.observer) return res.status(403).json({ error: 'Tu es en observation, sans pouvoir de décision' });
    saveDecision(c, g, parseDecision(req.body || {}, currentDecision(c, g), g.level), req.user, false);
    hub.notify(g);
    res.json({ ok: true });
  })
);

r.post(
  '/company/decision/submit',
  auth(['ceo']),
  wrap((req, res) => {
    const c = db.prepare('SELECT * FROM companies WHERE id=?').get(req.user.company_id);
    const g = game.get(c.game_id);
    const err = canDecide(c, g);
    if (err) return res.status(400).json({ error: err });
    saveDecision(c, g, parseDecision(req.body || {}, currentDecision(c, g), g.level), req.user, true);
    hub.notify(g);
    res.json({ ok: true });
  })
);

r.post(
  '/company/proposals',
  auth(['ceo']),
  wrap((req, res) => {
    const { name, post } = req.body || {};
    if (!name || String(name).trim().length < 2) return res.status(400).json({ error: 'Nom requis' });
    const c = db.prepare('SELECT * FROM companies WHERE id=?').get(req.user.company_id);
    const pending = db.prepare("SELECT COUNT(*) AS n FROM proposals WHERE company_id=? AND status='pending'").get(c.id).n;
    if (pending >= 20) return res.status(400).json({ error: 'Trop de demandes en attente' });
    db.prepare('INSERT INTO proposals(game_id,company_id,name,post,by_name,status,created_at) VALUES(?,?,?,?,?,?,?)').run(
      c.game_id,
      c.id,
      String(name).trim().slice(0, 60),
      POSTS.includes(post) ? post : 'Autre',
      req.user.name,
      'pending',
      now()
    );
    hub.notify(game.get(c.game_id));
    res.json({ ok: true });
  })
);

r.post(
  '/download-token',
  auth(),
  wrap((req, res) => {
    const b = req.body || {};
    if (!FORMATS.includes(b.format)) return res.status(400).json({ error: 'Format inconnu' });
    let gid;
    let cid = null;
    let isPlayer = false;
    if (req.user.role === 'professor') {
      const g = db.prepare('SELECT * FROM games WHERE id=? AND professor_id=?').get(Number(b.gameId), req.user.id);
      if (!g) return res.status(404).json({ error: 'Partie introuvable' });
      gid = g.id;
      if (b.companyId) {
        const c = db.prepare('SELECT id FROM companies WHERE id=? AND game_id=?').get(Number(b.companyId), g.id);
        if (!c) return res.status(404).json({ error: 'Entreprise introuvable' });
        cid = c.id;
      }
    } else {
      const c = db.prepare('SELECT * FROM companies WHERE id=?').get(req.user.company_id);
      gid = c.game_id;
      cid = c.id;
      isPlayer = true;
    }
    const token = signShort({ f: b.format, g: gid, c: cid, col: b.color === false ? 0 : 1, p: isPlayer ? 1 : 0 }, 120);
    res.json({ url: `/api/dl/${token}` });
  })
);

r.get(
  '/dl/:token',
  wrap(async (req, res) => {
    const p = verifyShort(req.params.token);
    if (!p) return res.status(401).json({ error: 'Lien expiré, recommence le téléchargement' });
    const data = reports.collect(p.g, { companyId: p.c || undefined, forPlayer: !!p.p });
    try {
      const out = await reports.build(p.f, data, { color: !!p.col });
      res.setHeader('Content-Type', out.mime);
      res.setHeader('Content-Disposition', `attachment; filename="${out.filename}"`);
      res.send(out.buffer);
    } catch (e) {
      if (e.code === 'NOLATEX') return res.status(501).json({ error: e.message });
      if (e.code === 'LATEXFAIL') return res.status(500).json({ error: e.message, log: e.log });
      throw e;
    }
  })
);

module.exports = r;
