const db = require('./db');
const { clamp } = require('./util');
const lib = require('./dossiers');
const engine = require('./engine');

const now = () => Date.now();
const POSTS_D = ['PDG', 'Ressources humaines', 'Marketing', 'Finance', 'Production', 'Informatique', 'Commercial'];
const FIRST = ['Awa', 'Fatim', 'Issouf', 'Boukary', 'Mariam', 'Salif', 'Adama', 'Rasmata', 'Moussa', 'Safiatou', 'Abdoul', 'Alimata'];
const LAST = ['Ouédraogo', 'Sawadogo', 'Kaboré', 'Traoré', 'Zongo', 'Compaoré', 'Ilboudo', 'Nikiéma', 'Sana', 'Konaté', 'Coulibaly', 'Ouattara'];
const STAFF_POSTS = ['Directeur commercial', 'Directeur financier', 'Directeur technique', 'Responsable qualité', 'Responsable RH', 'Chef de production'];

function hash(s) {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}
function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function announce(gid, companyId, text) {
  db.prepare('INSERT INTO announcements(game_id,company_id,text,at) VALUES(?,?,?,?)').run(gid, companyId || null, text, now());
}

const ev = (companyId, fx) => ({
  company_id: companyId,
  effects: {
    attractMult: 1 + (fx.attract || 0) / 100,
    costMult: 1 + (fx.cost || 0) / 100,
    cashDelta: fx.cash || 0,
    repDelta: fx.rep || 0,
    climateDelta: fx.climate || 0,
  },
});

function createStaff(companyId, seed) {
  const r = rng(hash('staff' + seed));
  for (let i = 0; i < STAFF_POSTS.length; i++) {
    db.prepare('INSERT INTO staff(company_id,name,post,salary,loyalty,ambition,status) VALUES(?,?,?,?,?,?,?)').run(
      companyId,
      `${FIRST[Math.floor(r() * FIRST.length)]} ${LAST[Math.floor(r() * LAST.length)]}`,
      STAFF_POSTS[i],
      Math.round((60 + r() * 60) * 1000),
      Math.round(55 + r() * 30),
      Math.round(20 + r() * 60),
      'active'
    );
  }
}

function scaleOf(g) {
  const n = db.prepare('SELECT COUNT(*) AS n FROM companies WHERE game_id=?').get(g.id).n;
  return g.market_base / Math.max(1, n) / 2000000;
}

function heldPosts(companyId) {
  return new Set(db.prepare("SELECT DISTINCT post FROM users WHERE company_id=? AND role='member' AND observer=0").all(companyId).map((r) => r.post));
}

function generateDossiers(g, year) {
  if (g.level !== 'complet' || !g.dossier_load) return;
  const comps = db.prepare('SELECT * FROM companies WHERE game_id=? AND bankrupt=0 AND bot IS NULL').all(g.id);
  const scale = scaleOf(g);
  const ins = db.prepare('INSERT INTO dossiers(game_id,company_id,year,key,post,kind,title,body,options,ignore_fx,status) VALUES(?,?,?,?,?,?,?,?,?,?,?)');
  for (const c of comps) {
    const held = heldPosts(c.id);
    const used = new Set(db.prepare("SELECT key FROM dossiers WHERE company_id=? AND key NOT LIKE 'custom%'").all(c.id).map((r) => r.key));
    for (const post of POSTS_D) {
      const pool = lib.byPost(post);
      const vacant = post !== 'PDG' && !held.has(post);
      for (let i = 0; i < g.dossier_load; i++) {
        const r = rng(hash(`${g.id}:${year}:${c.id}:${post}:${i}`));
        let cand = pool.filter((t) => !used.has(t.key));
        if (!cand.length) cand = pool;
        const t = cand[Math.floor(r() * cand.length)];
        used.add(t.key);
        const d = lib.instantiate(t, r, scale);
        let owner = post;
        let title = d.title;
        let status = 'open';
        if (vacant) {
          if (g.vacant_policy === 'auto') status = 'auto';
          else {
            owner = 'PDG';
            title = `[Poste vacant : ${post}] ${d.title}`;
          }
        }
        ins.run(g.id, c.id, year, t.key, owner, t.kind, title, d.body, JSON.stringify(d.options), JSON.stringify(d.ignore), status);
      }
    }
  }
}

