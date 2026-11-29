const db = require('./db');
const engine = require('./engine');
const hub = require('./hub');
const extras = require('./extras');

const now = () => Date.now();
const get = (id) => db.prepare('SELECT * FROM games WHERE id=?').get(id);
const DEC_COLS = ['invest', 'marketing', 'strategy', 'priority', 'price', 'distribution', 'capex', 'hiring', 'wage', 'training', 'csr', 'protection', 'loan', 'repay'];

function openYear(g, year, briefing) {
  db.prepare("UPDATE games SET status='running', year=?, ends_at=?, remaining_ms=NULL, briefing=? WHERE id=?").run(
    year,
    now() + g.year_seconds * 1000,
    briefing || '',
    g.id
  );
  extras.generateDossiers(g, year);
}

function addMedal(gid, year, companyId, kind, title, tier, note) {
  db.prepare('INSERT INTO medals(game_id,company_id,year,kind,title,tier,note,manual,created_at) VALUES(?,?,?,?,?,?,?,0,?)').run(
    gid,
    companyId,
    year,
    kind,
    title,
    tier,
    note || '',
    now()
  );
}

function ceoName(companyId) {
  const u = db.prepare("SELECT name FROM users WHERE role='ceo' AND company_id=?").get(companyId);
  return u ? u.name : '';
}

function best(list, key, minimum) {
  let top = null;
  for (const o of list) if (top === null || o[key] > top[key]) top = o;
  return top && (minimum === undefined || top[key] > minimum) ? top : null;
}

function awardYearMedals(g, out, prev, names) {
  db.prepare('DELETE FROM medals WHERE game_id=? AND year=? AND manual=0').run(g.id, g.year);
  const byPos = [...out].sort((a, b) => a.pos - b.pos);
  const tiers = ['or', 'argent', 'bronze'];
  const labels = ['Entreprise de l’année', 'Deuxième place', 'Troisième place'];
  byPos.slice(0, 3).forEach((o, i) => addMedal(g.id, g.year, o.id, 'classement', labels[i], tiers[i], ''));
  if (byPos[0]) addMedal(g.id, g.year, byPos[0].id, 'pdg', 'PDG de l’année', 'or', ceoName(byPos[0].id));
  const withGrowth = out.filter((o) => prev[o.id]).map((o) => ({ ...o, growth: o.net - prev[o.id].net }));
  const prog = best(withGrowth, 'growth');
  if (prog && prog.growth > 0) addMedal(g.id, g.year, prog.id, 'progression', 'Meilleure progression', 'special', '');
  const margin = best(out.filter((o) => o.revenue > 0).map((o) => ({ ...o, margin: o.profit / o.revenue })), 'margin', 0);
  if (margin) addMedal(g.id, g.year, margin.id, 'rentabilite', 'Meilleure rentabilité', 'special', `${(margin.margin * 100).toFixed(1)} % du chiffre d’affaires`);
  const social = best(out, 'climate');
  if (social) addMedal(g.id, g.year, social.id, 'social', 'Meilleur climat social', 'special', '');
  const rep = best(out, 'reputation');
  if (rep) addMedal(g.id, g.year, rep.id, 'reputation', 'Meilleure réputation', 'special', '');
  const bold = best(out.filter((o) => o.strategy === 'audacieux'), 'profit', 0);
  if (bold) addMedal(g.id, g.year, bold.id, 'pari', 'Pari audacieux réussi', 'special', '');
  const recov = best(
    out.filter((o) => prev[o.id] && prev[o.id].profit < 0),
    'profit',
    0
  );
  if (recov) addMedal(g.id, g.year, recov.id, 'redressement', 'Redressement', 'special', '');
}

function awardFinalMedals(g) {
  const comps = db.prepare('SELECT * FROM companies WHERE game_id=?').all(g.id);
  const st = db.prepare('SELECT * FROM settlements WHERE game_id=? ORDER BY final_net DESC').all(g.id);
  db.prepare("DELETE FROM medals WHERE game_id=? AND kind IN ('champion','champion_pdg','progression_totale') AND manual=0").run(g.id);
  if (!st.length) return;
  const champ = st[0];
  addMedal(g.id, g.year, champ.company_id, 'champion', 'Champion de la partie', 'or', 'après règlement final');
  addMedal(g.id, g.year, champ.company_id, 'champion_pdg', 'PDG champion', 'or', ceoName(champ.company_id));
  const growth = st
    .map((s) => ({ id: s.company_id, growth: s.final_net - (comps.find((x) => x.id === s.company_id) || { start_net: 0 }).start_net }))
    .sort((a, b) => b.growth - a.growth)[0];
  if (growth) addMedal(g.id, g.year, growth.id, 'progression_totale', 'Plus forte progression depuis le départ', 'special', '');
}

