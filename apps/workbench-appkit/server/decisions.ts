import { z } from 'zod';
import type { AppKitLike } from './types';

// Decision tables live in Lakebase, schema app. Each row names who, when, what, why and the payload.
export const DECISION_TABLES = {
  pair: 'app.review_pair',
  opportunity: 'app.development_shortlist',
  lot: 'app.proposed_action',
} as const;

export async function ensureDecisionTables(appkit: AppKitLike): Promise<void> {
  await appkit.lakebase.query('CREATE SCHEMA IF NOT EXISTS app');
  await appkit.lakebase.query(`CREATE TABLE IF NOT EXISTS app.review_pair (
    decision_id BIGSERIAL PRIMARY KEY,
    pair_id TEXT NOT NULL,
    tp_product_id TEXT NOT NULL,
    decision TEXT NOT NULL,
    reason TEXT,
    who TEXT NOT NULL,
    decided_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    payload JSONB NOT NULL DEFAULT '{}'::jsonb
  )`);
  await appkit.lakebase.query(`CREATE TABLE IF NOT EXISTS app.development_shortlist (
    decision_id BIGSERIAL PRIMARY KEY,
    opp_key TEXT NOT NULL,
    decision TEXT NOT NULL,
    note TEXT,
    who TEXT NOT NULL,
    decided_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    payload JSONB NOT NULL DEFAULT '{}'::jsonb
  )`);
  await appkit.lakebase.query(`CREATE TABLE IF NOT EXISTS app.proposed_action (
    decision_id BIGSERIAL PRIMARY KEY,
    lot_id TEXT NOT NULL,
    action TEXT NOT NULL,
    target_dc TEXT,
    reason TEXT,
    who TEXT NOT NULL,
    decided_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    payload JSONB NOT NULL DEFAULT '{}'::jsonb
  )`);
  // Actions taken from a Genie answer (v2 hand-off). Undo sets undone_at; rows are never deleted.
  await appkit.lakebase.query(`CREATE TABLE IF NOT EXISTS app.handoff_note (
    note_id BIGSERIAL PRIMARY KEY,
    scope_key TEXT NOT NULL,
    owner_team TEXT NOT NULL,
    text TEXT NOT NULL,
    source TEXT NOT NULL DEFAULT 'genie',
    who TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    undone_at TIMESTAMPTZ
  )`);
}

const text = (max: number) => z.string().trim().min(1).max(max);

export const PairDecision = z
  .object({
    pair_id: text(64),
    tp_product_id: text(64),
    // undo appends a row; the latest row per product wins, so the log keeps both.
    decision: z.enum(['approve', 'reject', 'fair_match', 'undo']),
    // Rejections for fit, format or dose move the product to development opportunities. Stay reasons only reject.
    reason: z
      .enum([
        'Not a fair match',
        'Different format',
        'Different dose or ingredient',
        'Shopper would not switch',
        'Vendor relationship',
      ])
      .optional(),
    own_product_id: z.string().max(64).optional(),
  })
  .refine((v) => v.decision !== 'reject' || v.reason !== undefined, { message: 'reason is required for reject' });

export const OpportunityDecision = z.object({
  opp_key: text(200),
  decision: z.enum(['shortlist', 'watch', 'pass', 'undo']),
  note: z.string().trim().max(2000).default(''),
});

export const LotDecision = z
  .object({
    lot_id: text(64),
    action: z.enum(['Transfer', 'Promote in stores', 'Mark down', 'Leave as is', 'Undo']),
    target_dc: z.string().trim().max(64).optional(),
    reason: z.string().trim().max(400).optional(),
  })
  .refine((v) => v.action !== 'Transfer' || (v.target_dc !== undefined && v.target_dc.length > 0), {
    message: 'target_dc is required for Transfer',
  });

export const OWNER_TEAMS = ['Space planning', 'Product development', 'DC operations'] as const;

export const HandoffNote = z.object({
  scope_key: text(200),
  owner_team: z.enum(OWNER_TEAMS),
  text: text(400),
});
