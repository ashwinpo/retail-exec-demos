import { useEffect, useState } from 'react';
import { Card } from './Cards';
import { useV2 } from './ctx';
import { fmt, pct, priceWord, sgn, topDeal, usd } from './format';
import { GMark } from './GMark';
import { BriefText } from './Home';
import { Thread } from './Thread';
import type { Category, ItemKind } from './types';
import type { WhyKey } from './why';

function W({ k, cat, children, cls = '' }: { k: WhyKey; cat: Category; children: React.ReactNode; cls?: string }) {
  const { showWhy } = useV2();
  return (
    <span
      className={`whyable ${cls}`}
      role="button"
      tabIndex={0}
      onClick={(e) => showWhy(k, e.currentTarget, cat)}
      onKeyDown={(e) => e.key === 'Enter' && showWhy(k, e.currentTarget, cat)}
    >
      {children}
    </span>
  );
}

function Info({ k, cat }: { k: WhyKey; cat: Category }) {
  const { showWhy } = useV2();
  return (
    <span
      className="info"
      role="button"
      tabIndex={0}
      aria-label="What this means"
      onClick={(e) => showWhy(k, e.currentTarget, cat)}
      onKeyDown={(e) => e.key === 'Enter' && showWhy(k, e.currentTarget, cat)}
    >
      i
    </span>
  );
}

const SECTIONS: [ItemKind, string, string, string][] = [
  [
    'swap',
    'Swaps',
    'Other-brand products where one of ours can serve the shopper',
    'No swaps waiting in this category.',
  ],
  [
    'gap',
    'Gaps',
    'Top sellers with no fair GNC alternative',
    'No gaps here: every top seller has a fair GNC alternative.',
  ],
  ['lot', 'Expiring lots', 'Our stock likely to expire unsold', 'No GNC lots at risk of expiring in this category.'],
];
const LOTS_SHOWN = 5;

