export type Row = Record<string, unknown>;

export type QueueKind = 'swaps' | 'gaps' | 'lots';
export type Page = 'home' | QueueKind;
export type PairKind = 'approve' | 'reject' | 'fair_match';
export type OppKind = 'shortlist' | 'watch' | 'pass';
export type LotAction = 'Transfer' | 'Promote in stores' | 'Mark down' | 'Leave as is';

export interface Kpi {
  active_products: number;
  checked_products: number;
  swap_candidates: number;
  strong_matches: number;
  gap_products: number;
  opportunities: number;
  lots: number;
  lot_units_at_risk: number;
  lots_sellable_elsewhere: number;
  unflagged_gnc_products: number;
  tagged_products: number;
  opportunity_categories: number;
  asof: string;
}

export interface Category {
  category_name: string;
  net52: number;
  growth_pct: number;
  our_share_pct: number;
  our_growth_pct: number;
  other_growth_pct: number;
  opportunity: boolean;
  /** Category had prior-year sales, so growth is defined. */
  growth_ok: boolean;
  /** Both our brands and other brands had prior-year sales, so the split is defined. */
  split_ok: boolean;
  net_rank: number;
  growth_rank: number;
  chart_categories: number;
}

export interface SwapRow {
  pair_id: string;
  tp_product_id: string;
  tp_name: string;
  category_name: string;
  tp_form: string;
  tp_size: string | null;
  tp_price_band: string | null;
  tp_units52: number;
  tp_growth_pct: number;
  tp_share_pct: number | null;
  own_name: string;
  own_form: string | null;
  own_size: string | null;
  own_price_band: string | null;
  own_units52: number | null;
  own_growth_pct: number | null;
  own_share_pct: number | null;
  fit: string;
  judge_score: number | null;
  same_form: boolean;
  reason: string;
  reason_is_ai: boolean;
  margin_index: number | null;
  /** Margin % of each product in the category data. Negative means cost data looks wrong. */
  tp_margin_pct: number | null;
  own_margin_pct: number | null;
  own_product_id: string | null;
  tp_trend: number[] | null;
  own_trend: number[] | null;
}

export interface OppProduct {
  tp_product_id: string;
  product_name: string;
  brand_name: string;
  category_name: string;
  form: string;
  need: string;
  price_band: string;
  opp_key: string;
  gap: boolean;
  units52: number;
  growth_pct: number;
  months_ahead: number;
  cancel_key: string;
}

export interface OppRow {
  opp_key: string;
  own_margin_pct: number | null;
}

export interface Candidate {
  tp_product_id: string;
  pair_id: string;
  owned_product_id: string | null;
  owned_name: string;
  owned_brand: string;
  owned_form: string;
  owned_size: string;
  owned_price_band: string;
  judge_score: number;
  same_form: boolean;
  why: string;
  why_is_ai: boolean;
  rk: number;
}

export interface LotRow {
  lot_id: string;
  lot_number: string;
  product_name: string;
  category_name: string;
  dc: string;
  days: number;
  on_hand: number;
  /** Units per WEEK at the DC. */
  pace: number;
  /** Units per DAY at the DC (pace / 7). */
  pace_day: number;
  risk: string;
  transfer_to: string | null;
  suggested_action: string;
  target_dc_id: string | null;
  target_pace: number | null;
  target_days: number | null;
  here_days: number | null;
}

export interface CancelRow {
  subclass_key: string;
  theme: string;
  share_pct: number;
}

export interface PairDec {
  decision: PairKind;
  pair_id: string;
  reason: string | null;
  who: string;
  decided_at: string;
}

export interface OppDec {
  decision: OppKind;
  note: string;
  who: string;
  decided_at: string;
}

export interface LotDec {
  action: string;
  target_dc: string | null;
  who: string;
  decided_at: string;
}

export interface DecisionState {
  pairs: Record<string, PairDec>;
  opps: Record<string, OppDec>;
  lots: Record<string, LotDec>;
}

export interface ActivityRow {
  kind: 'pair' | 'opportunity' | 'lot';
  decision: string;
  detail: string | null;
  subject: string;
  who: string;
  decided_at: string;
}

export interface RawData {
  kpi: Kpi;
  categories: Category[];
  swaps: SwapRow[];
  oppProducts: OppProduct[];
  opps: OppRow[];
  candidates: Candidate[];
  lots: LotRow[];
  cancel: CancelRow[];
}

/** A swap row in the queue: a pairing run row, or a candidate promoted by an analyst. */
export interface SwapItem extends SwapRow {
  cancel_key: string;
  analyst: boolean;
  strong: boolean;
  decision: PairDec | null;
}

export interface OppGroup {
  key: string;
  title: string;
  need: string;
  form: string;
  band: string;
  sub: string;
  products: OppProduct[];
  count: number;
  units: number;
  growth: number;
  monthsAhead: number;
  margin: number | null;
  decision: OppDec | null;
}

export interface LotItem extends LotRow {
  decision: LotDec | null;
}

export interface NeedGrowth {
  need: string;
  growth: number;
}

export interface Counts {
  active: number;
  tagged: number;
  checked: number;
  swaps: number;
  strong: number;
  gapProducts: number;
  gapOpps: number;
  lots: number;
  shortlisted: number;
  swapsDecided: number;
  gapsDecided: number;
  lotsDecided: number;
}

export interface Model {
  kpi: Kpi;
  monthLabels: string[];
  categories: Category[];
  fastest: Category[];
  bubble: Category[];
  dumbbell: Category[];
  growthTable: Category[];
  needGrowth: NeedGrowth[];
  swaps: SwapItem[];
  groups: OppGroup[];
  lots: LotItem[];
  candidates: Record<string, Candidate[]>;
  cancel: CancelRow[];
  topTwoLotShare: number;
  counts: Counts;
}
