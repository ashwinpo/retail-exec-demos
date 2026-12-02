import type { ReactNode } from 'react';
import { Bubble } from './charts/Bubble';
import { Catalogue } from './charts/Catalogue';
import { NeedBars } from './charts/NeedBars';
import { CATALOGUE_SQUARES } from './constants';
import { fmtNum, fmtPct } from './format';
import type { Model } from './types';

export interface Slide {
  eyebrow: string;
  title: string;
  lede: string;
  stats: [string, string][];
  visTitle: string;
  vis: ReactNode;
  note: string;
}

function joinNames(xs: string[]): string {
  if (xs.length <= 1) return xs.join('');
  return `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`;
}

/** Five slides, copy from the prototype. Every number is read from the model. */
export function storySlides(m: Model): Slide[] {
  const c = m.counts;
  const top = m.fastest[0];
  const topSwaps = top ? m.swaps.filter((s) => s.category_name === top.category_name && s.margin_index !== null) : [];
  const avgMargin =
    topSwaps.length > 0 ? Math.round(topSwaps.reduce((a, s) => a + (s.margin_index ?? 0), 0) / topSwaps.length) : null;
  const pctConfident = c.active > 0 ? Math.round((c.tagged / c.active) * 100) : 0;
  const topNeeds = m.needGrowth.slice(0, 3);
  const marginClause =
    avgMargin === null
      ? ''
      : ` and our version earns ${fmtNum(Math.abs(avgMargin - 100))} points ${avgMargin >= 100 ? 'more' : 'less'} margin`;

  return [
    {
      eyebrow: 'Assortment and science · a working preview',
      title: 'Our catalogue, read in an afternoon.',
      lede: 'AI read every active product (name, description, category) and sorted each one by the shopper need it serves. The data foundation governs the tags, and Merchandising owns the list of needs.',
      stats: [
        [fmtNum(c.active), 'active products'],
        [`${pctConfident}%`, 'sorted with confidence'],
      ],
      visTitle: `Each square ≈ ${fmtNum(Math.round(c.active / CATALOGUE_SQUARES))} products`,
      vis: <Catalogue active={c.active} tagged={c.tagged} dark />,
      note: 'AI functions run inside the data platform: no data leaves, and every tag has a confidence score and a reason.',
    },
    {
      eyebrow: 'What shoppers are doing',
      title: 'Shoppers are moving toward needs, not categories.',
      lede: `Grouped by need instead of department, the growth is clear: ${joinNames(topNeeds.map((n) => n.need.toLowerCase()))} are rising fastest.`,
      stats: topNeeds.slice(0, 2).map((n) => [fmtPct(n.growth), n.need.toLowerCase()]),
      visTitle: 'Growth by shopper need, last 12 months',
      vis: <NeedBars rows={m.needGrowth} dark />,
      note: "Need states are a new lens on the same sales data. The definitions are Merchandising's to own and change.",
    },
    {
      eyebrow: 'Where our brands stand',
      title: 'The fastest-growing categories are where our share is lowest.',
      lede: top
        ? `${top.category_name} is ${top.growth_pct >= 0 ? 'up' : 'down'} ${fmtNum(Math.abs(top.growth_pct))}%${marginClause}, yet we hold ${fmtNum(top.our_share_pct)}% of sales. Other brands are taking the growth.`
        : 'No category growth in the data yet.',
      stats: top
        ? [
            [fmtPct(top.growth_pct), `${top.category_name.toLowerCase()} growth`],
            [`${fmtNum(top.our_share_pct)}%`, 'ours'],
            [avgMargin === null ? 'n/a' : fmtNum(avgMargin), 'our margin index'],
          ]
        : [],
      visTitle: 'Category growth vs our share',
      vis: <Bubble rows={m.bubble} dark />,
      note: 'Every number here is SQL over governed tables and metric views. No AI is involved in the figures.',
    },
    {
      eyebrow: 'What AI can and cannot decide',
      title: `AI found ${fmtNum(c.swaps)} swaps and ${fmtNum(c.gapProducts)} development opportunities.`,
      lede: 'It judged each top-selling other-brand product against ours. Where a fair GNC alternative exists it is a swap; where none does it is a development opportunity. Whether to act depends on vendor deals, promotions and what shoppers will accept. That judgement belongs to your team.',
      stats: [
        [fmtNum(c.checked), 'top sellers checked'],
        [fmtNum(c.swaps), 'GNC alternatives found'],
        [fmtNum(c.gapOpps), 'development opportunities'],
      ],
      visTitle: 'What is waiting for a person',
      vis: (
        <div className="pat">
          <div>
            <b>{`${fmtNum(c.swaps)} product swaps`}</b>Approve, or move a candidate in from development
          </div>
          <div>
            <b>{`${fmtNum(c.gapOpps)} development opportunities`}</b>Check the closest candidates, then shortlist, watch
            or pass
          </div>
          <div>
            <b>{`${fmtNum(c.lots)} expiring lots`}</b>Transfer, promote or mark down
          </div>
          <div>
            <b>Every decision</b>One row, your name, saved instantly
          </div>
        </div>
      ),
      note: 'People decide before anything changes. Decisions feed Growth, product development and Supply Chain through their existing systems.',
    },
    {
      eyebrow: 'One pattern, many uses',
      title: 'This is a pattern on the foundation, not a one-off app.',
      lede: 'The same pieces (governed data, AI that enriches the catalogue, a review queue, a recorded decision) work for any list your team works through.',
      stats: [],
      visTitle: 'The same pattern, other queues your team could run',
      vis: (
        <div className="pat">
          <div>
            <b>New product launches</b>13-week performance vs similar launches
          </div>
          <div>
            <b>Ingredient changes</b>Which products and stores are affected
          </div>
          <div>
            <b>Vendor scorecards</b>Fill rate and margin by vendor
          </div>
          <div>
            <b>Cancellation themes</b>Why subscribers leave, by subclass
          </div>
        </div>
      ),
      note: 'Which list matters most to your team is the question for the next 10 minutes.',
    },
  ];
}
