const jwt = require('jsonwebtoken');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const db = require('./db');

function loadSecret() {
  if (process.env.JWT_SECRET) return process.env.JWT_SECRET;
  const f = path.join(db.dataDir, 'jwt-secret.txt');
  if (fs.existsSync(f)) return fs.readFileSync(f, 'utf8').trim();
  const s = crypto.randomBytes(48).toString('hex');
  fs.writeFileSync(f, s);
  return s;
}
const SECRET = loadSecret();
const temporaryCode = (nonce) => crypto.createHmac('sha256', SECRET)
  .update('arena-company-access:' + nonce).digest('base64url').slice(0, 15);

const sign = (u) => jwt.sign({ id: u.id, tv: u.tv }, SECRET, { expiresIn: '30d' });
const signTeam = (student, account) => jwt.sign(
  { id: student.id, tv: student.tv, team: account.id, teamVersion: account.tv },
  SECRET, { expiresIn: '30d' }
);

function verifyToken(token) {
  try {
    const p = jwt.verify(token, SECRET);
    const u = db.prepare('SELECT * FROM users WHERE id=?').get(p.id);
    if (!u || u.tv !== p.tv || u.suspended) return null;
    if (p.team != null) {
      if (u.role !== 'student' || u.must_change) return null;
      const account = db.prepare(
        `SELECT a.* FROM student_games sg JOIN users a ON a.id=sg.account_id
         WHERE sg.student_id=? AND sg.account_id=? AND a.game_id=sg.game_id AND a.company_id=sg.company_id
         AND a.role IN ('ceo','member')`
      ).get(u.id, p.team);
      if (!account || account.suspended || account.tv !== p.teamVersion) return null;
      return { ...account, student_profile_id: u.id };
    }
    return u;
  } catch (e) {
    return null;
  }
}

function auth(roles) {
  return (req, res, next) => {
    const h = req.headers.authorization || '';
    const u = verifyToken(h.replace(/^Bearer /, ''));
    if (!u) return res.status(401).json({ error: 'Session expirée, reconnecte-toi' });
    if (roles && !roles.includes(u.role)) return res.status(403).json({ error: 'Accès refusé' });
    if (u.must_change && !['/auth/change-password', '/me'].includes(req.path))
      return res.status(403).json({ error: 'Choisis d’abord un nouveau mot de passe', code: 'MUST_CHANGE' });
    req.user = u;
    next();
  };
}

const fails = new Map();
const limiter = {
  blocked(key) {
    const f = fails.get(key);
    return !!f && f.n >= 5 && Date.now() - f.t < 600000;
  },
  fail(key) {
    const f = fails.get(key);
    if (!f || Date.now() - f.t > 600000) fails.set(key, { n: 1, t: Date.now() });
    else {
      f.n++;
      f.t = Date.now();
    }
  },
  ok(key) {
    fails.delete(key);
  },
};

const signShort = (payload, seconds) => jwt.sign(payload, SECRET, { expiresIn: seconds });
function verifyShort(token) {
  try {
    return jwt.verify(token, SECRET);
  } catch (e) {
    return null;
  }
}

module.exports = { sign, signTeam, verifyToken, auth, limiter, signShort, verifyShort, temporaryCode };