function dossierFx(g) {
  const events = [];
  const staffDelta = {};
  const next = [];
  const add = (cid, fx) => {
    events.push(ev(cid, fx));
    if (fx.staff) staffDelta[cid] = (staffDelta[cid] || 0) + fx.staff;
  };
  for (const d of db.prepare('SELECT * FROM dossiers WHERE game_id=? AND year=?').all(g.id, g.year)) {
    if (d.status === 'answered') {
      const o = JSON.parse(d.options)[d.choice] || { now: {}, next: {} };
      add(d.company_id, o.now || {});
      if (o.next && Object.keys(o.next).length && g.year < g.years) next.push({ company_id: d.company_id, year: g.year + 1, effects: o.next, label: d.title });
    } else if (d.status === 'open' || d.status === 'auto') {
      add(d.company_id, JSON.parse(d.ignore_fx || '{}'));
    }
  }
  for (const p of db.prepare('SELECT * FROM pending_fx WHERE year=? AND company_id IN (SELECT id FROM companies WHERE game_id=?)').all(g.year, g.id)) {
    add(p.company_id, JSON.parse(p.effects));
  }
  return { events, staffDelta, next };
}

function staffEvents(g) {
  const out = [];
  for (const c of db.prepare('SELECT id FROM companies WHERE game_id=? AND bankrupt=0').all(g.id)) {
    const k = db.prepare("SELECT COUNT(*) AS n FROM staff WHERE company_id=? AND status='active'").get(c.id).n;
    if (k !== 6) out.push(ev(c.id, { attract: k - 6 }));
  }
  return out;
}

function staffYear(g, out) {
  const next = [];
  for (const o of out) {
    for (const s of db.prepare("SELECT * FROM staff WHERE company_id=? AND status='active'").all(o.id)) {
      const r = rng(hash(`staff:${g.id}:${g.year}:${s.id}`));
      const p = clamp(0.04 + (50 - o.climate) / 500 + (60 - s.loyalty) / 600 + s.ambition / 1500, 0.01, 0.5);
      if (r() < p) {
        db.prepare("UPDATE staff SET status='left' WHERE id=?").run(s.id);
        announce(g.id, o.id, `${s.name} (${s.post}) a démissionné.`);
        if (g.year < g.years) next.push({ company_id: o.id, year: g.year + 1, effects: { attract: -2, climate: -2, cost: 1 }, label: `Départ de ${s.name}` });
      } else {
        db.prepare('UPDATE staff SET loyalty=? WHERE id=?').run(clamp(s.loyalty + (o.climate - 50) / 25, 0, 100), s.id);
      }
    }
  }
  return next;
}

function dealYear(g) {
  const events = [];
  const ending = [];
  const rnd = rng(hash(`deal:${g.id}:${g.year}`));
  const deals = db.prepare("SELECT * FROM deals WHERE game_id=? AND status='active'").all(g.id).map((d) => ({ ...d, p: JSON.parse(d.params) }));
  for (const d of deals) {
    if (d.kind === 'loan') {
      const i = (d.p.principal * d.p.rate) / 100;
      events.push(ev(d.p.borrower, { cash: -i }));
      events.push(ev(d.p.lender, { cash: i }));
    } else if (d.kind === 'partner') {
      const a = d.a_company;
      const b = d.b_company;
      const both = (fx) => {
        events.push(ev(a, fx));
        events.push(ev(b, fx));
      };
      const t = d.p.type;
      if (t === 'distribution') both({ attract: 4 });
      if (t === 'coproduction') both({ cost: -3 });
      if (t === 'achats') both({ cost: -2 });
      if (t === 'marketing') both({ attract: 3, rep: 1 });
      if (t === 'exclusivite') events.push(ev(a, { attract: 7 }));
      if (t === 'entente_prix') both({ attract: 5 });
      if (d.p.fee) {
        events.push(ev(a, { cash: -d.p.fee }));
        events.push(ev(b, { cash: d.p.fee }));
      }
      if (t === 'entente_prix' && rnd() < 0.3) {
        for (const id of [a, b]) {
          const c = db.prepare('SELECT cash FROM companies WHERE id=?').get(id);
          events.push(ev(id, { cash: -Math.max(0, c.cash) * 0.1, rep: -8 }));
        }
        announce(g.id, null, 'Le régulateur a sanctionné une entente sur les prix entre deux entreprises.');
        ending.push(d.id);
      } else if (g.year >= d.p.end) {
        ending.push(d.id);
      }
    }
  }
  return { events, ending };
}

