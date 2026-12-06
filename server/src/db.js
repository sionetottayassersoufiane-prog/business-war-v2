const DatabaseSync = global.EmbeddedDatabase || require('node:sqlite').DatabaseSync;
const path = require('path');
const fs = require('fs');
const dir = process.env.DATA_DIR || path.join(__dirname, '..', 'data');
fs.mkdirSync(dir, { recursive: true });
const db = new DatabaseSync(path.join(dir, 'business-war.db'));
db.exec('PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 5000;');

db.transaction = (work) => (...args) => {
  db.exec('BEGIN');
  try {
    const result = work(...args);
    db.exec('COMMIT');
    return result;
  } catch (error) {
    if (db.isTransaction) db.exec('ROLLBACK');
    throw error;
  }
};
db.exec(`
CREATE TABLE IF NOT EXISTS users(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  username TEXT UNIQUE NOT NULL,
  hash TEXT NOT NULL,
  role TEXT NOT NULL,
  name TEXT,
  company_id INTEGER,
  game_id INTEGER,
  post TEXT,
  tv INTEGER DEFAULT 0,
  created_at INTEGER
);
CREATE TABLE IF NOT EXISTS professor_invites(
  username TEXT PRIMARY KEY,
  digest TEXT NOT NULL,
  expires_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS games(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  professor_id INTEGER NOT NULL,
  name TEXT NOT NULL,
  theme TEXT,
  years INTEGER NOT NULL,
  year_seconds INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'draft',
  year INTEGER NOT NULL DEFAULT 0,
  ends_at INTEGER,
  remaining_ms INTEGER,
  briefing TEXT DEFAULT '',
  market_base REAL NOT NULL,
  growth REAL NOT NULL,
  created_at INTEGER
);
CREATE TABLE IF NOT EXISTS companies(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  game_id INTEGER NOT NULL REFERENCES games(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  color TEXT,
  cash REAL,
  debt REAL,
  reputation REAL,
  share REAL,
  workforce INTEGER,
  climate REAL,
  quality REAL,
  blocked INTEGER DEFAULT 0
);
CREATE TABLE IF NOT EXISTS student_games(
  student_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  game_id INTEGER NOT NULL REFERENCES games(id) ON DELETE CASCADE,
  company_id INTEGER NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  post TEXT NOT NULL,
  account_id INTEGER UNIQUE REFERENCES users(id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL,
  PRIMARY KEY(student_id, game_id)
);
CREATE UNIQUE INDEX IF NOT EXISTS student_games_ceo ON student_games(company_id) WHERE post='PDG';
CREATE TABLE IF NOT EXISTS decisions(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  company_id INTEGER NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  year INTEGER NOT NULL,
  invest REAL,
  marketing REAL,
  strategy TEXT,
  priority TEXT,
  submitted INTEGER DEFAULT 0,
  updated_by TEXT,
  updated_at INTEGER,
  UNIQUE(company_id, year)
);
CREATE TABLE IF NOT EXISTS results(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  company_id INTEGER NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  year INTEGER NOT NULL,
  revenue REAL,
  costs REAL,
  profit REAL,
  cash REAL,
  reputation REAL,
  share REAL,
  climate REAL,
  pos INTEGER,
  UNIQUE(company_id, year)
);
CREATE TABLE IF NOT EXISTS events(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  game_id INTEGER NOT NULL REFERENCES games(id) ON DELETE CASCADE,
  company_id INTEGER,
  year INTEGER NOT NULL,
  type TEXT,
  title TEXT NOT NULL,
  description TEXT,
  effects TEXT,
  announced INTEGER DEFAULT 1,
  created_at INTEGER
);
CREATE TABLE IF NOT EXISTS logins(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER,
  username TEXT,
  ip TEXT,
  at INTEGER,
  ok INTEGER
);
`);

function addCol(table, col, def) {
  const cols = db.prepare(`PRAGMA table_info(${table})`).all().map((c) => c.name);
  if (!cols.includes(col)) db.exec(`ALTER TABLE ${table} ADD COLUMN ${col} ${def}`);
}
[
  ['users', 'must_change', 'INTEGER DEFAULT 0'],
  ['users', 'suspended', 'INTEGER DEFAULT 0'],
  ['users', 'observer', 'INTEGER DEFAULT 0'],
  ['users', 'temporary_nonce', 'TEXT'],
  ['games', 'level', "TEXT DEFAULT 'complet'"],
  ['games', 'code', 'TEXT'],
  ['games', 'help', 'INTEGER DEFAULT 0'],
  ['games', 'notes', "TEXT DEFAULT ''"],
  ['games', 'dossier_load', 'INTEGER DEFAULT 3'],
  ['games', 'vacant_policy', "TEXT DEFAULT 'cumul'"],
  ['games', 'hide_end', 'INTEGER DEFAULT 0'],
  ['games', 'board_on', 'INTEGER DEFAULT 1'],
  ['games', 'board_growth', 'REAL DEFAULT 0.03'],
  ['games', 'weights', "TEXT DEFAULT ''"],
  ['companies', 'capacity', 'REAL DEFAULT 3000000'],
  ['companies', 'pending_capex', 'REAL DEFAULT 0'],
  ['companies', 'brand', 'REAL DEFAULT 400000'],
  ['companies', 'distrib', 'REAL DEFAULT 333333'],
  ['companies', 'productivity', 'REAL DEFAULT 12.5'],
  ['companies', 'wage_level', 'REAL DEFAULT 1'],
  ['companies', 'bankrupt', 'INTEGER DEFAULT 0'],
  ['companies', 'start_net', 'REAL DEFAULT 0'],
  ['companies', 'bot', 'TEXT'],
  ['companies', 'strikes', 'INTEGER DEFAULT 0'],
  ['companies', 'board_alert', 'INTEGER DEFAULT 0'],
  ['companies', 'declared_strategy', "TEXT DEFAULT ''"],
  ['decisions', 'price', 'REAL DEFAULT 100'],
  ['decisions', 'distribution', 'REAL DEFAULT 100000'],
  ['decisions', 'capex', 'REAL DEFAULT 0'],
  ['decisions', 'hiring', 'REAL DEFAULT 0'],
  ['decisions', 'wage', 'REAL DEFAULT 0'],
  ['decisions', 'training', 'REAL DEFAULT 50000'],
  ['decisions', 'csr', 'REAL DEFAULT 0'],
  ['decisions', 'protection', 'REAL DEFAULT 0'],
  ['decisions', 'loan', 'REAL DEFAULT 0'],
  ['decisions', 'repay', 'REAL DEFAULT 0'],
  ['results', 'net', 'REAL'],
  ['results', 'debt', 'REAL'],
  ['results', 'workforce', 'INTEGER'],
  ['results', 'capacity', 'REAL'],
  ['results', 'tax', 'REAL'],
  ['results', 'breakdown', 'TEXT'],
  ['results', 'bankrupt', 'INTEGER DEFAULT 0'],
].forEach(([t, c, d]) => addCol(t, c, d));