export function Room({ slug }: { slug: string }) {
  const { model, genie, ev, d } = useV2();
  const c = model.bySlug.get(slug);
  const [draft, setDraft] = useState('');
  const [allLots, setAllLots] = useState(false);
  // null: automatic (open until the first question, then folded so the answer is in view).
  const [briefPick, setBriefPick] = useState<boolean | null>(null);
  const scope = c?.name ?? '';
  const { reset } = genie;

  useEffect(() => {
    if (scope) reset(scope);
  }, [scope, reset]);

  if (!c) {
    return (
      <div className="card empty">
        That category is not in the snapshot. <a href="#/home">Back to where to act</a>
      </div>
    );
  }
  const p = c.price;
  const td = topDeal(c);
  const items = model.items.filter((it) => it.category === c.name);
  const talking = genie.scope === c.name && genie.recs.length > 0;
  const briefOpen = briefPick ?? !talking;
  const setBriefOpen = (f: (o: boolean) => boolean) => setBriefPick(f(briefOpen));
  const mx = p && p.gnc !== null && p.other !== null ? Math.max(p.gnc, p.other) * 1.1 : 1;

  return (
    <section>
      <div className="crumb">
        <a href="#/home">Where to act</a> / Category
      </div>
      <div className="room-hd">
        <div>
          <h1>{c.name}</h1>
          <div className="kpis">
            <div className="kpi">
              <div className="k">Category growth</div>
              <div className="v num">
                <W k="growth" cat={c}>
                  {sgn(c.growth)}
                </W>
                <small>{`ours ${sgn(c.ourGrowth)}, theirs ${sgn(c.otherGrowth)}`}</small>
              </div>
            </div>
            <div className="kpi">
              <div className="k">GNC share</div>
              <div className="v num">
                <W k="share" cat={c}>
                  {pct(c.share)}
                </W>
              </div>
            </div>
            <div className="kpi">
              <div className="k">{`Our price ${p?.label ?? ''}`}</div>
              <div className="v num">
                {p?.ok ? (
                  <>
                    <W k="price" cat={c}>
                      {priceWord(p)}
                    </W>
                    <small>than other brands</small>
                  </>
                ) : (
                  <W k="price" cat={c} cls="na">
                    Not enough data
                  </W>
                )}
              </div>
            </div>
          </div>
        </div>
        <form
          className="ask"
          onSubmit={(e) => {
            e.preventDefault();
            genie.ask(draft, { typed: true, scope: c.name });
            setDraft('');
          }}
        >
          <GMark />
          <input
            aria-label="Ask Genie about this category"
            placeholder="Ask Genie about this category"
            value={draft}
            onChange={(e) => setDraft(e.target.value)}
          />
          <button type="submit" disabled={genie.streaming || !draft.trim()}>
            Ask
          </button>
        </form>
      </div>
      <div className="room-grid">
        <div>
          <div className="card pricestrip">
            <div>
              <div className="k">
                {`Median price paid ${p?.label ?? ''}`} <Info k="price" cat={c} />
              </div>
              {p?.ok && p.gnc !== null && p.other !== null ? (
                <>
                  <div className="pp">
                    <div className="row">
                      <span>GNC brands</span>
                      <span className="trk">
                        <span
                          className="fill"
                          style={{ display: 'block', width: `${(p.gnc / mx) * 100}%`, background: 'var(--red)' }}
                        />
                      </span>
                      <span className="v num">{usd(p.gnc)}</span>
                    </div>
                    <div className="row">
                      <span>Other brands</span>
                      <span className="trk">
                        <span
                          className="fill"
                          style={{ display: 'block', width: `${(p.other / mx) * 100}%`, background: 'var(--other)' }}
                        />
                      </span>
                      <span className="v num">{usd(p.other)}</span>
                    </div>
                  </div>
                  {ev ? (
                    <div className="cov">{`Basis covers ${pct(p.covGnc)} of our units, ${pct(p.covOther)} of theirs · ${fmt(p.unitsGnc)} and ${fmt(p.unitsOther)} units`}</div>
                  ) : null}
                  <div className="takeaway">
                    {(p.index ?? 100) < 97
                      ? 'We are cheaper, so price is not why our share is small.'
                      : (p.index ?? 100) <= 103
                        ? 'Price is close, so it does not explain the gap either way.'
                        : 'We are dearer here, so price may be part of the gap.'}
                  </div>
                </>
              ) : (
                <div className="thin">
                  <b>Not shown.</b> {p?.reason ?? 'No paid lines with a usable size.'}. A category median would mislead,
                  so use the pair prices on each swap.
                </div>
              )}
            </div>
            <div>
              <div className="k">
                Sold below list <Info k="below" cat={c} />
              </div>
              {p && p.belowGnc !== null ? (
                <>
                  <div className="big num">
                    <W k="below" cat={c}>
                      {pct(p.belowGnc)}
                    </W>{' '}
                    <span className="small">of our units</span>
                  </div>
                  <div className="small num">{`${pct(p.belowOther ?? 0)} for other brands`}</div>
                </>
              ) : (
                <div className="small">No list prices to compare.</div>
              )}
            </div>
            <div>
              <div className="k">
                Other-brand deals running <Info k="deals" cat={c} />
              </div>
              <div className="big num">
                <W k="deals" cat={c}>
                  {td.n}
                </W>
              </div>
              <div className="small">{td.text ? `For example: ${td.text}` : 'None running on the as-of date.'}</div>
            </div>
          </div>
          {SECTIONS.map(([k, label, desc, empty]) => {
            const all = items.filter((it) => it.kind === k).sort((a, b) => b.value - a.value);
            const shown = k === 'lot' && !allLots ? all.slice(0, LOTS_SHOWN) : all;
            const open = all.filter((it) => !d.dec[it.key]).length;
            return (
              <div key={k}>
                <div className="sec-hd">
                  <h3>{label}</h3>
                  <span className="c">{all.length ? `${open} waiting of ${all.length}` : '0'}</span>
                  <span className="r">{desc}</span>
                </div>
                {shown.length ? (
                  shown.map((it) => <Card key={it.key} it={it} />)
                ) : (
                  <div className="card empty-row">{empty}</div>
                )}
                {k === 'lot' && all.length > LOTS_SHOWN && !allLots ? (
                  <button
                    type="button"
                    className="btn ghost"
                    onClick={() => setAllLots(true)}
                  >{`Show all ${all.length} lots`}</button>
                ) : null}
              </div>
            );
          })}
        </div>
        <aside className="side">
          <div className={`card gpanel ${talking && !briefOpen ? 'talking' : ''}`}>
            <div className="brief" onClick={() => talking && setBriefOpen((o) => !o)}>
              <div style={{ width: '100%' }}>
                <div className="who">
                  <GMark />
                  Brief <span className="t">from the snapshot tables</span>
                  {talking ? (
                    <span style={{ marginLeft: 'auto', fontWeight: 500, textDecoration: 'underline' }}>
                      {briefOpen ? 'Hide brief' : 'Show brief'}
                    </span>
                  ) : null}
                </div>
                {c.brief && (briefOpen || !talking) ? (
                  <>
                    <p>
                      <b className="dofirst">{c.brief.doFirst}</b>
                      <BriefText segments={c.brief.segments} cat={c} />
                      <span className="asofline">Directional. Built from the snapshot, not certified figures.</span>
                    </p>
                    <div className="chips">
                      {c.brief.suggested.map((q) => (
                        <button
                          key={q}
                          type="button"
                          className="chip"
                          disabled={genie.streaming}
                          onClick={(e) => {
                            e.stopPropagation();
                            genie.ask(q, { scope: c.name });
                          }}
                        >
                          {q}
                        </button>
                      ))}
                    </div>
                  </>
                ) : null}
              </div>
            </div>
            {genie.scope === c.name ? (
              <div className="thread">
                <Thread fallback={c.brief?.suggested ?? []} />
              </div>
            ) : null}
          </div>
        </aside>
      </div>
    </section>
  );
}
