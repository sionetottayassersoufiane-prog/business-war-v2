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

const sign = (u) => jwt.sign({ id: u.id, tv: u.tv }, SECRET, { expiresIn: '30d' });

function verifyToken(token) {
  try {
    const p = jwt.verify(token, SECRET);
    const u = db.prepare('SELECT * FROM users WHERE id=?').get(p.id);
    if (!u || u.tv !== p.tv || u.suspended) return null;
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

module.exports = { sign, verifyToken, auth, limiter, signShort, verifyShort };
