import { day, fmt, money, pct, priceWord, sgn, sharePts, topDeal } from './format';
import type { Category, Thresholds } from './types';

export type WhyKey = 'growth' | 'share' | 'price' | 'below' | 'deals' | 'value' | 'units' | 'margin' | 'pace' | 'gain';

export interface WhyContent {
  title: string;
  what: string;
  base: string;
  source: string;
  sql: string;
  /** The live Genie question behind Ask Genie why. Null when the number is a definition, not a finding. */
  question: string | null;
}

/** Instant, precomputed explanation for a number. Every figure comes from the category's snapshot row. */
export function whyFor(key: WhyKey, c: Category | null, t: Thresholds, asof: string): WhyContent | null {
  const name = c?.name ?? 'this category';
  const p = c?.price ?? null;
  const asofTxt = asof ? day(asof) : 'the as-of date';
  switch (key) {
    case 'gain':
      return {
        title: `Growth going to other brands${c ? `, ${money(c.gainUsd)}` : ''}`,
        what: 'Other-brand net sales in the last 52 weeks minus the 52 weeks before. This is what ranks the categories: it is large when a category is big, growing and mostly other brands.',
        base: c
          ? `${c.name}: ${c.gainUnits >= 0 ? '+' : ''}${fmt(c.gainUnits)} other-brand units, GNC ${sharePts(c.shareChangePts)} on last year.${c.gainingShare ? ' GNC share is already rising fast here, so its rank weight is halved.' : ''} ${c.rankAll ? `Rank ${c.rankAll} of ${t.nEligible}.` : 'Not ranked.'} Dollars mix price and volume, so read it with the units.`
          : 'Dollars mix price and volume, so read it with the units.',
        source: 'wb_category_rank_snap',
        sql: 'SELECT other_gain_usd, other_gain_units, share_change_pts,\n  gaining_share, rank_value, pick_rank\nFROM wb_category_rank_snap\nWHERE category_name = :category',
        question: `Which other-brand products in ${name} added the most sales over the last 52 weeks?`,
      };
    case 'growth':
      return {
        title: `Category growth${c ? `, ${sgn(c.growth)}` : ''}`,
        what: 'Net sales in the last 52 weeks against the 52 weeks before, all brands.',
        base: `52 weeks to ${asofTxt}. GNC brands grew ${c ? sgn(c.ourGrowth) : 'n/a'}, other brands ${c ? sgn(c.otherGrowth) : 'n/a'}. A side is left out when its prior year is too small to compare.`,
        source: 'wb_category_snap',
        sql: 'SELECT growth_pct, our_growth_pct, other_growth_pct\nFROM wb_category_snap\nWHERE category_name = :category',
        question: `Why is ${name} growing, and which other-brand products drive it? Last 52 weeks.`,
      };
    case 'share':
      return {
        title: `GNC share${c ? `, ${pct(c.share)}` : ''}`,
        what: 'GNC brand net sales as a share of all net sales in the category, last 52 weeks.',
        base: 'GNC brands are products whose brand owner is GNC. Licensed brands count as other brands.',
        source: 'wb_category_snap',
        sql: 'SELECT our_share_pct\nFROM wb_category_snap\nWHERE category_name = :category',
        question: `How has GNC brand share of ${name} moved by month over the last 12 months?`,
      };
    case 'price':
      return {
        title: p ? `Price ${p.label}, ours against others` : 'Price',
        what: p
          ? `The median price paid ${p.label}, GNC brands against other brands. Medians, so a few odd prices do not move it.`
          : 'No price basis for this category.',
        base: !p
          ? 'No paid lines with a usable size in this category.'
          : p.ok
            ? `${priceWord(p)}: ${fmt(p.unitsGnc)} GNC units and ${fmt(p.unitsOther)} other-brand units. ${pct(p.covGnc)} of our units and ${pct(p.covOther)} of theirs are sold ${p.label}. Paid sale lines only: free units, returns, wholesale stores and odd prices are left out.`
            : `Not shown. ${p.reason ?? ''}. Below ${t.minCoveragePct}% a category median would mislead; use the pair prices on each swap.`,
        source: 'wb_category_price_snap',
        sql: 'SELECT gnc_median_usd_per_basis, other_median_usd_per_basis,\n  gnc_basis_coverage_pct, gnc_units_on_basis, price_ok\nFROM wb_category_price_snap\nWHERE category_name = :category',
        question: p
          ? `In ${name}, how does the median price paid ${p.label} for GNC brands compare with other brands, and is price why other brands are winning?`
          : null,
      };
    case 'below':
      return {
        title: 'Sold below list price',
        what: 'Share of units sold for less than the list price that applied on the day of the sale.',
        base: `List price comes from the price history, so a mid-year change is handled. Products with a $0 list price are left out.${p && p.belowGnc !== null ? ` GNC ${pct(p.belowGnc)}, other brands ${pct(p.belowOther ?? 0)}.` : ''}`,
        source: 'wb_category_price_snap',
        sql: 'sum(CASE WHEN unit_price_usd < list_price_usd_on_day\n  THEN units END) / sum(units) * 100 AS below_list_pct',
        question: `Which GNC products in ${name} sell furthest below list price, and is it promotions or markdowns?`,
      };
    case 'deals': {
      const d = c ? topDeal(c) : { n: 0, text: null };
      return {
        title: 'Other-brand deals running',
        what: `Promotions on other-brand products in ${name} live on the as-of date, chain-wide or in at least one store.`,
        base: `${d.n} running${d.text ? `; for example ${d.text}` : ''}. Killed and TEST events, items missing from the product master and events with bad dates are left out. Deal types are inferred from the deal code and need a merchant to confirm.`,
        source: 'wb_gap_deals_snap',
        sql: 'SELECT count(*) FROM wb_gap_deals_snap\nWHERE category_name = :category\n  AND active_on_asof',
        question: `How did GNC brand share in ${name} move while other-brand deals were running?`,
      };
    }
    case 'value':
      return {
        title: 'How value is estimated',
        what: `Swap: other-brand units a month, times the share of shoppers we assume would switch (${Math.round(t.capture * 100)}%). Gap: other-brand units a month with no fair GNC alternative. Lot: units projected unsold at expiry.`,
        base: 'Units, not dollars. These are estimates for ranking, not forecasts. The switch rate is a config value.',
        source: 'wb_value_snap',
        sql: 'units_per_month * capture_rate AS est_units_to_gnc_per_month',
        question: null,
      };
    case 'units':
      return {
        title: 'Units a month',
        what: 'Units of the other-brand product sold a month, last 52 weeks averaged.',
        base: 'All sale lines for the product, every channel.',
        source: 'wb_value_snap',
        sql: 'SELECT units_per_month FROM wb_value_snap\nWHERE item_key = :item',
        question: null,
      };
    case 'margin':
      return {
        title: 'Margin difference',
        what: 'How many more margin points we earn on our product than on theirs, on paid sale lines.',
        base: 'Hidden when either side has no cost or a margin at or below zero.',
        source: 'wb_pair_price_snap',
        sql: 'own_margin_pct - tp_margin_pct AS margin_pts',
        question: null,
      };
    case 'pace':
      return {
        title: 'Selling pace',
        what: 'Units this lot sells a week at this centre, its share of the centre pace over the last 8 weeks. Days on hand is units divided by the weekly pace, times 7.',
        base: `Pace is per week. Transfer is suggested only when the target clears its own stock plus the lot before expiry, after ${t.transitDays} days in transit.`,
        source: 'wb_lot_plan_snap',
        sql: 'on_hand_units / (units_per_wk / 7.0) AS days_on_hand_here',
        question: null,
      };
  }
}
