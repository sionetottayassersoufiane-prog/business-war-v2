const express = require('express');
const db = require('./db');
const { auth } = require('./auth');
const { clamp, num } = require('./util');
const game = require('./game');
const hub = require('./hub');
const extras = require('./extras');

const r = express.Router();
const now = () => Date.now();
const wrap = (fn) => async (req, res) => {
  try {
    await fn(req, res);
  } catch (e) {
    console.error(e);
    if (!res.headersSent) res.status(500).json({ error: 'Erreur serveur' });
  }
};
const player = auth(['ceo', 'member']);
const ceo = auth(['ceo']);
const STRATEGIES = ['cout', 'diff', 'niche', 'croissance', 'alliances'];
const PARTNER_TYPES = ['distribution', 'coproduction', 'achats', 'marketing', 'exclusivite', 'entente_prix'];
const FX_KEYS = ['cash', 'rep', 'climate', 'attract', 'cost', 'staff'];

const myCompany = (req) => db.prepare('SELECT * FROM companies WHERE id=?').get(req.user.company_id);
const open = (g) => g.status === 'running' && g.ends_at && g.ends_at > now();
const live = (g) => ['running', 'paused', 'between'].includes(g.status);
const cleanFx = (o) => {
  const out = {};
  for (const k of FX_KEYS) if (o && o[k] !== undefined && Number.isFinite(Number(o[k]))) out[k] = Number(o[k]);
  return out;
};

function own(req, res) {
  const g = db.prepare('SELECT * FROM games WHERE id=?').get(Number(req.params.id));
  if (!g || g.professor_id !== req.user.id) {
    res.status(404).json({ error: 'Partie introuvable' });
    return null;
  }
  return g;
}

r.post(
  '/company/dossiers/:id/answer',
  player,
  wrap((req, res) => {
    const c = myCompany(req);
    const g = game.get(c.game_id);
    const d = db.prepare('SELECT * FROM dossiers WHERE id=? AND company_id=?').get(Number(req.params.id), c.id);
    if (!d || d.year !== g.year) return res.status(404).json({ error: 'Dossier introuvable' });
    if (!open(g) || c.blocked || c.bankrupt) return res.status(400).json({ error: 'Les décisions sont fermées' });
    if (req.user.observer) return res.status(403).json({ error: 'Tu es en observation, sans pouvoir de décision' });
    if (d.status !== 'open') return res.status(400).json({ error: 'Ce dossier est déjà traité' });
    if (req.user.role !== 'ceo' && req.user.post !== d.post) return res.status(403).json({ error: 'Ce dossier relève d’un autre poste' });
    const opts = JSON.parse(d.options);
    const choice = Number((req.body || {}).choice);
    if (!Number.isInteger(choice) || choice < 0 || choice >= opts.length) return res.status(400).json({ error: 'Choix invalide' });
    db.prepare("UPDATE dossiers SET status='answered', choice=?, answered_by=?, answered_at=? WHERE id=?").run(choice, req.user.name || req.user.username, now(), d.id);
    hub.notify(g);
    res.json({ ok: true });
  })
);

r.get(
  '/company/market',
  player,
  wrap((req, res) => {
    const c = myCompany(req);
    const g = game.get(c.game_id);
    const comps = db.prepare('SELECT * FROM companies WHERE game_id=? ORDER BY id').all(g.id);
    const hold = db.prepare('SELECT * FROM holdings WHERE shares>0 AND issuer IN (SELECT id FROM companies WHERE game_id=?)').all(g.id);
    const price = (x) => {
      const rr = db.prepare('SELECT net FROM results WHERE company_id=? ORDER BY year DESC LIMIT 1').get(x.id);
      return Math.max(1, Math.round(((rr && rr.net !== null ? rr.net : x.start_net) / 1000) / 10) * 10);
    };
    res.json({
      cash: c.cash,
      companies: comps
        .filter((x) => x.id !== c.id)
        .map((x) => {
          const others = hold.filter((h) => h.issuer === x.id).reduce((s, h) => s + h.shares, 0);
          const mine = hold.find((h) => h.issuer === x.id && h.holder === c.id);
          return {
            id: x.id,
            name: x.name,
            color: x.color,
            bot: x.bot,
            bankrupt: !!x.bankrupt,
            sharePrice: price(x),
            availableShares: 1000 - others,
            myShares: mine ? mine.shares : 0,
            staff: db
              .prepare("SELECT id, name, post, salary FROM staff WHERE company_id=? AND status='active'")
              .all(x.id)
              .map((s) => ({ id: s.id, name: s.name, post: s.post, salary: Math.round(s.salary / 5000) * 5000 })),
          };
        }),
    });
  })
);

