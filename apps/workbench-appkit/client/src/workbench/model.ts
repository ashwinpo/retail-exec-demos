import { DUMBBELL_COUNT, FALLBACK_CHART_COUNT, GAP_REASONS } from './constants';
import { monthLabels } from './format';
import type {
  Candidate,
  Counts,
  DecisionState,
  LotDec,
  LotItem,
  LotRow,
  Model,
  NeedGrowth,
  OppDec,
  OppGroup,
  OppProduct,
  OppRow,
  PairDec,
  RawData,
  SwapItem,
  SwapRow,
} from './types';

export function isGapReason(reason: string | null | undefined): boolean {
  return !!reason && GAP_REASONS.includes(reason);
}

export function mode(values: string[]): string {
  const counts = new Map<string, number>();
  for (const v of values) counts.set(v, (counts.get(v) ?? 0) + 1);
  let best = '';
  let bestN = -1;
  for (const [v, count] of counts) {
    if (count > bestN) {
      best = v;
      bestN = count;
    }
  }
  return best;
}

export function weightedGrowth(items: { units: number; growth: number }[]): number {
  const units = items.reduce((a, i) => a + i.units, 0);
  if (units <= 0) return 0;
  return Math.round(items.reduce((a, i) => a + i.units * i.growth, 0) / units);
}

function swapFromRow(r: SwapRow, product: OppProduct | undefined, decision: PairDec | null): SwapItem {
  return {
    ...r,
    cancel_key: product?.cancel_key || `${r.category_name} · ${r.tp_form}`,
    analyst: false,
    strong: r.fit.startsWith('Same'),
    decision,
  };
}

/** A candidate the analyst promoted from an opportunity. Trend and share series are not in the candidate data. */
function swapFromCandidate(p: OppProduct, c: Candidate, decision: PairDec): SwapItem {
  return {
    pair_id: c.pair_id,
    tp_product_id: p.tp_product_id,
    tp_name: p.product_name,
    category_name: p.category_name,
    tp_form: p.form,
    tp_size: null,
    tp_price_band: p.price_band,
    tp_units52: p.units52,
    tp_growth_pct: p.growth_pct,
    tp_share_pct: null,
    own_name: c.owned_name,
    own_form: c.owned_form,
    own_size: c.owned_size,
    own_price_band: c.owned_price_band,
    own_units52: null,
    own_growth_pct: null,
    own_share_pct: null,
    fit: c.same_form ? 'Same use & format' : 'Close alternative',
    judge_score: c.judge_score,
    same_form: c.same_form,
    reason: `Confirmed as a fair match by an analyst, overruling the pairing run: ${c.why}`,
    reason_is_ai: c.why_is_ai,
    margin_index: null,
    tp_margin_pct: null,
    own_margin_pct: null,
    tp_trend: null,
    own_trend: null,
    own_product_id: c.owned_product_id,
    cancel_key: p.cancel_key,
    analyst: true,
    strong: c.same_form,
    decision,
  };
}

function groupOf(key: string, list: OppProduct[], row: OppRow | undefined, decision: OppDec | null): OppGroup {
  const byUnits = [...list].sort((a, b) => b.units52 - a.units52);
  const largest = byUnits[0];
  const form = mode(list.map((p) => p.form));
  return {
    key,
    title: `${largest.category_name} ${form.toLowerCase()}`,
    need: mode(list.map((p) => p.need)),
    form,
    band: mode(list.map((p) => p.price_band)),
    sub: largest.cancel_key,
    products: byUnits,
    count: list.length,
    units: list.reduce((a, p) => a + p.units52, 0),
    growth: weightedGrowth(list.map((p) => ({ units: p.units52, growth: p.growth_pct }))),
    monthsAhead: Math.min(...list.map((p) => p.months_ahead)),
    margin: row?.own_margin_pct ?? null,
    decision,
  };
}

function needGrowth(raw: RawData): NeedGrowth[] {
  const byNeed = new Map<string, OppProduct[]>();
  for (const p of raw.oppProducts) {
    byNeed.set(p.need, [...(byNeed.get(p.need) ?? []), p]);
  }
  return [...byNeed.entries()]
    .map(([need, list]) => ({
      need,
      growth: weightedGrowth(list.map((p) => ({ units: p.units52, growth: p.growth_pct }))),
    }))
    .sort((a, b) => b.growth - a.growth);
}

function topTwoLotShare(lots: LotRow[]): number {
  const byDc = new Map<string, number>();
  for (const l of lots) byDc.set(l.dc, (byDc.get(l.dc) ?? 0) + l.on_hand);
  const total = [...byDc.values()].reduce((a, v) => a + v, 0);
  if (total <= 0) return 0;
  const top = [...byDc.values()]
    .sort((a, b) => b - a)
    .slice(0, 2)
    .reduce((a, v) => a + v, 0);
  return Math.round((top / total) * 100);
}

