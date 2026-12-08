import fs from 'node:fs';
import path from 'node:path';
import type { Application, Request, Response } from 'express';
import { sql } from '@databricks/appkit';
import { DECISION_TABLES, HandoffNote, LotDecision, OpportunityDecision, PairDecision } from './decisions';
import type { AppKitLike } from './types';

const SCHEMA = process.env.WB_SCHEMA ?? 'gnc_exec_mirror.dbx_exec_demo';
// Shown in the header and footer: 'Synthetic data' in the mirror, for example 'GNC dev data' in the customer workspace.
const DATA_LABEL = (process.env.WB_DATA_LABEL ?? 'Synthetic data').slice(0, 40);
const QUERY_DIR = path.resolve(process.cwd(), 'config/queries');
const KEY = /^wb_[a-z_]+$/;

// Query text is read once from config/queries. The schema is bound from the server's env, never from the caller.
function loadQuery(key: string): string | null {
  if (!KEY.test(key)) return null;
  const file = path.join(QUERY_DIR, `${key}.sql`);
  if (!fs.existsSync(file)) return null;
  return fs
    .readFileSync(file, 'utf8')
    .split('\n')
    .filter((line) => !line.trimStart().startsWith('--'))
    .join('\n')
    .trim();
}

// The Databricks Apps proxy sets x-forwarded-email on every user request. Locally there is no proxy, so the actor is
// local-dev. In production a write without the header is refused rather than saved under a made-up name.
const IS_PRODUCTION = process.env.NODE_ENV === 'production' && !process.env.WB_ALLOW_ANONYMOUS_WRITES;

function who(req: Request): string | null {
  const email = req.headers['x-forwarded-email'];
  if (typeof email === 'string' && email.trim().length > 0) return email.trim().slice(0, 200);
  return IS_PRODUCTION ? null : 'local-dev';
}

function fail(res: Response, status: number, message: string) {
  res.status(status).json({ error: message });
}

