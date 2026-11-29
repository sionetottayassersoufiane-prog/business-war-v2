const { clamp } = require('./util');

const SALARY = 12000;

const DEF = {
  invest: 200000,
  marketing: 200000,
  strategy: 'prudent',
  priority: 'treso',
  price: 100,
  distribution: 100000,
  capex: 0,
  hiring: 0,
  wage: 0,
  training: 50000,
  csr: 0,
  protection: 0,
  loan: 0,
  repay: 0,
};

const LIMITS = {
  invest: [0, 5000000],
  marketing: [0, 5000000],
  price: [70, 140],
  distribution: [0, 3000000],
  capex: [0, 5000000],
  hiring: [-200, 200],
  wage: [-10, 20],
  training: [0, 2000000],
  csr: [0, 2000000],
  protection: [0, 3000000],
  loan: [0, 3000000],
  repay: [0, 5000000],
};

const BASE_KEYS = ['invest', 'marketing', 'strategy', 'priority'];

const DEFAULT_MACRO = { interest_add: 0, tax_rate: 0.25, demand_mult: 1, cogs_mult: 1, wage_mult: 1, loans_blocked: 0 };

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

function effectsFor(events, companyId, protection) {
  const e = { marketMult: 1, attractMult: 1, costMult: 1, cashDelta: 0, repDelta: 0, climateDelta: 0 };
  for (const ev of events) {
    if (ev.company_id && ev.company_id !== companyId) continue;
    const x = ev.effects || {};
    if (x.marketMult) e.marketMult *= x.marketMult;
    if (x.attractMult) e.attractMult *= x.attractMult;
    if (x.costMult) e.costMult *= x.costMult;
    if (x.cashDelta) e.cashDelta += x.cashDelta;
    if (x.repDelta) e.repDelta += x.repDelta;
    if (x.climateDelta) e.climateDelta += x.climateDelta;
  }
  if (e.cashDelta < 0) e.cashDelta *= 1 - protection;
  if (e.repDelta < 0) e.repDelta *= 1 - protection;
  return e;
}

function initialAssets(c) {
  return 0.5 * c.capacity + 0.2 * c.brand + 8000 * c.quality;
}