function closeYear(id) {
  const g = get(id);
  if (!g || (g.status !== 'running' && g.status !== 'paused')) return;
  const companies = db.prepare('SELECT * FROM companies WHERE game_id=? ORDER BY id').all(id);
  const active = companies.filter((c) => !c.bankrupt);
  const decisions = {};
  for (const c of active) {
    if (c.bot) continue;
    let d = db.prepare('SELECT * FROM decisions WHERE company_id=? AND year=?').get(c.id, g.year);
    if (!d && g.year > 1) d = db.prepare('SELECT * FROM decisions WHERE company_id=? AND year=?').get(c.id, g.year - 1);
    const dec = { ...engine.DEF };
    if (d) for (const k of DEC_COLS) if (d[k] !== null && d[k] !== undefined) dec[k] = d[k];
    if (g.level === 'decouverte') for (const k of Object.keys(engine.DEF)) if (!engine.BASE_KEYS.includes(k)) dec[k] = engine.DEF[k];
    decisions[c.id] = dec;
  }
  extras.botDecisions(g, active, decisions);
  const events = db
    .prepare('SELECT * FROM events WHERE game_id=? AND year=?')
    .all(id, g.year)
    .map((e) => ({ ...e, effects: JSON.parse(e.effects || '{}') }));
  const macro = db.prepare('SELECT * FROM macros WHERE game_id=? AND year=?').get(id, g.year) || {};
  const dfx = extras.dossierFx(g);
  const deals = extras.dealYear(g);
  const allEvents = events.concat(dfx.events, extras.staffEvents(g), deals.events);
  const out = engine.computeYear(g, active, decisions, allEvents, macro);
  for (const o of out) {
    const sd = dfx.staffDelta[o.id] || 0;
    if (sd) o.workforce = Math.max(5, o.workforce + sd);
  }
  extras.payDividends(g, out);
  const prev = {};
  if (g.year > 1) {
    for (const r of db.prepare('SELECT * FROM results WHERE year=? AND company_id IN (SELECT id FROM companies WHERE game_id=?)').all(g.year - 1, id)) prev[r.company_id] = r;
  }
  const tx = db.transaction(() => {
    for (const o of out) {
      const d = decisions[o.id];
      db.prepare(
        `INSERT INTO decisions(company_id,year,${DEC_COLS.join(',')},submitted,updated_by,updated_at)
         VALUES(?,?,${DEC_COLS.map(() => '?').join(',')},1,?,?)
         ON CONFLICT(company_id,year) DO UPDATE SET submitted=1`
      ).run(o.id, g.year, ...DEC_COLS.map((k) => d[k]), 'auto', now());
      db.prepare(
        `UPDATE companies SET cash=?, debt=?, reputation=?, share=?, climate=?, quality=?, brand=?, distrib=?, productivity=?,
         workforce=?, wage_level=?, capacity=?, pending_capex=?, bankrupt=? WHERE id=?`
      ).run(o.cash, o.debt, o.reputation, o.share, o.climate, o.quality, o.brand, o.distrib, o.productivity, o.workforce, o.wageLevel, o.capacity, o.pendingCapex, o.bankrupt, o.id);
      db.prepare(
        `INSERT OR REPLACE INTO results(company_id,year,revenue,costs,profit,cash,reputation,share,climate,pos,net,debt,workforce,capacity,tax,breakdown,bankrupt)
         VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`
      ).run(o.id, g.year, o.revenue, o.costs, o.profit, o.cash, o.reputation, o.share, o.climate, o.pos, o.net, o.debt, o.workforce, o.capacity, o.tax, JSON.stringify(o.breakdown), o.bankrupt);
      if (o.bankrupt) extras.announce(g.id, null, `${companies.find((c) => c.id === o.id).name} est en faillite.`);
    }
    db.prepare("UPDATE dossiers SET status='expired' WHERE game_id=? AND year=? AND status IN ('open','auto')").run(id, g.year);
    const sched = db.prepare('INSERT INTO pending_fx(company_id,year,effects,label) VALUES(?,?,?,?)');
    for (const n of dfx.next) sched.run(n.company_id, n.year, JSON.stringify(n.effects), n.label);
    for (const n of extras.staffYear(g, out)) sched.run(n.company_id, n.year, JSON.stringify(n.effects), n.label);
    for (const did of deals.ending) db.prepare("UPDATE deals SET status='ended', ended_year=? WHERE id=?").run(g.year, did);
    extras.boardYear(g, out);
    awardYearMedals(g, out, prev);
    const finished = g.year >= g.years;
    db.prepare('UPDATE games SET status=?, ends_at=NULL, remaining_ms=NULL WHERE id=?').run(finished ? 'finished' : 'between', id);
    if (finished) {
      extras.settle(g);
      awardFinalMedals(g);
    }
  });
  tx();
}

function finishGame(id) {
  const g = get(id);
  if (!g || g.status === 'finished') return;
  if (g.status === 'running' || g.status === 'paused') closeYear(id);
  const after = get(id);
  if (after.status !== 'finished') {
    db.transaction(() => {
      db.prepare("UPDATE games SET status='finished', ends_at=NULL, remaining_ms=NULL WHERE id=?").run(id);
      extras.settle(after);
      awardFinalMedals(after);
    })();
  }
}

function tick() {
  const due = db.prepare("SELECT id FROM games WHERE status='running' AND ends_at<=?").all(now());
  for (const g of due) {
    closeYear(g.id);
    hub.notify(get(g.id));
  }
}

module.exports = { get, openYear, closeYear, finishGame, tick, DEC_COLS };