function dealView(d, myId, names) {
  const p = JSON.parse(d.params);
  return { id: d.id, kind: d.kind, status: d.status, params: p, a: d.a_company, b: d.b_company, aName: names[d.a_company], bName: names[d.b_company], incoming: d.b_company === myId && d.status === 'pending', mine: d.a_company === myId, year: d.year };
}

r.get(
  '/company/deals',
  player,
  wrap((req, res) => {
    const c = myCompany(req);
    const names = {};
    db.prepare('SELECT id, name FROM companies WHERE game_id=?').all(c.game_id).forEach((x) => (names[x.id] = x.name));
    const rows = db.prepare('SELECT * FROM deals WHERE game_id=? AND (a_company=? OR b_company=?) ORDER BY id DESC LIMIT 60').all(c.game_id, c.id, c.id);
    res.json({ deals: rows.map((d) => dealView(d, c.id, names)) });
  })
);

r.post(
  '/company/deals',
  ceo,
  wrap((req, res) => {
    const c = myCompany(req);
    const g = game.get(c.game_id);
    if (!live(g)) return res.status(400).json({ error: 'La partie n’est pas en cours' });
    if (req.user.observer || c.bankrupt) return res.status(403).json({ error: 'Action impossible' });
    const b = req.body || {};
    const other = db.prepare('SELECT * FROM companies WHERE id=? AND game_id=?').get(Number(b.counterId), g.id);
    if (!other || other.id === c.id || other.bankrupt) return res.status(400).json({ error: 'Entreprise invalide' });
    let params;
    if (b.kind === 'shares') {
      const shares = clamp(Math.round(num(b.shares, 0)), 1, 1000);
      const price = Math.max(1, num(b.price, 0));
      const buy = b.mode !== 'issue';
      params = { issuer: buy ? other.id : c.id, buyer: buy ? c.id : other.id, shares, price };
    } else if (b.kind === 'loan') {
      const amount = Math.max(1000, num(b.amount, 0));
      const lend = b.mode !== 'borrow';
      params = { lender: lend ? c.id : other.id, borrower: lend ? other.id : c.id, amount, principal: amount, rate: clamp(num(b.rate, 8), 0, 40) };
    } else if (b.kind === 'partner') {
      if (!PARTNER_TYPES.includes(b.type)) return res.status(400).json({ error: 'Type de partenariat inconnu' });
      params = { type: b.type, years: clamp(Math.round(num(b.years, 2)), 1, 6), fee: Math.max(0, num(b.fee, 0)), penalty: Math.max(0, num(b.penalty, 0)) };
    } else return res.status(400).json({ error: 'Type d’accord inconnu' });
    db.prepare('INSERT INTO deals(game_id,kind,a_company,b_company,params,status,year,created_at) VALUES(?,?,?,?,?,?,?,?)').run(g.id, b.kind, c.id, other.id, JSON.stringify(params), 'pending', g.year, now());
    hub.notify(g);
    res.json({ ok: true });
  })
);

function loadDeal(req, res, role) {
  const c = myCompany(req);
  const d = db.prepare('SELECT * FROM deals WHERE id=? AND game_id=?').get(Number(req.params.id), c.game_id);
  if (!d) {
    res.status(404).json({ error: 'Accord introuvable' });
    return null;
  }
  if (role === 'b' && d.b_company !== c.id) {
    res.status(403).json({ error: 'Seule l’autre entreprise peut répondre' });
    return null;
  }
  if (role === 'a' && d.a_company !== c.id) {
    res.status(403).json({ error: 'Seule l’entreprise à l’origine peut annuler' });
    return null;
  }
  if (role === 'any' && d.a_company !== c.id && d.b_company !== c.id) {
    res.status(403).json({ error: 'Accord étranger à ton entreprise' });
    return null;
  }
  return { c, d, g: game.get(c.game_id), p: JSON.parse(d.params) };
}

