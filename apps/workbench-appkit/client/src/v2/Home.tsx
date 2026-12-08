import { useEffect, useState } from 'react';
import { BubbleChart } from './BubbleChart';
import { useV2 } from './ctx';
import { day, fmt, money, pct, plural, priceWord, sgn, sharePts } from './format';
import { GMark } from './GMark';
import { Thread } from './Thread';
import type { Category, Segment } from './types';
import type { WhyKey } from './why';

export function BriefText({ segments, cat }: { segments: Segment[]; cat: Category | null }) {
  const { showWhy, go, model } = useV2();
  return (
    <>
      {segments.map((s, i) => {
        if (s.t === 'text') return <span key={i}>{s.v}</span>;
        if (s.t === 'go') {
          const c = model.categories.find((x) => x.name === s.why);
          return (
            <span
              key={i}
              className="claim"
              role="link"
              tabIndex={0}
              onClick={() => c && go(`#/room/${c.slug}`)}
              onKeyDown={(e) => e.key === 'Enter' && c && go(`#/room/${c.slug}`)}
            >
              {s.v}
            </span>
          );
        }
        const [key, catName] = s.why.split('@');
        const target = catName ? (model.categories.find((x) => x.name === catName) ?? cat) : cat;
        return (
          <span
            key={i}
            className="claim"
            role="button"
            tabIndex={0}
            onClick={(e) => showWhy(key as WhyKey, e.currentTarget, target)}
            onKeyDown={(e) => e.key === 'Enter' && showWhy(key as WhyKey, e.currentTarget, target)}
          >
            {s.v}
          </span>
        );
      })}
    </>
  );
}

