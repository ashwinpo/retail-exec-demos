import type {
  ActivityRow,
  Candidate,
  Category,
  CancelRow,
  DecisionState,
  Kpi,
  LotDec,
  LotRow,
  OppDec,
  OppKind,
  OppProduct,
  OppRow,
  PairDec,
  PairKind,
  RawData,
  Row,
  SwapRow,
} from './types';

// The analytics endpoint may return numbers or strings, and nullable columns may arrive as null.
const s = (v: unknown): string =>
  typeof v === 'string' ? v : typeof v === 'number' || typeof v === 'boolean' ? String(v) : '';
const sn = (v: unknown): string | null => {
  const out = s(v);
  return out === '' ? null : out;
};
const n = (v: unknown): number => Number(v ?? 0);
const nn = (v: unknown): number | null => (v === null || v === undefined || v === '' ? null : Number(v));
const b = (v: unknown): boolean => v === true || v === 'true' || v === 't' || v === 1 || v === '1';

function series(v: unknown): number[] | null {
  let parsed: unknown = v;
  if (typeof v === 'string') {
    try {
      parsed = JSON.parse(v) as unknown;
    } catch {
      return null;
    }
  }
  return Array.isArray(parsed) ? (parsed as unknown[]).map((e) => Number(e)) : null;
}

function toKpi(rows: Row[]): Kpi {
  const r: Row = rows[0] ?? {};
  return {
    active_products: n(r.active_products),
    checked_products: n(r.checked_products),
    swap_candidates: n(r.swap_candidates),
    strong_matches: n(r.strong_matches),
    gap_products: n(r.gap_products),
    opportunities: n(r.opportunities),
    lots: n(r.lots),
    lot_units_at_risk: n(r.lot_units_at_risk),
    lots_sellable_elsewhere: n(r.lots_sellable_elsewhere),
    unflagged_gnc_products: n(r.unflagged_gnc_products),
    tagged_products: n(r.tagged_products),
    opportunity_categories: n(r.opportunity_categories),
    asof: s(r.asof),
  };
}

function toCategory(r: Row): Category {
  return {
    category_name: s(r.category_name),
    net52: n(r.net52),
    growth_pct: n(r.growth_pct),
    our_share_pct: n(r.our_share_pct),
    our_growth_pct: n(r.our_growth_pct),
    other_growth_pct: n(r.other_growth_pct),
    opportunity: b(r.opportunity),
    growth_ok: b(r.growth_ok),
    split_ok: b(r.split_ok),
    net_rank: n(r.net_rank),
    growth_rank: n(r.growth_rank),
    chart_categories: n(r.chart_categories),
  };
}

function toSwap(r: Row): SwapRow {
  return {
    pair_id: s(r.pair_id),
    tp_product_id: s(r.tp_product_id),
    tp_name: s(r.tp_name),
    category_name: s(r.category_name),
    tp_form: s(r.tp_form),
    tp_size: sn(r.tp_size),
    tp_price_band: sn(r.tp_price_band),
    tp_units52: n(r.tp_units52),
    tp_growth_pct: n(r.tp_growth_pct),
    tp_share_pct: nn(r.tp_share_pct),
    own_name: s(r.own_name),
    own_form: sn(r.own_form_name),
    own_size: sn(r.own_size),
    own_price_band: sn(r.own_price_band),
    own_units52: nn(r.own_units52),
    own_growth_pct: nn(r.own_growth_pct),
    own_share_pct: nn(r.own_share_pct),
    fit: s(r.fit),
    judge_score: nn(r.judge_score),
    same_form: b(r.same_form),
    reason: s(r.reason),
    reason_is_ai: b(r.reason_is_ai),
    margin_index: nn(r.margin_index),
    tp_margin_pct: nn(r.tp_margin_pct),
    own_margin_pct: nn(r.own_margin_pct),
    own_product_id: sn(r.own_product_id),
    tp_trend: series(r.tp_trend),
    own_trend: series(r.own_trend),
  };
}

function toOppProduct(r: Row): OppProduct {
  return {
    tp_product_id: s(r.tp_product_id),
    product_name: s(r.product_name),
    brand_name: s(r.brand_name),
    category_name: s(r.category_name),
    form: s(r.form),
    need: s(r.need),
    price_band: s(r.price_band),
    opp_key: s(r.opp_key),
    gap: b(r.gap),
    units52: n(r.units52),
    growth_pct: n(r.growth_pct),
    months_ahead: n(r.months_ahead),
    cancel_key: s(r.cancel_key),
  };
}