function payDividends(g, out) {
  const byId = {};
  out.forEach((o) => (byId[o.id] = o));
  const hs = db.prepare('SELECT * FROM holdings WHERE shares>0 AND issuer IN (SELECT id FROM companies WHERE game_id=?)').all(g.id);
  for (const h of hs) {
    const iss = byId[h.issuer];
    const hol = byId[h.holder];
    if (!iss || !hol || iss.profit <= 0) continue;
    const payout = h.shares >= 510 ? 0.6 : 0.3;
    const amt = (h.shares / 1000) * payout * iss.profit;
    iss.cash -= amt;
    iss.net -= amt;
    hol.cash += amt;
    hol.net += amt;
  }
}

function boardYear(g, out) {
  if (!g.board_on) return;
  for (const o of out) {
    const c = db.prepare('SELECT * FROM companies WHERE id=?').get(o.id);
    if (c.bot) continue;
    const prev = g.year > 1 ? db.prepare('SELECT net FROM results WHERE company_id=? AND year=?').get(o.id, g.year - 1) : null;
    const prevNet = prev && prev.net !== null ? prev.net : c.start_net;
    const met = prevNet > 0 ? o.net >= prevNet * (1 + g.board_growth) : o.net > prevNet;
    const strikes = met ? 0 : c.strikes + 1;
    db.prepare('UPDATE companies SET strikes=? WHERE id=?').run(strikes, o.id);
    if (!met) announce(g.id, o.id, `Le conseil d’administration constate que l’objectif de l’année ${g.year} n’est pas atteint (${strikes} échec${strikes > 1 ? 's' : ''} de suite).`);
    if (strikes >= 2 && !c.board_alert) {
      db.prepare('UPDATE companies SET board_alert=1 WHERE id=?').run(o.id);
      announce(g.id, o.id, 'Le conseil d’administration demande la révocation du PDG. Le professeur doit trancher.');
    }
  }
}

function botDecisions(g, companies, decisions) {
  const humans = companies.filter((c) => !c.bot && !c.bankrupt && decisions[c.id]);
  for (const c of companies.filter((x) => x.bot && !x.bankrupt)) {
    const r = rng(hash(`bot:${g.id}:${g.year}:${c.id}`));
    let d = { ...engine.DEF };
    if (c.bot === 'agressif') d = { ...d, price: 92, marketing: 350000, invest: 250000, distribution: 200000, capex: 200000, strategy: 'audacieux', priority: 'parts', loan: 200000 };
    else if (c.bot === 'prudent') d = { ...d, marketing: 150000, price: 102, training: 60000, repay: 100000 };
    else if (humans.length) {
      for (const k of Object.keys(engine.DEF)) {
        if (typeof d[k] === 'number') d[k] = humans.reduce((s, h) => s + (decisions[h.id][k] || 0), 0) / humans.length;
      }
    }
    for (const k of ['marketing', 'invest', 'distribution']) d[k] = Math.round(d[k] * (0.9 + 0.2 * r()));
    d.loan = c.bot === 'imitateur' ? 0 : d.loan;
    decisions[c.id] = d;
  }
}