export function registerWorkbenchRoutes(appkit: AppKitLike): void {
  appkit.server.extend((app: Application) => {
    app.get('/api/config', (_req, res) => {
      res.json({ schema: SCHEMA, dataLabel: DATA_LABEL });
    });

    app.get('/api/wb/:key', async (req, res) => {
      const text = loadQuery(req.params.key);
      if (!text) return fail(res, 404, 'Unknown view');
      try {
        const result = await appkit.analytics.query(text, { wb_schema: sql.string(SCHEMA) });
        // The analytics result wraps the rows in { data, columnNames, ... }. The client takes a plain array.
        const data = (result as { data?: unknown[] } | null)?.data;
        res.json({ rows: Array.isArray(data) ? data : [] });
      } catch (err) {
        console.error('[wb] query failed', req.params.key, err);
        fail(res, 502, 'Query failed');
      }
    });

    app.get('/api/decisions', async (_req, res) => {
      try {
        const [pairs, opps, lots] = await Promise.all([
          appkit.lakebase.query(
            `SELECT DISTINCT ON (tp_product_id) tp_product_id, pair_id, decision, reason, who, decided_at FROM ${DECISION_TABLES.pair} ORDER BY tp_product_id, decision_id DESC`
          ),
          appkit.lakebase.query(
            `SELECT DISTINCT ON (opp_key) opp_key, decision, note, who, decided_at FROM ${DECISION_TABLES.opportunity} ORDER BY opp_key, decision_id DESC`
          ),
          appkit.lakebase.query(
            `SELECT DISTINCT ON (lot_id) lot_id, action, target_dc, who, decided_at FROM ${DECISION_TABLES.lot} ORDER BY lot_id, decision_id DESC`
          ),
        ]);
        res.json({ pairs: pairs.rows, opportunities: opps.rows, lots: lots.rows });
      } catch (err) {
        console.error('[wb] decisions read failed', err);
        fail(res, 502, 'Decisions unavailable');
      }
    });

    app.post('/api/decisions/:kind', async (req, res) => {
      const started = Date.now();
      const actor = who(req);
      if (!actor) return fail(res, 401, 'Sign in through Databricks to save decisions');
      try {
        if (req.params.kind === 'pair') {
          const v = PairDecision.safeParse(req.body);
          if (!v.success) return fail(res, 400, v.error.issues[0]?.message ?? 'Invalid decision');
          const d = v.data;
          const r = await appkit.lakebase.query(
            `INSERT INTO ${DECISION_TABLES.pair} (pair_id, tp_product_id, decision, reason, who, payload)
             VALUES ($1, $2, $3, $4, $5, $6::jsonb) RETURNING decision_id, decided_at`,
            [
              d.pair_id,
              d.tp_product_id,
              d.decision,
              d.reason ?? null,
              actor,
              JSON.stringify({ own_product_id: d.own_product_id ?? null }),
            ]
          );
          return res.json({ ...r.rows[0], ms: Date.now() - started });
        }
        if (req.params.kind === 'opportunity') {
          const v = OpportunityDecision.safeParse(req.body);
          if (!v.success) return fail(res, 400, v.error.issues[0]?.message ?? 'Invalid decision');
          const d = v.data;
          const r = await appkit.lakebase.query(
            `INSERT INTO ${DECISION_TABLES.opportunity} (opp_key, decision, note, who)
             VALUES ($1, $2, $3, $4) RETURNING decision_id, decided_at`,
            [d.opp_key, d.decision, d.note, actor]
          );
          return res.json({ ...r.rows[0], ms: Date.now() - started });
        }
        if (req.params.kind === 'lot') {
          const v = LotDecision.safeParse(req.body);
          if (!v.success) return fail(res, 400, v.error.issues[0]?.message ?? 'Invalid decision');
          const d = v.data;
          const r = await appkit.lakebase.query(
            `INSERT INTO ${DECISION_TABLES.lot} (lot_id, action, target_dc, reason, who, payload)
             VALUES ($1, $2, $3, $4, $5, $6::jsonb) RETURNING decision_id, decided_at`,
            [d.lot_id, d.action, d.target_dc ?? null, d.reason ?? null, actor, JSON.stringify({})]
          );
          return res.json({ ...r.rows[0], ms: Date.now() - started });
        }
        return fail(res, 404, 'Unknown decision type');
      } catch (err) {
        console.error('[wb] decision write failed', req.params.kind, err);
        fail(res, 502, 'Save failed');
      }
    });

    app.get('/api/handoff-notes', async (_req, res) => {
      try {
        const r = await appkit.lakebase.query(
          `SELECT note_id, scope_key, owner_team, text, source, who, created_at FROM app.handoff_note WHERE undone_at IS NULL ORDER BY note_id`
        );
        res.json({ rows: r.rows });
      } catch (err) {
        console.error('[wb] handoff notes read failed', err);
        fail(res, 502, 'Hand-off notes unavailable');
      }
    });

    app.post('/api/handoff-notes', async (req, res) => {
      const actor = who(req);
      if (!actor) return fail(res, 401, 'Sign in through Databricks to save decisions');
      const v = HandoffNote.safeParse(req.body);
      if (!v.success) return fail(res, 400, v.error.issues[0]?.message ?? 'Invalid note');
      try {
        const r = await appkit.lakebase.query(
          `INSERT INTO app.handoff_note (scope_key, owner_team, text, who) VALUES ($1, $2, $3, $4) RETURNING note_id, created_at`,
          [v.data.scope_key, v.data.owner_team, v.data.text, actor]
        );
        res.json(r.rows[0]);
      } catch (err) {
        console.error('[wb] handoff note write failed', err);
        fail(res, 502, 'Save failed');
      }
    });

    app.post('/api/handoff-notes/:id/undo', async (req, res) => {
      const actor = who(req);
      if (!actor) return fail(res, 401, 'Sign in through Databricks to save decisions');
      const id = Number(req.params.id);
      if (!Number.isInteger(id) || id <= 0) return fail(res, 400, 'Invalid note id');
      try {
        await appkit.lakebase.query(
          `UPDATE app.handoff_note SET undone_at = now() WHERE note_id = $1 AND undone_at IS NULL`,
          [id]
        );
        res.json({ ok: true });
      } catch (err) {
        console.error('[wb] handoff note undo failed', err);
        fail(res, 502, 'Undo failed');
      }
    });

    app.get('/api/activity', async (_req, res) => {
      try {
        const r = await appkit.lakebase.query(
          `SELECT * FROM (
             SELECT 'pair' AS kind, decision, reason AS detail, pair_id AS subject, who, decided_at FROM ${DECISION_TABLES.pair}
             UNION ALL
             SELECT 'opportunity', decision, note, opp_key, who, decided_at FROM ${DECISION_TABLES.opportunity}
             UNION ALL
             SELECT 'lot', action, reason, lot_id, who, decided_at FROM ${DECISION_TABLES.lot}
             UNION ALL
             SELECT 'note', CASE WHEN undone_at IS NULL THEN 'note' ELSE 'note undone' END, text, scope_key, who, created_at FROM app.handoff_note
           ) a ORDER BY decided_at DESC LIMIT 100`
        );
        res.json({ rows: r.rows });
      } catch (err) {
        console.error('[wb] activity read failed', err);
        fail(res, 502, 'Activity unavailable');
      }
    });
  });
}