function computeYear(g, companies, decisions, events, macro) {
  const mac = { ...DEFAULT_MACRO, ...(macro || {}) };
  const active = companies.filter((c) => !c.bankrupt);
  if (active.length === 0) return [];
  const market = g.market_base * Math.pow(1 + g.growth, Math.max(0, g.year - 1)) * mac.demand_mult;

  const rows = active.map((c) => {
    const d = { ...DEF, ...decisions[c.id] };
    const prot = clamp(d.protection / 1200000, 0, 0.5);
    const e = effectsFor(events, c.id, prot);
    const q = c.quality * 0.8 + d.invest / 20000;
    const brand = c.brand * 0.5 + d.marketing;
    const distrib = c.distrib * 0.7 + d.distribution;
    const prod = c.productivity * 0.8 + d.training / 20000;
    const staff = Math.max(5, c.workforce + Math.round(d.hiring));
    const hires = Math.max(0, staff - c.workforce);
    const layoffs = Math.max(0, c.workforce - staff);
    const capNow = c.capacity * 0.95 + c.pending_capex * 0.8;
    const laborCap = staff * 90000 * (1 + 0.02 * (prod - 12.5));
    const f = {
      quality: Math.pow(Math.max(q, 1) / 50, 0.6),
      marketing: Math.sqrt(1 + brand / 400000),
      distribution: Math.pow(1 + distrib / 300000, 0.3),
      price: Math.pow(100 / d.price, 1.8),
      reputation: 0.6 + c.reputation / 125,
    };
    let a = f.quality * f.marketing * f.distribution * f.price * f.reputation * e.attractMult;
    if (d.priority === 'parts') a *= 1.08;
    if (d.priority === 'treso') a *= 0.95;
    return { c, d, e, q, brand, distrib, prod, staff, hires, layoffs, capNow, supply: Math.min(capNow, laborCap), f, a: Math.max(a, 0.01) };
  });

  const total = rows.reduce((s, r) => s + r.a, 0);
  const avg = {};
  for (const k of Object.keys(rows[0].f)) avg[k] = rows.reduce((s, r) => s + r.f[k], 0) / rows.length;

  const out = rows.map((r) => {
    const { c, d, e } = r;
    const share = r.a / total;
    const rnd = rng(hash(`${g.id}:${g.year}:${c.id}`))();
    const vol = d.strategy === 'audacieux' ? 0.7 + 0.75 * rnd : 0.925 + 0.15 * rnd;
    const demand = market * share * vol * e.marketMult;
    const sold = Math.min(demand, r.supply);
    const wageLevel = c.wage_level * (1 + d.wage / 100) * mac.wage_mult;
    const layoffPct = c.workforce > 0 ? (r.layoffs / c.workforce) * 100 : 0;
    let climate =
      c.climate + e.climateDelta + d.wage * (d.wage < 0 ? 0.9 : 0.6) - layoffPct * 0.5 + (d.training >= 50000 ? 0.5 : 0) + (d.csr / 200000) * 2;
    const strike = climate < 25;
    const revenue = ((sold * d.price) / 100) * (strike ? 0.85 : 1);
    const cogs = sold * 0.35 * mac.cogs_mult * (1 - 0.01 * (r.prod - 12.5)) * e.costMult;
    const payroll = r.staff * SALARY * wageLevel * e.costMult;
    const hiringCost = r.hires * 3000;
    const severance = r.layoffs * 0.6 * SALARY * c.wage_level;
    const opex = (d.invest + d.marketing + d.distribution + d.capex + d.training + d.csr + d.protection) * e.costMult;
    const rate = Math.max(0, 0.06 + mac.interest_add + 0.04 * Math.min(1, c.debt / 2000000));
    const interest = c.debt * rate;
    let costs = cogs + payroll + hiringCost + severance + opex + interest;
    if (d.priority === 'treso') costs *= 0.96;
    if (d.priority === 'parts') costs *= 1.04;
    const pbt = revenue - costs + e.cashDelta;
    const tax = Math.max(0, pbt) * mac.tax_rate;
    const profit = pbt - tax;
    const loan = mac.loans_blocked ? 0 : clamp(d.loan, 0, Math.max(0, 3000000 - c.debt));
    const repay = clamp(d.repay, 0, c.debt + loan);
    const debt = c.debt + loan - repay;
    const cash = c.cash + profit + loan - repay;
    let reputation =
      c.reputation + (50 - c.reputation) * 0.05 + (d.priority === 'reputation' ? 4 : 0) + e.repDelta + (d.csr / 100000) * 1.2 - layoffPct * 0.2;
    if (profit < 0) reputation -= 2;
    if (strike) reputation -= 3;
    reputation = clamp(reputation, 0, 100);
    climate = clamp(climate + (profit < 0 ? -3 : 1), 0, 100);
    const assets = 0.5 * r.capNow + 0.2 * r.brand + 8000 * r.q;
    const net = cash - debt + assets;
    const bankrupt = cash < -0.5 * Math.max(revenue, 500000) ? 1 : 0;
    const ratio = {};
    for (const k of Object.keys(r.f)) ratio[k] = Math.round((r.f[k] / avg[k]) * 100) / 100;
    return {
      id: c.id,
      quality: r.q,
      brand: r.brand,
      distrib: r.distrib,
      productivity: r.prod,
      workforce: r.staff,
      wageLevel,
      capacity: r.capNow,
      pendingCapex: d.capex,
      revenue,
      costs,
      tax,
      profit,
      cash,
      debt,
      reputation,
      share: share * 100,
      climate,
      net,
      bankrupt,
      strategy: d.strategy,
      breakdown: {
        factors: ratio,
        capacityLimited: demand > r.supply,
        strike,
        interestRate: Math.round(rate * 1000) / 10,
        hires: r.hires,
        layoffs: r.layoffs,
        payroll: Math.round(payroll),
        cogs: Math.round(cogs),
        interest: Math.round(interest),
        protection: Math.round(clamp(d.protection / 1200000, 0, 0.5) * 100),
        taxRate: mac.tax_rate,
      },
    };
  });
  [...out].sort((a, b) => b.net - a.net).forEach((o, i) => (o.pos = i + 1));
  return out;
}

module.exports = { computeYear, initialAssets, DEF, LIMITS, BASE_KEYS, DEFAULT_MACRO };