export function Home() {
  const { model, waiting, go, genie } = useV2();
  const [sel, setSel] = useState<string | null>(null);
  const { reset } = genie;
  useEffect(() => reset('home'), [reset]);
  const t = model.thresholds;
  const chart = model.categories.filter((c) => c.onChart);
  const start = model.categories
    .filter((c) => c.focus && c.rank !== null)
    .sort((a, c) => (a.rank ?? 99) - (c.rank ?? 99))
    .slice(0, 3);
  const nWait = (c: Category) => waiting((it) => it.category === c.name).length;
  const sw = waiting((it) => it.kind === 'swap');
  const gp = waiting((it) => it.kind === 'gap');
  const lt = waiting((it) => it.kind === 'lot');
  const sum = (a: typeof sw) => a.reduce((x, it) => x + it.value, 0);
  const brief = model.homeBrief;
  const zoneTxt =
    t.zoneMode === 'fixed'
      ? `growing ${Math.round(t.growthMin)}% or more, GNC share under ${Math.round(t.shareMax)}%`
      : `growing at least as fast as the typical category (${Math.round(t.growthMin)}%) with GNC share below the typical one (${Math.round(t.shareMax)}%)`;

  return (
    <section>
      <div className="page-hd">
        <div>
          <div className="eyebrow">Assortment</div>
          <h1>Where to act this week</h1>
          <div className="sub">Categories ranked by what GNC brands could win, and the decisions waiting in each.</div>
        </div>
        <div className="asof">
          {`Sales: 52 weeks to ${day(model.asof)}`}
          <br />
          Built from the snapshot tables · directional
        </div>
      </div>
      <div className="brief">
        <GMark />
        <div style={{ minWidth: 0, width: '100%' }}>
          <div className="who">
            Brief <span className="t">written from the snapshot tables at build time</span>
          </div>
          {brief ? (
            <p>
              <BriefText segments={brief.segments} cat={null} />
              {brief.doFirst ? <span> {brief.doFirst}</span> : null}
            </p>
          ) : (
            <p>Nothing to rank: no category with enough history added sales for other brands this year.</p>
          )}
          <div className="chips">
            {(brief?.suggested ?? []).map((q) => (
              <button
                key={q}
                type="button"
                className="chip"
                disabled={genie.streaming}
                onClick={() => genie.ask(q, { scope: 'home' })}
              >
                {q}
              </button>
            ))}
          </div>
          {genie.scope === 'home' && genie.recs.length ? (
            <div id="hThread" style={{ paddingLeft: 0 }}>
              <Thread fallback={[]} />
            </div>
          ) : null}
        </div>
      </div>

      <div className="home-grid">
        <div className="card chart-card">
          <h2>Most growing categories are where GNC brands are smallest</h2>
          <div className="guide">
            Each circle is a category, sized by sales. Right is faster growth. Lower is a smaller GNC share.{' '}
            {t.nZone > 0 || t.nEligible === 0 ? (
              <b>{`Shaded: ${zoneTxt}.`}</b>
            ) : (
              <b>No category is in the shaded zone this year.</b>
            )}{' '}
            {start.length
              ? `Red: the ${start.length === 1 ? 'top pick' : `top ${start.length}`}, ranked by growth going to other brands.`
              : 'Nothing is highlighted: no category added sales for other brands.'}
          </div>
          {chart.length >= 3 ? (
            <BubbleChart
              cats={chart}
              t={t}
              selected={sel}
              waiting={nWait}
              onSelect={(c) => {
                setSel(sel === c.slug ? null : c.slug);
              }}
            />
          ) : (
            <div className="empty">Fewer than three categories have enough sales history to chart.</div>
          )}
          {sel ? (
            <div className="srcline" style={{ marginTop: 6 }}>
              {(() => {
                const c = model.bySlug.get(sel);
                if (!c) return null;
                const k = nWait(c);
                return (
                  <>
                    {`${c.name}: ${sgn(c.growth)} growth, ${pct(c.share)} GNC share, ${k ? plural(k, 'decision') + ' waiting' : 'nothing waiting'}. `}
                    <button type="button" className="linkbtn" onClick={() => go(`#/room/${c.slug}`)}>
                      Open the category
                    </button>
                  </>
                );
              })()}
            </div>
          ) : null}
          {start.some((c) => c.pickOutsideZone) ? (
            <div className="srcline">
              {`Outside the shaded zone but ranked for its growth going to other brands: ${start
                .filter((c) => c.pickOutsideZone)
                .map((c) => c.name)
                .join(', ')}.`}
            </div>
          ) : null}
          <div className="srcline ev">
            {`Ranking: other-brand net sales this year minus last year (USD), halved when GNC share is already rising faster than the configured points. ${t.nEligible} categories clear the minimum prior-year base. Dollars mix price and volume: a category where other brands raised prices ranks higher than its units alone suggest. Source: wb_category_rank_snap.`}
          </div>
        </div>
        <div className="start">
          <h3>Start here</h3>
          <div className="tiles">
            {start.length ? (
              start.map((c, i) => (
                <button
                  key={c.slug}
                  type="button"
                  className={`tile ${sel === c.slug ? 'sel' : ''}`}
                  onClick={() => go(`#/room/${c.slug}`)}
                  onMouseEnter={() => setSel(c.slug)}
                  onMouseLeave={() => setSel(null)}
                >
                  <div className="t1">
                    <span className="rank">{i + 1}</span>
                    <span className="nm">{c.name}</span>
                    <span className="go">{`${nWait(c)} waiting →`}</span>
                  </div>
                  <div className="kp">
                    <div>
                      <b className="num">{sgn(c.growth)}</b>growth
                    </div>
                    <div>
                      <b className="num">{pct(c.share)}</b>
                      {`GNC ${sharePts(c.shareChangePts)}`}
                    </div>
                    <div>
                      {c.price?.ok ? (
                        <>
                          <b className="num">{priceWord(c.price)}</b>
                          {`our price ${c.price.label}`}
                        </>
                      ) : (
                        <>
                          <b className="na">Not enough data</b>
                          {`price ${c.price?.label ?? ''}`}
                        </>
                      )}
                    </div>
                  </div>
                  <div className="val">
                    Other brands added <b className="num">{`${money(c.gainUsd)} in sales`}</b>
                    {` (${c.gainUnits >= 0 ? '+' : '−'}${fmt(Math.abs(c.gainUnits))} units) over the year.`}
                    {c.gainingShare ? (
                      <span className="tag-gain"> Already gaining share here, so it ranks lower.</span>
                    ) : null}
                    {c.pickOutsideZone ? <span className="tag-gain"> Outside the shaded zone.</span> : null}
                  </div>
                </button>
              ))
            ) : (
              <div className="card empty">
                Nothing to rank: no category with enough history added sales for other brands this year.
              </div>
            )}
          </div>
        </div>
      </div>

      <div className="qstrip">
        {(
          [
            ['swap', 'Swaps', sw.length, `est. +${fmt(sum(sw))} units a month to GNC brands`, 'var(--red)'],
            ['gap', 'Gaps', gp.length, `${fmt(sum(gp))} units a month with no fair GNC alternative`, '#2D6470'],
            ['lot', 'Expiring lots', lt.length, `${fmt(sum(lt))} units projected unsold`, 'var(--amber)'],
          ] as const
        ).map(([k, l, nn, desc, col]) => (
          <a key={k} className="card q" href={`#/queues/${k}`}>
            <span className="bar" style={{ background: col }} />
            <span className="n num">{nn}</span>
            <span>
              <div className="l">{l}</div>
              <div className="d">{nn ? desc : 'Nothing waiting'}</div>
            </span>
            <span className="arrow">→</span>
          </a>
        ))}
      </div>
      <div className="foot-note">Estimates use the assumptions shown under each value. Units, not dollars.</div>
    </section>
  );
}