r.post(
  '/company/deals/:id/accept',
  ceo,
  wrap((req, res) => {
    const x = loadDeal(req, res, 'b');
    if (!x) return;
    const { c, d, g, p } = x;
    if (d.status !== 'pending' || !live(g)) return res.status(400).json({ error: 'Accord non disponible' });
    const cash = (id) => db.prepare('SELECT cash FROM companies WHERE id=?').get(id).cash;
    const move = (from, to, amt) => {
      db.prepare('UPDATE companies SET cash=cash-? WHERE id=?').run(amt, from);
      db.prepare('UPDATE companies SET cash=cash+? WHERE id=?').run(amt, to);
    };
    if (d.kind === 'shares') {
      const others = db.prepare('SELECT COALESCE(SUM(shares),0) AS n FROM holdings WHERE issuer=?').get(p.issuer).n;
      const total = p.shares * p.price;
      if (p.shares > 1000 - others) return res.status(400).json({ error: 'Pas assez d’actions disponibles' });
      if (cash(p.buyer) < total) return res.status(400).json({ error: 'L’acheteur n’a pas la trésorerie nécessaire' });
      move(p.buyer, p.issuer, total);
      db.prepare('INSERT INTO holdings(holder,issuer,shares) VALUES(?,?,?) ON CONFLICT(holder,issuer) DO UPDATE SET shares=shares+excluded.shares').run(p.buyer, p.issuer, p.shares);
      db.prepare("UPDATE deals SET status='done' WHERE id=?").run(d.id);
      extras.announce(g.id, null, `Transaction boursière : ${p.shares} actions de ${db.prepare('SELECT name FROM companies WHERE id=?').get(p.issuer).name} cédées à ${db.prepare('SELECT name FROM companies WHERE id=?').get(p.buyer).name}.`);
    } else if (d.kind === 'loan') {
      if (cash(p.lender) < p.amount) return res.status(400).json({ error: 'Le prêteur n’a pas la trésorerie nécessaire' });
      move(p.lender, p.borrower, p.amount);
      db.prepare("UPDATE deals SET status='active' WHERE id=?").run(d.id);
    } else {
      const start = g.status === 'between' ? g.year + 1 : g.year;
      p.start = start;
      p.end = start + p.years - 1;
      db.prepare("UPDATE deals SET status='active', params=? WHERE id=?").run(JSON.stringify(p), d.id);
    }
    hub.notify(g);
    res.json({ ok: true });
  })
);

r.post(
  '/company/deals/:id/refuse',
  ceo,
  wrap((req, res) => {
    const x = loadDeal(req, res, 'b');
    if (!x) return;
    if (x.d.status !== 'pending') return res.status(400).json({ error: 'Accord non disponible' });
    db.prepare("UPDATE deals SET status='refused' WHERE id=?").run(x.d.id);
    hub.notify(x.g);
    res.json({ ok: true });
  })
);

r.post(
  '/company/deals/:id/cancel',
  ceo,
  wrap((req, res) => {
    const x = loadDeal(req, res, 'a');
    if (!x) return;
    if (x.d.status !== 'pending') return res.status(400).json({ error: 'Accord non disponible' });
    db.prepare("UPDATE deals SET status='cancelled' WHERE id=?").run(x.d.id);
    hub.notify(x.g);
    res.json({ ok: true });
  })
);

r.post(
  '/company/deals/:id/counter',
  ceo,
  wrap((req, res) => {
    const x = loadDeal(req, res, 'b');
    if (!x) return;
    const { d, p, g, c } = x;
    if (d.status !== 'pending') return res.status(400).json({ error: 'Accord non disponible' });
    const b = req.body || {};
    const np = { ...p };
    if (d.kind === 'shares') {
      if (b.price !== undefined) np.price = Math.max(1, num(b.price, p.price));
      if (b.shares !== undefined) np.shares = clamp(Math.round(num(b.shares, p.shares)), 1, 1000);
    } else if (d.kind === 'loan') {
      if (b.rate !== undefined) np.rate = clamp(num(b.rate, p.rate), 0, 40);
      if (b.amount !== undefined) {
        np.amount = Math.max(1000, num(b.amount, p.amount));
        np.principal = np.amount;
      }
    } else {
      if (b.fee !== undefined) np.fee = Math.max(0, num(b.fee, p.fee));
      if (b.years !== undefined) np.years = clamp(Math.round(num(b.years, p.years)), 1, 6);
      if (b.penalty !== undefined) np.penalty = Math.max(0, num(b.penalty, p.penalty));
    }
    db.prepare("UPDATE deals SET status='countered' WHERE id=?").run(d.id);
    db.prepare('INSERT INTO deals(game_id,kind,a_company,b_company,params,status,year,created_at) VALUES(?,?,?,?,?,?,?,?)').run(g.id, d.kind, c.id, d.a_company, JSON.stringify(np), 'pending', g.year, now());
    hub.notify(g);
    res.json({ ok: true });
  })
);

