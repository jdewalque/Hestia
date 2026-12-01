// Base D1 de test : une base SQLite en mémoire (node:sqlite) avec la même
// interface que D1 (prepare, bind, first, all, run, batch), créée par les
// vraies migrations du dossier migrations/.

import { readdirSync, readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';

const MIGRATIONS = new URL('../migrations/', import.meta.url);

export function createD1() {
  const db = new DatabaseSync(':memory:');
  // D1 applique toujours les clés étrangères.
  db.exec('PRAGMA foreign_keys = ON');
  for (const file of readdirSync(MIGRATIONS).filter((f) => f.endsWith('.sql')).sort()) {
    db.exec(readFileSync(new URL(file, MIGRATIONS), 'utf8'));
  }

  const plain = (row) => (row ? { ...row } : null);
  const statement = (sql, params = []) => ({
    bind: (...values) => {
      if (values.some((v) => v === undefined)) throw new Error(`D1 refuse undefined : ${sql}`);
      return statement(sql, values);
    },
    async first(column) {
      const row = plain(db.prepare(sql).get(...params));
      return column && row ? row[column] : row;
    },
    async all() {
      return { success: true, results: db.prepare(sql).all(...params).map(plain), meta: {} };
    },
    async run() {
      const info = db.prepare(sql).run(...params);
      return {
        success: true,
        meta: { changes: Number(info.changes), last_row_id: Number(info.lastInsertRowid) },
      };
    },
  });

  return {
    prepare: (sql) => statement(sql),
    async batch(statements) {
      db.exec('BEGIN');
      try {
        const results = [];
        for (const s of statements) results.push(await s.run());
        db.exec('COMMIT');
        return results;
      } catch (error) {
        db.exec('ROLLBACK');
        throw error;
      }
    },
    /** Accès direct, pour préparer ou vérifier un cas dans les tests. */
    sqlite: db,
  };
}