/** Merge rules from the brief. Decisions are applied on top of the view rows. */
export function buildModel(raw: RawData, dec: DecisionState): Model {
  const productById = new Map(raw.oppProducts.map((p) => [p.tp_product_id, p] as const));
  const oppRowByKey = new Map(raw.opps.map((o) => [o.opp_key, o] as const));
  const candidateByPair = new Map(raw.candidates.map((c) => [c.pair_id, c] as const));
  const candidates: Record<string, Candidate[]> = {};
  for (const c of raw.candidates) {
    candidates[c.tp_product_id] = [...(candidates[c.tp_product_id] ?? []), c];
  }
  for (const list of Object.values(candidates)) list.sort((a, b) => a.rk - b.rk);

  const pairs = dec.pairs as Record<string, PairDec | undefined>;
  const fairIds = new Set(
    Object.entries(pairs)
      .filter(([, d]) => d?.decision === 'fair_match')
      .map(([tp]) => tp)
  );

  // Swap queue: pairing rows, minus gap rejections (those go to opportunities), plus analyst-promoted candidates.
  const swaps: SwapItem[] = [];
  for (const r of raw.swaps) {
    if (fairIds.has(r.tp_product_id)) continue;
    const d = pairs[r.tp_product_id] ?? null;
    if (d?.decision === 'reject' && isGapReason(d.reason)) continue;
    swaps.push(swapFromRow(r, productById.get(r.tp_product_id), d));
  }
  for (const [tp, d] of Object.entries(pairs)) {
    if (d?.decision !== 'fair_match') continue;
    const cand = candidateByPair.get(d.pair_id);
    const product = productById.get(tp);
    if (!cand || !product) continue;
    swaps.push(swapFromCandidate(product, cand, d));
  }

  // Opportunity queue: gap products, plus gap rejections, minus analyst-promoted products. Grouped by opp_key.
  const members = new Map<string, OppProduct[]>();
  for (const p of raw.oppProducts) {
    if (fairIds.has(p.tp_product_id)) continue;
    const d = pairs[p.tp_product_id];
    const movedIn = d?.decision === 'reject' && isGapReason(d.reason);
    if (!p.gap && !movedIn) continue;
    members.set(p.opp_key, [...(members.get(p.opp_key) ?? []), p]);
  }
  const oppDecisions = dec.opps as Record<string, OppDec | undefined>;
  const groups = [...members.entries()]
    .map(([key, list]) => groupOf(key, list, oppRowByKey.get(key), oppDecisions[key] ?? null))
    .sort((a, b) => b.units - a.units);

  const lotDecisions = dec.lots as Record<string, LotDec | undefined>;
  const lots: LotItem[] = raw.lots.map((l) => ({ ...l, decision: lotDecisions[l.lot_id] ?? null }));

  const chartCount = raw.categories[0]?.chart_categories || FALLBACK_CHART_COUNT;
  const chartSet = raw.categories
    .filter((c) => c.growth_ok)
    .sort((a, b) => a.net_rank - b.net_rank)
    .slice(0, chartCount);
  const byGrowth = [...chartSet].sort((a, b) => b.growth_pct - a.growth_pct);
  const counts: Counts = {
    active: raw.kpi.active_products,
    tagged: raw.kpi.tagged_products,
    checked: raw.kpi.checked_products,
    swaps: swaps.length,
    strong: swaps.filter((s) => s.strong).length,
    gapProducts: groups.reduce((a, g) => a + g.count, 0),
    gapOpps: groups.length,
    lots: lots.length,
    shortlisted: groups.filter((g) => g.decision?.decision === 'shortlist').length,
    swapsDecided: swaps.filter((s) => s.decision).length,
    gapsDecided: groups.filter((g) => g.decision).length,
    lotsDecided: lots.filter((l) => l.decision).length,
  };

  return {
    kpi: raw.kpi,
    monthLabels: monthLabels(raw.kpi.asof),
    categories: raw.categories,
    // One chart set drives the bubble, the dumbbell and every "fastest" line of copy. It is the top categories by
    // sales (chart_categories), so a tiny category with a huge growth figure cannot take over the charts or the text.
    // Categories without prior-year sales have no growth figure, so they stay out.
    bubble: chartSet,
    // Fastest first, within the chart set only.
    fastest: byGrowth,
    dumbbell: byGrowth.filter((c) => c.split_ok).slice(0, DUMBBELL_COUNT),
    growthTable: [...raw.categories].sort((a, b) => b.growth_pct - a.growth_pct),
    needGrowth: needGrowth(raw),
    swaps,
    groups,
    lots,
    candidates,
    cancel: raw.cancel,
    topTwoLotShare: topTwoLotShare(raw.lots),
    counts,
  };
}
