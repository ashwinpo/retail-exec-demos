import type {
  Attr,
  Brief,
  Category,
  Centre,
  Deal,
  GapItem,
  Item,
  LotItem,
  Model,
  Price,
  Row,
  Segment,
  SwapItem,
  Theme,
  Thresholds,
} from './types';

export const V2_KEYS = [
  'wb_kpi',
  'wb_category',
  'wb_category_price',
  'wb_category_rank',
  'wb_brief',
  'wb_swaps',
  'wb_pair_price',
  'wb_value',
  'wb_opportunity_products',
  'wb_opportunity_candidates',
  'wb_gap_deals',
  'wb_lot_plan',
  'wb_cancel_mix',
  'wb_threshold',
  'wb_assertion',
  'wb_deal_dropped',
] as const;
export type V2Key = (typeof V2_KEYS)[number];
export type RawV2 = Record<V2Key, Row[]>;

const n = (v: unknown): number => {
  const x = typeof v === 'number' ? v : Number(v);
  return Number.isFinite(x) ? x : 0;
};
const nn = (v: unknown): number | null => {
  if (v === null || v === undefined || v === '') return null;
  const x = typeof v === 'number' ? v : Number(v);
  return Number.isFinite(x) ? x : null;
};
const s = (v: unknown): string =>
  v === null || v === undefined
    ? ''
    : typeof v === 'string'
      ? v
      : typeof v === 'number' || typeof v === 'boolean'
        ? String(v)
        : JSON.stringify(v);
const b = (v: unknown): boolean => v === true || v === 'true' || v === 1;

function json<T>(v: unknown, fallback: T): T {
  if (Array.isArray(v)) return v as T;
  if (typeof v !== 'string' || !v) return fallback;
  try {
    return JSON.parse(v) as T;
  } catch {
    return fallback;
  }
}

export const slugOf = (name: string): string =>
  name
    .toLowerCase()
    .replace(/&/g, 'and')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');

/** Drops a leading brand from a product name so the card shows brand and name once each. */
export function stripBrand(brand: string, name: string): string {
  if (brand && name.toLowerCase().startsWith(brand.toLowerCase() + ' ')) return name.slice(brand.length + 1);
  return name;
}

async function fetchRows(key: V2Key): Promise<Row[]> {
  const res = await fetch(`/api/wb/${key}`, { headers: { Accept: 'application/json' } });
  if (!res.ok) throw new Error(`${key} failed with ${res.status}`);
  const body = (await res.json()) as { rows?: Row[] };
  return body.rows ?? [];
}

/** Loading steps shown on the start screen, in the order a merchant would read them. */
export const LOAD_STEPS: { label: string; keys: V2Key[] }[] = [
  { label: 'Category growth and GNC brand share', keys: ['wb_kpi', 'wb_category', 'wb_category_rank', 'wb_threshold'] },
  { label: 'Price paid, ours vs other brands', keys: ['wb_category_price', 'wb_pair_price'] },
  { label: 'Swap candidates and matches', keys: ['wb_swaps', 'wb_value'] },
  { label: 'Gaps and other-brand deals', keys: ['wb_opportunity_products', 'wb_opportunity_candidates', 'wb_gap_deals', 'wb_deal_dropped'] },
  { label: 'Expiring stock and transfers', keys: ['wb_lot_plan'] },
  { label: 'Cancellation themes', keys: ['wb_cancel_mix'] },
  { label: 'Brief and data checks', keys: ['wb_brief', 'wb_assertion'] },
];

export async function loadRawV2(onDone?: (k: V2Key) => void): Promise<RawV2> {
  const entries = await Promise.all(
    V2_KEYS.map(async (k) => {
      const rows = await fetchRows(k);
      onDone?.(k);
      return [k, rows] as const;
    })
  );
  return Object.fromEntries(entries) as RawV2;
}

