import type { Category, Item, LotItem, Price } from './types';

export const fmt = (x: number): string => Math.round(x).toLocaleString('en-US');
export const usd = (x: number): string => `$${x.toFixed(2)}`;
/** Signed whole percent with a real minus sign, for growth. */
export const sgn = (x: number): string => {
  const r = Math.round(x);
  return `${r > 0 ? '+' : r < 0 ? '−' : ''}${fmt(Math.abs(r))}%`;
};
/** Shares under 1% read as under 1%, never 0%. */
export const pct = (x: number): string => (x > 0 && x < 1 ? '<1%' : `${Math.round(x)}%`);
export const plural = (k: number, one: string, many = `${one}s`): string => `${fmt(k)} ${k === 1 ? one : many}`;

export function priceWord(p: Price): string {
  if (p.index === null) return 'not enough data';
  const d = Math.round(100 - p.index);
  if (Math.abs(d) < 3) return 'about the same';
  return d > 0 ? `${d}% lower` : `${-d}% higher`;
}

export const lotTitle = (l: LotItem): string => (l.lotNumber ? `Lot ${l.lotNumber}` : 'Lot with no lot number');

export function itemTitle(it: Item): string {
  if (it.kind === 'lot') return it.productName;
  return `${it.tpBrand} ${it.tpName}`.trim();
}

export function lotLabel(l: LotItem): string {
  if (l.action === 'Transfer' && l.target) return `Transfer to ${l.target}`;
  return `Mark down ${l.markdownPct ?? 25}%`;
}

export const lc1 = (t: string): string => t.charAt(0).toLowerCase() + t.slice(1);

/** Plain-words date for an ISO date string, for example 22 Nov 2026. */
export function day(iso: string | null | undefined): string {
  if (!iso) return '';
  const d = new Date(`${iso.slice(0, 10)}T12:00:00`);
  if (Number.isNaN(d.getTime())) return iso;
  return d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' });
}

export function topDeal(c: Category): { n: number; text: string | null } {
  const active = c.deals.filter((d) => d.active);
  if (!active.length) return { n: 0, text: null };
  const d = active[0];
  return { n: active.length, text: `${d.depth}${d.end ? `, ends ${day(d.end)}` : ', no end date'}` };
}

/** Dollars compact: $4.1M, $860K, $12K. */
export function money(x: number): string {
  const a = Math.abs(x);
  const sign = x < 0 ? '−' : '';
  if (a >= 1e6) return `${sign}$${(a / 1e6).toFixed(1)}M`;
  if (a >= 1e3) return `${sign}$${Math.round(a / 1e3)}K`;
  return `${sign}$${Math.round(a)}`;
}

/** Share change in points: share flat, share +2.3 pts, share -1.4 pts. */
export function sharePts(x: number | null): string {
  if (x === null) return 'share change n/a';
  if (Math.abs(x) < 0.5) return 'share flat';
  return `share ${x > 0 ? '+' : '−'}${Math.abs(x).toFixed(1)} pts`;
}