db.exec(`
CREATE TABLE IF NOT EXISTS macros(
  game_id INTEGER NOT NULL REFERENCES games(id) ON DELETE CASCADE,
  year INTEGER NOT NULL,
  interest_add REAL DEFAULT 0,
  tax_rate REAL DEFAULT 0.25,
  demand_mult REAL DEFAULT 1,
  cogs_mult REAL DEFAULT 1,
  wage_mult REAL DEFAULT 1,
  loans_blocked INTEGER DEFAULT 0,
  note TEXT DEFAULT '',
  PRIMARY KEY(game_id, year)
);
CREATE TABLE IF NOT EXISTS medals(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  game_id INTEGER NOT NULL REFERENCES games(id) ON DELETE CASCADE,
  company_id INTEGER NOT NULL REFERENCES companies(id) ON DELETE CASCADE,
  year INTEGER NOT NULL,
  kind TEXT,
  title TEXT NOT NULL,
  tier TEXT DEFAULT 'special',
  note TEXT DEFAULT '',
  manual INTEGER DEFAULT 0,
  created_at INTEGER
);
CREATE TABLE IF NOT EXISTS proposals(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  game_id INTEGER NOT NULL,
  company_id INTEGER NOT NULL,
  name TEXT NOT NULL,
  post TEXT,
  by_name TEXT,
  status TEXT DEFAULT 'pending',
  created_at INTEGER
);
CREATE TABLE IF NOT EXISTS dossiers(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  game_id INTEGER NOT NULL,
  company_id INTEGER NOT NULL,
  year INTEGER NOT NULL,
  key TEXT,
  post TEXT,
  kind TEXT,
  title TEXT,
  body TEXT,
  options TEXT,
  ignore_fx TEXT,
  status TEXT DEFAULT 'open',
  choice INTEGER,
  answered_by TEXT,
  answered_at INTEGER
);
CREATE TABLE IF NOT EXISTS pending_fx(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  company_id INTEGER NOT NULL,
  year INTEGER NOT NULL,
  effects TEXT,
  label TEXT
);
CREATE TABLE IF NOT EXISTS staff(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  company_id INTEGER NOT NULL,
  name TEXT,
  post TEXT,
  salary REAL,
  loyalty REAL,
  ambition REAL,
  status TEXT DEFAULT 'active'
);
CREATE TABLE IF NOT EXISTS deals(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  game_id INTEGER NOT NULL,
  kind TEXT,
  a_company INTEGER,
  b_company INTEGER,
  params TEXT,
  status TEXT DEFAULT 'pending',
  year INTEGER,
  ended_year INTEGER,
  created_at INTEGER
);
CREATE TABLE IF NOT EXISTS holdings(
  holder INTEGER NOT NULL,
  issuer INTEGER NOT NULL,
  shares INTEGER DEFAULT 0,
  PRIMARY KEY(holder, issuer)
);
CREATE TABLE IF NOT EXISTS announcements(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  game_id INTEGER NOT NULL,
  company_id INTEGER,
  text TEXT,
  at INTEGER
);
CREATE TABLE IF NOT EXISTS peer_evals(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  game_id INTEGER NOT NULL,
  from_user INTEGER NOT NULL,
  to_user INTEGER NOT NULL,
  score REAL,
  at INTEGER,
  UNIQUE(from_user, to_user)
);
CREATE TABLE IF NOT EXISTS grading(
  game_id INTEGER NOT NULL,
  user_id INTEGER NOT NULL,
  oral REAL,
  PRIMARY KEY(game_id, user_id)
);
CREATE TABLE IF NOT EXISTS settlements(
  company_id INTEGER PRIMARY KEY,
  game_id INTEGER NOT NULL,
  cash REAL,
  bank_paid REAL,
  assets REAL,
  assets_sold REAL,
  holdings_value REAL,
  founder_share REAL,
  final_net REAL,
  bankrupt INTEGER
);
CREATE TABLE IF NOT EXISTS decision_log(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  company_id INTEGER NOT NULL,
  year INTEGER NOT NULL,
  user_name TEXT,
  action TEXT,
  snapshot TEXT,
  at INTEGER
);
`);

module.exports = db;
module.exports.dataDir = dir;