function toOpp(r: Row): OppRow {
  return { opp_key: s(r.opp_key), own_margin_pct: nn(r.own_margin_pct) };
}

function toCandidate(r: Row): Candidate {
  return {
    tp_product_id: s(r.tp_product_id),
    pair_id: s(r.pair_id),
    owned_product_id: sn(r.owned_product_id),
    owned_name: s(r.owned_name),
    owned_brand: s(r.owned_brand),
    owned_form: s(r.owned_form),
    owned_size: s(r.owned_size),
    owned_price_band: s(r.owned_price_band),
    judge_score: n(r.judge_score),
    same_form: b(r.same_form),
    why: s(r.why),
    why_is_ai: b(r.why_is_ai),
    rk: n(r.rk),
  };
}

function toLot(r: Row): LotRow {
  return {
    lot_id: s(r.lot_id),
    lot_number: s(r.lot_number),
    product_name: s(r.product_name),
    category_name: s(r.category_name),
    dc: s(r.dc),
    days: n(r.days),
    on_hand: n(r.on_hand),
    pace: n(r.pace),
    pace_day: n(r.pace) / 7,
    risk: s(r.risk),
    transfer_to: sn(r.transfer_to),
    suggested_action: s(r.suggested_action),
    target_dc_id: sn(r.target_dc_id),
    target_pace: nn(r.target_pace),
    target_days: nn(r.target_days),
    // pace is per week. Days to sell at this DC = on hand / (pace / 7). Recomputed here, so an old snapshot cannot mislead.
    here_days: n(r.pace) > 0 ? n(r.on_hand) / (n(r.pace) / 7) : null,
  };
}

function toCancel(r: Row): CancelRow {
  return { subclass_key: s(r.subclass_key), theme: s(r.theme), share_pct: n(r.share_pct) };
}

export function normalizeRaw(bag: Record<string, Row[] | undefined>): RawData {
  return {
    kpi: toKpi(bag.wb_kpi ?? []),
    categories: (bag.wb_category ?? []).map(toCategory),
    swaps: (bag.wb_swaps ?? []).map(toSwap),
    oppProducts: (bag.wb_opportunity_products ?? []).map(toOppProduct),
    opps: (bag.wb_opportunities ?? []).map(toOpp),
    candidates: (bag.wb_opportunity_candidates ?? []).map(toCandidate),
    lots: (bag.wb_lots ?? []).map(toLot),
    cancel: (bag.wb_cancel_mix ?? []).map(toCancel),
  };
}

const PAIR_KINDS: readonly string[] = ['approve', 'reject', 'fair_match'];
const OPP_KINDS: readonly string[] = ['shortlist', 'watch', 'pass'];

export function toDecisionState(pairs: Row[], opps: Row[], lots: Row[]): DecisionState {
  const out: DecisionState = { pairs: {}, opps: {}, lots: {} };
  for (const r of pairs) {
    const decision = s(r.decision);
    if (!PAIR_KINDS.includes(decision)) continue;
    const dec: PairDec = {
      decision: decision as PairKind,
      pair_id: s(r.pair_id),
      reason: sn(r.reason),
      who: s(r.who),
      decided_at: s(r.decided_at),
    };
    out.pairs[s(r.tp_product_id)] = dec;
  }
  for (const r of opps) {
    const decision = s(r.decision);
    if (!OPP_KINDS.includes(decision)) continue;
    const dec: OppDec = {
      decision: decision as OppKind,
      note: s(r.note),
      who: s(r.who),
      decided_at: s(r.decided_at),
    };
    out.opps[s(r.opp_key)] = dec;
  }
  for (const r of lots) {
    const dec: LotDec = {
      action: s(r.action),
      target_dc: sn(r.target_dc),
      who: s(r.who),
      decided_at: s(r.decided_at),
    };
    out.lots[s(r.lot_id)] = dec;
  }
  return out;
}

export function toActivity(rows: Row[]): ActivityRow[] {
  return rows.map((r) => {
    const kind = s(r.kind);
    return {
      kind: kind === 'opportunity' || kind === 'lot' ? kind : 'pair',
      decision: s(r.decision),
      detail: sn(r.detail),
      subject: s(r.subject),
      who: s(r.who),
      decided_at: s(r.decided_at),
    };
  });
}
