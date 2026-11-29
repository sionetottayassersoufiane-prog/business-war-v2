const fs = require('node:fs');
const initialize = require('./sql-wasm.js');
async function start() {
  const [, , database, port] = process.argv;
  process.env.DATA_DIR = database;
  process.env.BUSINESS_WAR_HOST = '127.0.0.1';
  process.env.PORT = port;
  const SQL = await initialize();
  global.EmbeddedDatabase = class {
    constructor(file) {
      this.file = file;
      this.db = new SQL.Database(fs.existsSync(file) ? fs.readFileSync(file) : undefined);
      this.inTransaction = false;
    }
    get isTransaction() { return this.inTransaction; }
    persist() {
      const bytes = this.db.export();
      this.db.run('PRAGMA foreign_keys=ON');
      fs.writeFileSync(this.file + '.tmp', bytes);
      fs.renameSync(this.file + '.tmp', this.file);
    }
    exec(query) {
      this.db.run(query);
      if (/^BEGIN(?: |$)/i.test(query)) this.inTransaction = true;
      else if (query === 'ROLLBACK') this.inTransaction = false;
      else if (query === 'COMMIT') { this.inTransaction = false; this.persist(); }
      else if (!this.inTransaction && /CREATE TABLE|ALTER TABLE/i.test(query)) this.persist();
    }
    prepare(query) {
      const run = (values, first) => {
        const statement = this.db.prepare(query);
        try {
          statement.bind(values);
          const entries = [];
          while (statement.step()) {
            const result = statement.getAsObject();
            if (first) return result;
            entries.push(result);
          }
          return first ? undefined : entries;
        } finally { statement.free(); }
      };
      return {
        all: (...values) => run(values, false),
        get: (...values) => run(values, true),
        run: (...values) => {
          this.db.run(query, values);
          const changes = this.db.getRowsModified();
          const lastInsertRowid = this.db.exec('SELECT last_insert_rowid()')[0].values[0][0];
          if (changes && !this.inTransaction) this.persist();
          return { changes, lastInsertRowid };
        }
      };
    }
  };
  require('./src/index.js');
}
start().catch(error => { console.error(error); process.exitCode = 1; });