r.post(
  '/company/deals/:id/terminate',
  ceo,
  wrap((req, res) => {
    const x = loadDeal(req, res, 'any');
    if (!x) return;
    const { c, d, p, g } = x;
    if (d.status !== 'active' || d.kind !== 'partner') return res.status(400).json({ error: 'Seuls les partenariats actifs peuvent être rompus' });
    const other = d.a_company === c.id ? d.b_company : d.a_company;
    const pay = Math.min(p.penalty || 0, Math.max(0, c.cash));
    db.prepare('UPDATE companies SET cash=cash-? WHERE id=?').run(pay, c.id);
    db.prepare('UPDATE companies SET cash=cash+? WHERE id=?').run(pay, other);
    db.prepare("UPDATE deals SET status='ended', ended_year=? WHERE id=?").run(g.year, d.id);
    hub.notify(g);
    res.json({ ok: true, penaltyPaid: pay });
  })
);

r.post(
  '/company/deals/:id/repay',
  ceo,
  wrap((req, res) => {
    const x = loadDeal(req, res, 'any');
    if (!x) return;
    const { c, d, p, g } = x;
    if (d.status !== 'active' || d.kind !== 'loan' || p.borrower !== c.id) return res.status(400).json({ error: 'Remboursement impossible' });
    const amt = Math.min(Math.max(0, num((req.body || {}).amount, 0)), p.principal, Math.max(0, c.cash));
    if (amt <= 0) return res.status(400).json({ error: 'Montant invalide ou trésorerie insuffisante' });
    db.prepare('UPDATE companies SET cash=cash-? WHERE id=?').run(amt, c.id);
    db.prepare('UPDATE companies SET cash=cash+? WHERE id=?').run(amt, p.lender);
    p.principal -= amt;
    db.prepare('UPDATE deals SET params=?, status=? WHERE id=?').run(JSON.stringify(p), p.principal <= 0.5 ? 'ended' : 'active', d.id);
    hub.notify(g);
    res.json({ ok: true });
  })
);

r.post(
  '/company/staff/:id/retain',
  player,
  wrap((req, res) => {
    const c = myCompany(req);
    const g = game.get(c.game_id);
    if (req.user.role !== 'ceo' && req.user.post !== 'Ressources humaines') return res.status(403).json({ error: 'Réservé au PDG et aux RH' });
    if (!open(g) || req.user.observer) return res.status(400).json({ error: 'Action impossible maintenant' });
    const s = db.prepare("SELECT * FROM staff WHERE id=? AND company_id=? AND status='active'").get(Number(req.params.id), c.id);
    if (!s) return res.status(404).json({ error: 'Cadre introuvable' });
    const raise = clamp(num((req.body || {}).raise, 10), 1, 30);
    const cost = (s.salary * raise) / 100;
    db.prepare('UPDATE staff SET salary=?, loyalty=? WHERE id=?').run(s.salary * (1 + raise / 100), clamp(s.loyalty + raise * 1.5, 0, 100), s.id);
    db.prepare('INSERT INTO pending_fx(company_id,year,effects,label) VALUES(?,?,?,?)').run(c.id, g.year, JSON.stringify({ cash: -cost }), `Augmentation de ${s.name}`);
    hub.notify(g);
    res.json({ ok: true });
  })
);