function toDeal(r: Row): Deal {
  return {
    productId: s(r.product_id),
    productName: s(r.product_name),
    kind: s(r.deal_kind_inferred),
    code: s(r.deal_code),
    scope: s(r.scope) === 'store' ? 'store' : 'chain',
    stores: n(r.stores_n),
    start: s(r.start_date),
    end: r.end_date ? s(r.end_date) : null,
    depth: s(r.depth_text),
    active: b(r.active_on_asof),
  };
}

function toBrief(r: Row | undefined): Brief | null {
  if (!r) return null;
  return {
    doFirst: s(r.do_first_text),
    segments: json<Segment[]>(r.segments_json, []),
    suggested: json<string[]>(r.suggested_json, []),
  };
}

function toPrice(r: Row | undefined): Price | null {
  if (!r) return null;
  return {
    basis: s(r.basis),
    label: s(r.basis_label),
    gnc: nn(r.gnc_median_usd_per_basis),
    other: nn(r.other_median_usd_per_basis),
    covGnc: n(r.gnc_basis_coverage_pct),
    covOther: n(r.other_basis_coverage_pct),
    unitsGnc: n(r.gnc_units_on_basis),
    unitsOther: n(r.other_units_on_basis),
    belowGnc: nn(r.gnc_below_list_pct),
    belowOther: nn(r.other_below_list_pct),
    index: nn(r.price_index_gnc_vs_other),
    ok: b(r.price_ok),
    reason: r.reason_if_not_ok ? s(r.reason_if_not_ok) : null,
  };
}

function themesFor(mix: Row[], category: string, form: string): Theme[] {
  const key = `${category} · ${form}`;
  return mix
    .filter((m) => s(m.subclass_key) === key)
    .map((m) => ({ theme: s(m.theme), share: n(m.share_pct) }))
    .sort((a, c) => c.share - a.share)
    .slice(0, 3);
}

const same = (a: string, c: string): Attr['state'] =>
  a.trim().toLowerCase() === c.trim().toLowerCase() ? 'same' : 'diff';