function settle(g) {
  const comps = db.prepare('SELECT * FROM companies WHERE game_id=?').all(g.id);
  db.prepare('DELETE FROM settlements WHERE game_id=?').run(g.id);
  const loans = db.prepare("SELECT * FROM deals WHERE game_id=? AND kind='loan' AND status='active'").all(g.id).map((d) => ({ ...d, p: JSON.parse(d.params) }));
  const st = {};
  for (const c of comps) {
    const assets = 0.5 * c.capacity + 0.2 * c.brand + 8000 * c.quality;
    const owed = c.debt + Math.max(0, -c.cash);
    const avail = Math.max(0, c.cash);
    const paid = Math.min(owed, avail);
    let remaining = owed - paid;
    const sale = Math.min(0.6 * assets, remaining);
    remaining -= sale;
    st[c.id] = { cash: avail - paid, bankPaid: paid, assets: assets - sale / 0.6, assetsSold: sale / 0.6, bankrupt: remaining > 0.5 ? 1 : 0 };
  }
  for (const l of loans) {
    const b = st[l.p.borrower];
    const lend = st[l.p.lender];
    if (!b || !lend) continue;
    const pay = Math.min(l.p.principal, b.cash);
    b.cash -= pay;
    lend.cash += pay;
    db.prepare("UPDATE deals SET status='ended', ended_year=? WHERE id=?").run(g.year, l.id);
  }
  const equity = {};
  for (const c of comps) equity[c.id] = st[c.id].bankrupt ? 0 : st[c.id].cash + st[c.id].assets;
  const holdings = db.prepare('SELECT * FROM holdings WHERE shares>0 AND issuer IN (SELECT id FROM companies WHERE game_id=?)').all(g.id);
  for (const c of comps) {
    const others = holdings.filter((h) => h.issuer === c.id).reduce((s, h) => s + h.shares, 0);
    const founder = clamp((1000 - others) / 1000, 0, 1);
    const hv = holdings.filter((h) => h.holder === c.id).reduce((s, h) => s + (h.shares / 1000) * (equity[h.issuer] || 0), 0);
    const s = st[c.id];
    db.prepare('INSERT INTO settlements(company_id,game_id,cash,bank_paid,assets,assets_sold,holdings_value,founder_share,final_net,bankrupt) VALUES(?,?,?,?,?,?,?,?,?,?)').run(
      c.id,
      g.id,
      s.cash,
      s.bankPaid,
      s.assets,
      s.assetsSold,
      hv,
      founder,
      equity[c.id] * founder + hv,
      s.bankrupt
    );
  }
}

const WEIGHTS = { results: 40, progression: 20, social: 10, regularity: 10, strategy: 10, board: 10 };

function coherence(c, decisions) {
  const s = c.declared_strategy;
  if (!s || !decisions.length) return null;
  if (s === 'croissance') return db.prepare('SELECT COUNT(*) AS n FROM holdings WHERE holder=? AND shares>0').get(c.id).n > 0 ? 1 : 0;
  if (s === 'alliances') return db.prepare("SELECT COUNT(*) AS n FROM deals WHERE kind='partner' AND (a_company=? OR b_company=?) AND status IN ('active','ended')").get(c.id, c.id).n > 0 ? 1 : 0;
  const ok = decisions.filter((d) => (s === 'cout' ? d.price <= 95 : s === 'diff' ? d.invest >= 250000 && d.price >= 100 : d.marketing >= 250000 && d.distribution <= 100000));
  return ok.length / decisions.length;
}