r.post(
  '/company/staff/poach',
  ceo,
  wrap((req, res) => {
    const c = myCompany(req);
    const g = game.get(c.game_id);
    if (!open(g) || req.user.observer) return res.status(400).json({ error: 'Action impossible maintenant' });
    const b = req.body || {};
    const s = db.prepare("SELECT s.*, c2.game_id AS gid, c2.name AS cname FROM staff s JOIN companies c2 ON c2.id=s.company_id WHERE s.id=? AND s.status='active'").get(Number(b.staffId));
    if (!s || s.gid !== g.id || s.company_id === c.id) return res.status(404).json({ error: 'Cadre introuvable' });
    const offer = Math.max(0, num(b.offer, 0));
    if (offer < s.salary * (1.1 + (s.loyalty - 50) / 200)) return res.json({ success: false, message: `${s.name} décline votre offre.` });
    db.prepare('UPDATE staff SET company_id=?, salary=?, loyalty=60 WHERE id=?').run(c.id, offer, s.id);
    const ins = db.prepare('INSERT INTO pending_fx(company_id,year,effects,label) VALUES(?,?,?,?)');
    ins.run(c.id, g.year, JSON.stringify({ cash: -offer * 0.5 }), `Prime d’embauche de ${s.name}`);
    ins.run(s.company_id, g.year, JSON.stringify({ attract: -2, climate: -2 }), `Départ de ${s.name}`);
    extras.announce(g.id, s.company_id, `${s.name} (${s.post}) a quitté l’entreprise pour une concurrente.`);
    extras.announce(g.id, c.id, `${s.name} (${s.post}) a rejoint l’entreprise.`);
    hub.notify(g);
    res.json({ success: true, message: `${s.name} rejoint votre entreprise.` });
  })
);

r.post(
  '/company/strategy',
  ceo,
  wrap((req, res) => {
    const v = (req.body || {}).value;
    if (!STRATEGIES.includes(v)) return res.status(400).json({ error: 'Stratégie inconnue' });
    db.prepare('UPDATE companies SET declared_strategy=? WHERE id=?').run(v, req.user.company_id);
    res.json({ ok: true });
  })
);

r.post(
  '/company/peer-evals',
  player,
  wrap((req, res) => {
    const c = myCompany(req);
    const ratings = (req.body || {}).ratings || {};
    const mates = db.prepare("SELECT id FROM users WHERE company_id=? AND id<>?").all(c.id, req.user.id).map((u) => u.id);
    for (const k of Object.keys(ratings)) {
      const to = Number(k);
      if (!mates.includes(to)) continue;
      db.prepare(
        'INSERT INTO peer_evals(game_id,from_user,to_user,score,at) VALUES(?,?,?,?,?) ON CONFLICT(from_user,to_user) DO UPDATE SET score=excluded.score, at=excluded.at'
      ).run(c.game_id, req.user.id, to, clamp(num(ratings[k], 0), 0, 5), now());
    }
    res.json({ ok: true });
  })
);

function swapCeo(companyId, oldId, newId, gid, reason) {
  db.prepare("UPDATE users SET role='member', post='Conseiller (ex-PDG)', observer=1, tv=tv+1 WHERE id=?").run(oldId);
  db.prepare("UPDATE users SET role='ceo', post='PDG', observer=0, tv=tv+1 WHERE id=?").run(newId);
  db.prepare('UPDATE companies SET strikes=0, board_alert=0 WHERE id=?').run(companyId);
  const n = db.prepare('SELECT name FROM users WHERE id=?').get(newId).name;
  extras.announce(gid, companyId, `${reason} ${n} devient PDG.`);
}

r.post(
  '/company/resign',
  ceo,
  wrap((req, res) => {
    const c = myCompany(req);
    const s = db.prepare("SELECT * FROM users WHERE id=? AND company_id=? AND role='member' AND observer=0").get(Number((req.body || {}).successorId), c.id);
    if (!s) return res.status(400).json({ error: 'Choisis un successeur parmi les membres actifs' });
    swapCeo(c.id, req.user.id, s.id, c.game_id, 'Le PDG démissionne.');
    hub.notify(game.get(c.game_id));
    res.json({ ok: true });
  })
);

r.post(
  '/company/members/:uid/dismiss',
  ceo,
  wrap((req, res) => {
    const c = myCompany(req);
    const u = db.prepare("SELECT * FROM users WHERE id=? AND company_id=? AND role='member' AND observer=0").get(Number(req.params.uid), c.id);
    if (!u) return res.status(404).json({ error: 'Membre introuvable' });
    db.prepare("UPDATE users SET post='Conseiller (sans pouvoir)', observer=1, tv=tv+1 WHERE id=?").run(u.id);
    extras.announce(c.game_id, c.id, `${u.name} est démis de ses fonctions (poste : ${u.post}).`);
    hub.notify(game.get(c.game_id));
    res.json({ ok: true });
  })
);

