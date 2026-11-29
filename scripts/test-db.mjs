import fs from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';

const db = await PGlite.create();
try {
  await db.exec(
    "create role anon; create role authenticated; create schema auth;" +
    "create table auth.users (id uuid primary key, email text, raw_user_meta_data jsonb);" +
    "create function auth.uid() returns uuid language sql stable as $$" +
    "select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;" +
    "create publication supabase_realtime;"
  );
  const migrationDir = new URL('../supabase/migrations/', import.meta.url);
  for (const file of (await fs.readdir(migrationDir)).filter((f) => f.endsWith('.sql')).sort()) {
    await db.exec(await fs.readFile(new URL(file, migrationDir), 'utf8'));
    console.log('Migration appliquée :', file);
  }
  const scenario = await fs.readFile(new URL('../supabase/tests/workflow.sql', import.meta.url), 'utf8');
  await db.exec(scenario);
  console.log('Scénario PostgreSQL validé : accès, rôles, équipes, décisions, messagerie et clôture.');
  const saved = await db.dumpDataDir('gzip');
  const restored = await PGlite.create({ loadDataDir: saved });
  try {
    await restored.exec(scenario);
    console.log('Le scénario passe aussi après restauration de la sauvegarde locale.');
  } finally {
    await restored.close();
  }
} catch (error) {
  console.error(error.code, error.message, error.where ?? '');
  process.exitCode = 1;
} finally {
  await db.close();
}
