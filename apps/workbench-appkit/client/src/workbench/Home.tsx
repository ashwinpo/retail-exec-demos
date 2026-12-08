import { useState } from 'react';
import { useDataLabel } from './dataLabel';
import { useGenieScope, useOpenGenie } from './genieContext';
import { setFocusCategory } from './focus';
import { Bubble } from './charts/Bubble';
import { Dumbbell } from './charts/Dumbbell';
import { dateLabel, fmtNum, fmtPct, todayLabel } from './format';
import { QueueCard } from './QueueCard';
import type { Model } from './types';

interface Props {
  model: Model;
}

export function Home({ model }: Props) {
  const [sel, setSel] = useState<string | null>(null);
  const dataLabel = useDataLabel();
  const selCat = sel ? model.categories.find((x) => x.category_name === sel) : undefined;
  const selSwaps = sel ? model.swaps.filter((s) => s.category_name === sel).length : 0;
  const selGaps = sel ? model.groups.filter((g) => g.products.some((p) => p.category_name === sel)).length : 0;
  const openGenie = useOpenGenie();
  useGenieScope(
    selCat ? { kind: 'category', category: selCat, swapCount: selSwaps, opportunityCount: selGaps } : null
  );
  const c = model.counts;
  const top = model.fastest.filter((x) => x.opportunity).slice(0, 2);
  const topNames = top.map((x) => x.category_name).join(' and ');
  const topGrowth = top.map((x) => fmtPct(x.growth_pct).replace('+', '')).join(' and ');
  const topShare = top.map((x) => `${fmtNum(x.our_share_pct)}%`).join(' and ');
  const behind = model.dumbbell.filter((r) => r.other_growth_pct - r.our_growth_pct >= 3).map((r) => r.category_name);
  const listNames = (xs: string[]) =>
    xs.length < 2 ? xs.join('') : `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`;
  const capTitle = behind.length
    ? behind.length <= 2
      ? `Other brands are outgrowing ours in ${listNames(behind)}`
      : `Other brands are outgrowing ours in ${behind.length} of the ${model.dumbbell.length} fastest categories`
    : 'Our brands are keeping pace in the fastest categories';

  return (
    <>
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-end', gap: 16 }}>
        <div>
          <div className="kicker" style={{ color: 'var(--mute)' }}>
            {`${todayLabel()} · Assortment and science`}
          </div>
          <h1>Where our brands can win next</h1>
          <p style={{ color: 'var(--ink2)', marginTop: 4 }}>
            AI judged the top-selling other-brand products against ours. Here is where that leaves us, and what is
            waiting for a decision.
          </p>
        </div>
        <div style={{ fontSize: 12, color: 'var(--mute)', whiteSpace: 'nowrap' }}>
          {`Data as of ${dateLabel(model.kpi.asof)}`}
        </div>
      </div>

      <div className="duo">
        <div className="card chartc">
          <div className="kicker" style={{ color: 'var(--mute)' }}>
            Where growth is
          </div>
          <h2>The fastest-growing categories are where our share is lowest</h2>
          <div className="s2">
            Each bubble is a category, sized by sales.{' '}
            <span style={{ color: 'var(--red)', fontWeight: 600 }}>Shaded: growing fast, our share low.</span>
          </div>
          <Bubble rows={model.bubble} dark={false} selected={sel} onSelect={setSel} />
          {selCat ? (
            <div className="selbar">
              <div>
                <b>{selCat.category_name}</b>
                {` grew ${fmtPct(selCat.growth_pct)} and our brands hold ${fmtNum(selCat.our_share_pct)}% of its sales. `}
                {`${selSwaps} ${selSwaps === 1 ? 'swap' : 'swaps'} and ${selGaps} development ${selGaps === 1 ? 'opportunity' : 'opportunities'} to review.`}
              </div>
              <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
                <button type="button" className="btn ask" onClick={openGenie}>
                  Ask about this
                </button>
                {selSwaps > 0 ? (
                  <a className="btn" href="#swaps" onClick={() => setFocusCategory(selCat.category_name)}>
                    {`Review ${selSwaps} ${selSwaps === 1 ? 'swap' : 'swaps'}`}
                  </a>
                ) : null}
                <button type="button" className="btn" onClick={() => setSel(null)}>
                  Clear
                </button>
              </div>
            </div>
          ) : (
            <div className="cap" style={{ marginTop: 6 }}>
              Hover a bubble for its numbers. Click to select it and see what is waiting in that category.
            </div>
          )}
        </div>
        <div className="card chartc">
          <div className="kicker" style={{ color: 'var(--mute)' }}>
            Who is capturing it
          </div>
          <h2>{capTitle}</h2>
          <div className="s2">
            Sales growth vs last year, our brands vs other brands, in the six fastest categories.
          </div>
          <Dumbbell rows={model.dumbbell} selected={sel} />
        </div>
      </div>

      <div className="qlabel">
        <div>
          <div className="kicker" style={{ color: 'var(--mute)' }}>
            What needs a person
          </div>
          <h2>Your review queues</h2>
        </div>
        <span style={{ fontSize: 13, color: 'var(--mute)' }}>
          Each decision is one row, saved the moment you make it.
        </span>
      </div>
      <div className="queues" style={{ marginTop: 10 }}>
        <QueueCard
          kind="swaps"
          title="Product swaps"
          count={c.swaps}
          unit="swaps"
          decided={c.swapsDecided}
          what="Other-brand products where one of ours could serve the same shopper"
          why={
            top.length ? (
              <>
                <b>{topNames}</b> grew {topGrowth} this year. Our brands hold {topShare} of their sales.
              </>
            ) : (
              'No category growth in the data yet.'
            )
          }
          out="Approved swaps → table for Growth"
        />
        <QueueCard
          kind="gaps"
          title="Development opportunities"
          count={c.gapOpps}
          unit="opportunities"
          decided={c.gapsDecided}
          what="Top sellers with no fair GNC alternative"
          why={
            <>
              <b>{`${fmtNum(c.gapProducts)} products`}</b> have no fair GNC alternative yet. Check the closest
              candidates, then shortlist, watch or pass.
            </>
          }
          out="Shortlist → development_shortlist"
        />
        <QueueCard
          kind="lots"
          title="Expiring lots"
          count={c.lots}
          unit="lots"
          decided={c.lotsDecided}
          what="Distribution-centre lots likely to expire unsold"
          why={
            <>
              <b>{`${fmtNum(model.kpi.lot_units_at_risk)} units`}</b> projected to go unsold before expiry; two centres
              hold {model.topTwoLotShare}% of them.
            </>
          }
          out="Chosen actions → Supply Chain proposals"
        />
      </div>

      <p className="foot">
        Numbers are SQL over governed tables. AI does two jobs: suggests product swaps and sorts products by shopper
        need. Every decision is a row in Lakebase with your name on it. {dataLabel ? `${dataLabel}.` : ''}
      </p>
    </>
  );
}
