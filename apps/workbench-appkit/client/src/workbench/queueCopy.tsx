import type { ReactNode } from 'react';
import { fmtNum, fmtPct } from './format';
import type { Model, QueueKind } from './types';

export interface QueueCopy {
  title: string;
  head: string;
  ctx: string;
  facts: [string, string][];
  rec: ReactNode;
  use: ReactNode;
  track: string;
}

export function queueCopy(kind: QueueKind, m: Model): QueueCopy {
  const c = m.counts;
  const top = m.fastest[0];
  if (kind === 'swaps') {
    return {
      title: 'Product swaps',
      head: `${fmtNum(c.swaps)} other-brand products with a GNC alternative`,
      ctx: 'Each row is a top-selling other-brand product, paired with our closest product. The AI suggested the pair; you confirm it is a fair alternative for that shopper. A rejection for format, dose or fit moves the product into development opportunities.',
      facts: [
        [fmtNum(c.swaps), 'to review'],
        [top ? fmtPct(top.growth_pct) : 'n/a', top ? `${top.category_name.toLowerCase()} growth` : 'growth'],
        [fmtNum(c.strong), 'strong matches'],
      ],
      rec: (
        <>
          One row in <code>review_pair</code> (Lakebase): pair, your decision, reason, time.
        </>
      ),
      use: (
        <>
          Approved pairs land in <code>approved_swaps</code>. Growth builds audiences from them in Bloomreach (outside
          this app).
        </>
      ),
      track: 'Swaps approved, and our share of each category, weekly.',
    };
  }
  if (kind === 'gaps') {
    return {
      title: 'Development opportunities',
      head: `${fmtNum(c.gapProducts)} top sellers with no fair GNC alternative, in ${fmtNum(c.gapOpps)} opportunities`,
      ctx: 'Each row is an opportunity: a group of other-brand products with the same need, form and price-per-serving band. Demand is real; GNC has no fair product for it. Shortlist the ones worth developing, watch the ones that need another quarter, or pass.',
      facts: [
        [fmtNum(c.gapProducts), 'products'],
        [fmtNum(c.gapOpps), 'opportunities'],
        [fmtNum(c.shortlisted), 'shortlisted'],
      ],
      rec: (
        <>
          One row in <code>development_shortlist</code> (Lakebase): opportunity, decision, your note, time.
        </>
      ),
      use: (
        <>
          Product development reviews the shortlist. A GNC launch of the same need and form appears in Swaps on the next
          pairing run.
        </>
      ),
      track: 'Shortlisted opportunities, and launches that closed a gap.',
    };
  }
  return {
    title: 'Expiring lots',
    head: `${fmtNum(c.lots)} lots likely to expire unsold`,
    ctx: 'Each row is a lot that will not sell before it expires where it sits. The rule suggests an action from selling pace at each centre; you choose.',
    facts: [
      [fmtNum(c.lots), 'lots to decide'],
      [fmtNum(m.kpi.lot_units_at_risk), 'units at risk'],
      [fmtNum(m.kpi.lots_sellable_elsewhere), 'could sell elsewhere'],
    ],
    rec: (
      <>
        One row in <code>proposed_action</code> (Lakebase): lot, action, target centre, your name.
      </>
    ),
    use: <>Supply Chain executes transfers in the warehouse system. Promotions go to Merchandising planning.</>,
    track: 'Actions proposed vs executed, and units sold before expiry.',
  };
}
