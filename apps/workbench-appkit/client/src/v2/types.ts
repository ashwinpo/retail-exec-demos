/** Workbench v2 (option B) model. Every number here comes from a *_snap table (docs/V2_CONTRACT.md). */

export type Row = Record<string, unknown>;

export interface Price {
  basis: string;
  label: string;
  gnc: number | null;
  other: number | null;
  covGnc: number;
  covOther: number;
  unitsGnc: number;
  unitsOther: number;
  belowGnc: number | null;
  belowOther: number | null;
  index: number | null;
  ok: boolean;
  reason: string | null;
}

export interface Deal {
  productId: string;
  productName: string;
  kind: string;
  code: string;
  scope: 'chain' | 'store';
  stores: number;
  start: string;
  end: string | null;
  depth: string;
  active: boolean;
}

export interface Segment {
  t: 'text' | 'claim' | 'go';
  why: string;
  v: string;
}

export interface Brief {
  doFirst: string;
  segments: Segment[];
  suggested: string[];
}

export interface Category {
  name: string;
  slug: string;
  net52: number;
  growth: number;
  share: number;
  ourGrowth: number;
  otherGrowth: number;
  growthOk: boolean;
  splitOk: boolean;
  /** A pick: one of the top ranked categories, highlighted on the chart and shown as a Start here tile. */
  focus: boolean;
  netRank: number;
  /** Pick order (1 = start here). Null when not picked. */
  rank: number | null;
  /** Rank among all eligible categories by growth going to other brands. Null when not eligible. */
  rankAll: number | null;
  eligible: boolean;
  inZone: boolean;
  onChart: boolean;
  pickOutsideZone: boolean;
  gainingShare: boolean;
  /** Other-brand net sales this year minus last year, USD. */
  gainUsd: number;
  gainUnits: number;
  shareChangePts: number | null;
  unitsAtStake: number;
  price: Price | null;
  deals: Deal[];
  brief: Brief | null;
}

export interface Attr {
  label: string;
  theirs: string;
  ours: string;
  state: 'same' | 'near' | 'diff' | 'better' | 'worse';
  note?: string;
}

export interface Theme {
  theme: string;
  share: number;
}

interface ItemBase {
  key: string;
  category: string;
  value: number;
}

export interface SwapItem extends ItemBase {
  kind: 'swap';
  pairId: string;
  tpId: string;
  ownId: string | null;
  strong: boolean;
  judge: number;
  tpBrand: string;
  tpName: string;
  tpUnitsMonth: number;
  tpGrowth: number;
  ownBrand: string;
  ownName: string;
  ownUnitsMonth: number;
  ownGrowth: number;
  reason: string;
  reasonIsAi: boolean;
  attrs: Attr[];
  pairPrice: { basisLabel: string; tp: number; own: number; tpUnits: number; ownUnits: number; ok: boolean } | null;
  marginPts: number | null;
  themes: Theme[];
  capture: number;
}

export interface GapItem extends ItemBase {
  kind: 'gap';
  tpId: string;
  tpBrand: string;
  tpName: string;
  unitsMonth: number;
  growth: number;
  closest: { brand: string; name: string; why: string } | null;
  attrs: Attr[];
  deals: Deal[];
  themes: Theme[];
}

export interface Centre {
  dc: string;
  units_per_wk: number;
  own_units: number;
  days_to_clear: number;
  ok: boolean;
}

export interface LotItem extends ItemBase {
  kind: 'lot';
  lotKey: string;
  lotNumber: string | null;
  productName: string;
  dc: string;
  onHand: number;
  unitsPerWk: number;
  daysToExpiry: number;
  daysHere: number | null;
  unsold: number;
  action: 'Transfer' | 'Mark down';
  markdownPct: number | null;
  target: string | null;
  reason: string;
  centres: Centre[];
  transitDays: number;
}

export type Item = SwapItem | GapItem | LotItem;
export type ItemKind = Item['kind'];

export interface Thresholds {
  /** Shaded zone: growth above (relative) or at least (fixed) this, GNC share below shareMax. */
  growthMin: number;
  shareMax: number;
  zoneMode: 'relative' | 'fixed';
  nZone: number;
  nEligible: number;
  topN: number;
  chartCategories: number;
  capture: number;
  transitDays: number;
  minCoveragePct: number;
}

export interface Model {
  asof: string;
  categories: Category[];
  bySlug: Map<string, Category>;
  items: Item[];
  homeBrief: Brief | null;
  thresholds: Thresholds;
  assertions: { id: string; severity: string; check: string; failures: number }[];
  dealsDropped: { why: string; n: number }[];
}

/** Current decision per item key, from Lakebase (latest row wins; undo clears). */
export interface Decision {
  value: string;
  reason?: string | null;
  target?: string | null;
  who: string;
  at: string;
}

export interface HandoffNote {
  id: number;
  scope: string;
  team: string;
  text: string;
  who: string;
  at: string;
}