function grades(g) {
  let w = { ...WEIGHTS };
  try {
    if (g.weights) w = { ...w, ...JSON.parse(g.weights) };
  } catch (e) {}
  const sumW = Object.values(w).reduce((a, b) => a + Number(b), 0) || 1;
  const comps = db.prepare('SELECT * FROM companies WHERE game_id=? AND bot IS NULL').all(g.id);
  const all = db.prepare('SELECT * FROM companies WHERE game_id=?').all(g.id);
  const settl = {};
  db.prepare('SELECT * FROM settlements WHERE game_id=?').all(g.id).forEach((s) => (settl[s.company_id] = s));
  const lastNet = {};
  for (const c of all) {
    const r = db.prepare('SELECT net FROM results WHERE company_id=? ORDER BY year DESC LIMIT 1').get(c.id);
    lastNet[c.id] = settl[c.id] ? settl[c.id].final_net : r ? r.net : c.start_net;
  }
  const ranking = [...all].sort((a, b) => lastNet[b.id] - lastNet[a.id]).map((c) => c.id);
  const out = [];
  for (const c of comps) {
    const res = db.prepare('SELECT * FROM results WHERE company_id=? ORDER BY year').all(c.id);
    const decs = db.prepare("SELECT * FROM decisions WHERE company_id=? AND year IN (SELECT year FROM results WHERE company_id=?)").all(c.id, c.id);
    const n = all.length;
    const pos = ranking.indexOf(c.id) + 1;
    const sResults = n > 1 ? (n - pos) / (n - 1) : 1;
    const sProg = clamp(((lastNet[c.id] - c.start_net) / Math.max(1, Math.abs(c.start_net)) + 0.5) / 1.5, 0, 1);
    const sSocial = res.length ? res.reduce((s, r) => s + r.climate, 0) / res.length / 100 : 0;
    const sReg = decs.length ? decs.filter((d) => d.updated_by !== 'auto').length / decs.length : 0;
    const coh = coherence(c, decs);
    const sStrat = coh === null ? 0.5 : coh;
    let met = 0;
    res.forEach((r, i) => {
      const prev = i === 0 ? c.start_net : res[i - 1].net;
      if (prev > 0 ? r.net >= prev * (1 + g.board_growth) : r.net > prev) met++;
    });
    const sBoard = res.length ? met / res.length : 0;
    const parts = { results: sResults, progression: sProg, social: sSocial, regularity: sReg, strategy: sStrat, board: sBoard };
    let score = 0;
    for (const k of Object.keys(w)) score += (Number(w[k]) * (parts[k] || 0)) / sumW;
    const company20 = Math.round(score * 20 * 10) / 10;
    const users = db.prepare("SELECT id, name, post, role FROM users WHERE company_id=? AND role IN ('ceo','member')").all(c.id);
    const acts = users.map((u) => db.prepare('SELECT COUNT(*) AS n FROM decision_log WHERE company_id=? AND user_name=?').get(c.id, u.name).n);
    const maxAct = Math.max(1, ...acts);
    const members = users.map((u, i) => {
      const peers = db.prepare('SELECT score FROM peer_evals WHERE to_user=?').all(u.id).map((x) => x.score);
      const peer = peers.length ? peers.reduce((a, b) => a + b, 0) / peers.length / 5 : null;
      const og = db.prepare('SELECT oral FROM grading WHERE game_id=? AND user_id=?').get(g.id, u.id);
      const oral = og && og.oral !== null ? og.oral / 20 : null;
      const act = acts[i] / maxAct;
      const ind = 0.7 * (company20 / 20) + 0.1 * act + 0.1 * (peer === null ? company20 / 20 : peer) + 0.1 * (oral === null ? company20 / 20 : oral);
      return { userId: u.id, name: u.name, post: u.post, activity: Math.round(act * 100), peer: peer === null ? null : Math.round(peer * 50) / 10, oral: og ? og.oral : null, grade: Math.round(ind * 20 * 10) / 10 };
    });
    out.push({ companyId: c.id, company: c.name, rank: pos, finalNet: Math.round(lastNet[c.id]), parts: Object.fromEntries(Object.entries(parts).map(([k, v]) => [k, Math.round(v * 100)])), declaredStrategy: c.declared_strategy, coherence: coh === null ? null : Math.round(coh * 100), grade: company20, members });
  }
  return { weights: w, companies: out };
}

module.exports = { generateDossiers, dossierFx, staffEvents, staffYear, dealYear, payDividends, boardYear, botDecisions, settle, grades, createStaff, announce, ev, POSTS_D, hash, rng };