r.post(
  '/games/:id/announce',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const b = req.body || {};
    if (!b.text) return res.status(400).json({ error: 'Texte requis' });
    const cid = b.companyId ? Number(b.companyId) : null;
    if (cid && !db.prepare('SELECT 1 FROM companies WHERE id=? AND game_id=?').get(cid, g.id)) return res.status(400).json({ error: 'Entreprise introuvable' });
    extras.announce(g.id, cid, String(b.text).slice(0, 300));
    hub.notify(g);
    res.json({ ok: true });
  })
);

r.post(
  '/games/:id/dossiers',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const b = req.body || {};
    if (!b.title || !Array.isArray(b.options) || b.options.length < 2 || b.options.length > 5) return res.status(400).json({ error: 'Un titre et 2 à 5 options sont requis' });
    const year = g.status === 'draft' ? 1 : g.status === 'between' ? g.year + 1 : g.year;
    const targets = b.companyId
      ? db.prepare('SELECT * FROM companies WHERE id=? AND game_id=? AND bot IS NULL').all(Number(b.companyId), g.id)
      : db.prepare('SELECT * FROM companies WHERE game_id=? AND bankrupt=0 AND bot IS NULL').all(g.id);
    if (!targets.length) return res.status(400).json({ error: 'Aucune entreprise ciblée' });
    const options = b.options.map((o) => ({ l: String(o.l || '').slice(0, 120), now: cleanFx(o.now), next: cleanFx(o.next) }));
    const post = extras.POSTS_D.includes(b.post) ? b.post : 'PDG';
    for (const c of targets) {
      db.prepare('INSERT INTO dossiers(game_id,company_id,year,key,post,kind,title,body,options,ignore_fx,status) VALUES(?,?,?,?,?,?,?,?,?,?,?)').run(
        g.id,
        c.id,
        year,
        'custom' + now(),
        post,
        ['routine', 'urgent', 'strategique', 'piege'].includes(b.kind) ? b.kind : 'urgent',
        String(b.title).slice(0, 120),
        String(b.body || '').slice(0, 500),
        JSON.stringify(options),
        JSON.stringify(cleanFx(b.ignore)),
        'open'
      );
    }
    hub.notify(g);
    res.json({ ok: true, sent: targets.length });
  })
);

r.get(
  '/games/:id/grades',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (g) res.json(extras.grades(g));
  })
);

r.put(
  '/games/:id/grading',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const b = req.body || {};
    if (b.weights) {
      const w = {};
      for (const k of ['results', 'progression', 'social', 'regularity', 'strategy', 'board']) w[k] = clamp(num(b.weights[k], 0), 0, 100);
      db.prepare('UPDATE games SET weights=? WHERE id=?').run(JSON.stringify(w), g.id);
    }
    if (b.oral) {
      for (const k of Object.keys(b.oral)) {
        const u = db.prepare('SELECT id FROM users WHERE id=? AND game_id=?').get(Number(k), g.id);
        if (u) db.prepare('INSERT INTO grading(game_id,user_id,oral) VALUES(?,?,?) ON CONFLICT(game_id,user_id) DO UPDATE SET oral=excluded.oral').run(g.id, u.id, clamp(num(b.oral[k], 0), 0, 20));
      }
    }
    res.json({ ok: true });
  })
);

r.post(
  '/games/:id/companies/:cid/revoke-ceo',
  auth(['professor']),
  wrap((req, res) => {
    const g = own(req, res);
    if (!g) return;
    const c = db.prepare('SELECT * FROM companies WHERE id=? AND game_id=?').get(Number(req.params.cid), g.id);
    if (!c) return res.status(404).json({ error: 'Entreprise introuvable' });
    const old = db.prepare("SELECT * FROM users WHERE role='ceo' AND company_id=?").get(c.id);
    const nu = db.prepare("SELECT * FROM users WHERE id=? AND company_id=? AND role='member' AND observer=0").get(Number((req.body || {}).successorId), c.id);
    if (!old || !nu) return res.status(400).json({ error: 'Choisis un successeur parmi les membres actifs de l’entreprise (crée un accès dans Comptes si besoin)' });
    swapCeo(c.id, old.id, nu.id, g.id, 'Le conseil d’administration révoque le PDG.');
    hub.notify(g);
    res.json({ ok: true });
  })
);

module.exports = r;