export function buildModel(raw: RawV2): Model {
  const thr = raw.wb_threshold[0] ?? {};
  const rk0 = raw.wb_category_rank[0] ?? {};
  const hasCuts = rk0.zone_growth_min_pct !== undefined && rk0.zone_growth_min_pct !== null;
  const zoneMode: Thresholds['zoneMode'] = s(rk0.zone_mode) === 'fixed' || !hasCuts ? 'fixed' : 'relative';
  const thresholds: Thresholds = {
    growthMin: hasCuts ? n(rk0.zone_growth_min_pct) : n(thr.opp_growth_min) || 10,
    shareMax: hasCuts ? n(rk0.zone_share_max_pct) : n(thr.opp_share_max) || 25,
    zoneMode,
    nZone: n(rk0.n_zone),
    nEligible: n(rk0.n_eligible),
    topN: n(rk0.top_n) || 3,
    chartCategories: n(thr.chart_categories) || 10,
    capture: n(thr.capture_rate) || 0.2,
    transitDays: n(thr.transit_days) || 5,
    minCoveragePct: n(thr.min_coverage_pct) || 30,
  };
  const value = new Map(raw.wb_value.map((r) => [s(r.item_key), n(r.value_units)]));
  const price = new Map(raw.wb_category_price.map((r) => [s(r.category_name), r]));
  const rank = new Map(raw.wb_category_rank.map((r) => [s(r.category_name), r]));
  const brief = new Map(raw.wb_brief.map((r) => [s(r.scope_key), r]));
  const deals = raw.wb_gap_deals.map((r) => ({ cat: s(r.category_name), d: toDeal(r) }));

  const categories: Category[] = raw.wb_category.map((r) => {
    const name = s(r.category_name);
    const rk = rank.get(name);
    return {
      name,
      slug: slugOf(name),
      net52: n(r.net52),
      growth: n(r.growth_pct),
      share: n(r.our_share_pct),
      ourGrowth: n(r.our_growth_pct),
      otherGrowth: n(r.other_growth_pct),
      growthOk: b(r.growth_ok),
      splitOk: b(r.split_ok),
      focus: rk && rk.pick_rank !== undefined ? b(rk.focus) : b(r.opportunity),
      netRank: n(r.net_rank),
      rank: rk && rk.pick_rank !== undefined ? nn(rk.pick_rank) : nn(rk?.rank_value),
      rankAll: nn(rk?.rank_value),
      eligible: rk && rk.eligible !== undefined ? b(rk.eligible) : b(r.growth_ok) && b(r.split_ok),
      inZone: rk && rk.in_zone !== undefined ? b(rk.in_zone) : b(r.opportunity),
      onChart:
        rk && rk.on_chart !== undefined
          ? b(rk.on_chart)
          : b(r.growth_ok) && b(r.split_ok) && n(r.net_rank) <= (n(thr.chart_categories) || 10),
      pickOutsideZone: b(rk?.pick_outside_zone),
      gainingShare: b(rk?.gaining_share),
      gainUsd: n(rk?.other_gain_usd),
      gainUnits: n(rk?.other_gain_units),
      shareChangePts: nn(rk?.share_change_pts ?? r.share_change_pts),
      unitsAtStake: n(rk?.other_units_per_month_at_stake),
      price: toPrice(price.get(name)),
      deals: deals.filter((x) => x.cat === name).map((x) => x.d),
      brief: toBrief(brief.get(name)),
    };
  });

  const pairPrice = new Map(raw.wb_pair_price.map((r) => [s(r.pair_id), r]));
  const swaps: SwapItem[] = raw.wb_swaps.map((r) => {
    const pp = pairPrice.get(s(r.pair_id));
    const tpBrand = s(r.tp_brand);
    const ownBrand = s(r.own_brand);
    const attrs: Attr[] = [
      { label: 'Form', theirs: s(r.tp_form), ours: s(r.own_form_name), state: same(s(r.tp_form), s(r.own_form_name)) },
      {
        label: 'Size',
        theirs: s(r.tp_size),
        ours: s(r.own_size),
        state: same(s(r.tp_size), s(r.own_size)) === 'same' ? 'same' : 'near',
      },
      { label: 'Need', theirs: s(r.need) || 'Not tagged', ours: s(r.need) || 'Not tagged', state: 'same' },
    ];
    const ppOk = pp ? b(pp.price_ok) : false;
    const tpP = pp ? nn(pp.tp_usd_per_basis) : null;
    const ownP = pp ? nn(pp.own_usd_per_basis) : null;
    return {
      kind: 'swap',
      key: `swap:${s(r.tp_product_id)}`,
      category: s(r.category_name),
      value: value.get(`swap:${s(r.tp_product_id)}`) ?? 0,
      pairId: s(r.pair_id),
      tpId: s(r.tp_product_id),
      ownId: pp ? s(pp.own_product_id) : null,
      strong: s(r.fit) === 'Same use & format',
      judge: n(r.judge_score),
      tpBrand,
      tpName: stripBrand(tpBrand, s(r.tp_name)),
      tpUnitsMonth: n(r.tp_units52) / 12,
      tpGrowth: n(r.tp_growth_pct),
      ownBrand,
      ownName: stripBrand(ownBrand, s(r.own_name)),
      ownUnitsMonth: n(r.own_units52) / 12,
      ownGrowth: n(r.own_growth_pct),
      reason: s(r.reason),
      reasonIsAi: b(r.reason_is_ai),
      attrs,
      pairPrice:
        pp && tpP !== null && ownP !== null
          ? {
              basisLabel: s(pp.basis_label),
              tp: tpP,
              own: ownP,
              tpUnits: n(pp.tp_units),
              ownUnits: n(pp.own_units),
              ok: ppOk,
            }
          : null,
      marginPts: pp ? nn(pp.margin_pts) : null,
      themes: themesFor(raw.wb_cancel_mix, s(r.category_name), s(r.tp_form)),
      capture: thresholds.capture,
    };
  });

  const closest = new Map<string, Row>();
  for (const c of raw.wb_opportunity_candidates) {
    const k = s(c.tp_product_id);
    const cur = closest.get(k);
    if (!cur || n(c.rk) < n(cur.rk)) closest.set(k, c);
  }
  // wb_opportunity_products holds every top other-brand seller; gap = true marks those with no fair GNC alternative.
  const gaps: GapItem[] = raw.wb_opportunity_products
    .filter((r) => b(r.gap))
    .map((r) => {
      const c = closest.get(s(r.tp_product_id));
      const brand = s(r.brand_name);
      const attrs: Attr[] = c
        ? [
            { label: 'Form', theirs: s(r.form), ours: s(c.owned_form), state: same(s(r.form), s(c.owned_form)) },
            {
              label: 'Price band',
              theirs: s(r.price_band),
              ours: s(c.owned_price_band),
              state: same(s(r.price_band), s(c.owned_price_band)) === 'same' ? 'same' : 'near',
            },
            { label: 'Need', theirs: s(r.need) || 'Not tagged', ours: s(r.need) || 'Not tagged', state: 'same' },
          ]
        : [];
      return {
        kind: 'gap',
        key: `gap:${s(r.tp_product_id)}`,
        category: s(r.category_name),
        value: value.get(`gap:${s(r.tp_product_id)}`) ?? 0,
        tpId: s(r.tp_product_id),
        tpBrand: brand,
        tpName: stripBrand(brand, s(r.product_name)),
        unitsMonth: n(r.units52) / 12,
        growth: n(r.growth_pct),
        closest: c
          ? { brand: s(c.owned_brand), name: stripBrand(s(c.owned_brand), s(c.owned_name)), why: s(c.why) }
          : null,
        attrs,
        deals: deals.filter((x) => x.d.productId === s(r.tp_product_id)).map((x) => x.d),
        themes: themesFor(raw.wb_cancel_mix, s(r.category_name), s(r.form)),
      };
    });

  const lots: LotItem[] = raw.wb_lot_plan.map((r) => ({
    kind: 'lot',
    key: `lot:${s(r.lot_key)}`,
    category: s(r.category_name),
    value: value.get(`lot:${s(r.lot_key)}`) ?? n(r.units_unsold_at_expiry),
    lotKey: s(r.lot_key),
    lotNumber: r.lot_number ? s(r.lot_number) : null,
    productName: s(r.product_name),
    dc: s(r.dc_name),
    onHand: n(r.on_hand_units),
    unitsPerWk: n(r.units_per_wk),
    daysToExpiry: n(r.days_to_expiry),
    daysHere: nn(r.days_on_hand_here),
    unsold: n(r.units_unsold_at_expiry),
    action: s(r.suggested_action) === 'Transfer' ? 'Transfer' : 'Mark down',
    markdownPct: nn(r.markdown_pct),
    target: r.target_dc ? s(r.target_dc) : null,
    reason: s(r.reason_text),
    centres: json<Centre[]>(r.centres_json, []),
    transitDays: n(r.transit_days) || thresholds.transitDays,
  }));

  const items: Item[] = [...swaps, ...gaps, ...lots];
  const kpi = raw.wb_kpi[0] ?? {};
  return {
    asof: s(kpi.asof),
    // One order everywhere: the ranked list first (growth going to other brands), then the rest by sales.
    categories: categories.sort(
      (a, c) => (a.rankAll ?? 1e9) - (c.rankAll ?? 1e9) || c.net52 - a.net52 || a.name.localeCompare(c.name)
    ),
    bySlug: new Map(categories.map((c) => [c.slug, c])),
    items,
    homeBrief: toBrief(brief.get('home')),
    thresholds,
    assertions: raw.wb_assertion.map((r) => ({
      id: s(r.id),
      severity: s(r.severity),
      check: s(r.check_name),
      failures: n(r.failures),
    })),
    dealsDropped: raw.wb_deal_dropped.map((r) => ({ why: s(r.dropped_because), n: n(r.deal_items) })),
  };
}
