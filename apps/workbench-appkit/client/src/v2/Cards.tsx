import { useState } from 'react';
import { useV2 } from './ctx';
import { day, fmt, itemTitle, lc1, lotLabel, lotTitle, pct, sgn, usd } from './format';
import type { Attr, GapItem, Item, LotItem, SwapItem } from './types';

const GLYPH: Record<Attr['state'], string> = { same: '=', near: '≈', diff: '≠', better: '✓', worse: '!' };

function Why({
  k,
  children,
  cls = '',
}: {
  k: 'value' | 'units' | 'margin' | 'pace';
  children: React.ReactNode;
  cls?: string;
}) {
  const { showWhy } = useV2();
  return (
    <span
      className={`whyable ${cls}`}
      role="button"
      tabIndex={0}
      onClick={(e) => showWhy(k, e.currentTarget, null)}
      onKeyDown={(e) => {
        if (e.key === 'Enter') showWhy(k, e.currentTarget, null);
      }}
    >
      {children}
    </span>
  );
}

function askAbout(it: Item): string {
  // Questions the Genie space can answer from its tables (no customer-level data in the space).
  if (it.kind === 'swap')
    return `Is ${it.ownBrand} ${it.ownName} a fair swap for ${it.tpBrand} ${it.tpName}? Compare the fit, the price paid and the margin.`;
  if (it.kind === 'gap')
    return `How fast is ${it.tpBrand} ${it.tpName} growing, which GNC products in ${it.category} come closest, and what other-brand deals ran on it?`;
  return `For ${it.productName}, compare the weekly selling pace and stock at each DC, and say whether any DC can sell lot ${it.lotNumber ?? 'with no lot number'} at ${it.dc} before it expires.`;
}

const NEXT: Record<string, string> = {
  approve: 'Approved. Goes to space planning.',
  reject: 'Rejected. Goes to product development with your reason.',
  shortlist: 'Shortlisted. Goes to product development.',
  pass: 'Left for now. It stays in the queue.',
  Transfer: 'Transfer sent to DC operations.',
  'Mark down': 'Markdown sent to DC operations.',
  'Leave as is': 'Left for now. It stays in the queue.',
};

function DecidedRow({ it }: { it: Item }) {
  const { d } = useV2();
  const dec = d.dec[it.key];
  if (!dec) return null;
  const rej = ['reject', 'pass', 'Leave as is'].includes(dec.value);
  return (
    <div className="decided-row" style={{ display: 'flex' }}>
      <span className="ok" style={rej ? { background: 'var(--muted)' } : undefined}>
        {rej ? '–' : '✓'}
      </span>
      <span className="dn">
        <b>{it.kind === 'lot' ? `${lotTitle(it)}, ${it.productName}` : itemTitle(it)}</b>
        {it.kind === 'swap' ? ` → ${it.ownBrand} ${it.ownName}` : ''}
      </span>
      <span className="nx">
        {NEXT[dec.value] ?? 'Saved.'}
        {dec.reason ? ` Reason: ${lc1(dec.reason)}.` : ''}
        {dec.who && dec.who !== 'you' ? ` By ${dec.who}.` : ''}
      </span>
      <span className="sp" />
      <button type="button" className="linkbtn" onClick={() => void d.undo(it)}>
        Undo
      </button>
    </div>
  );
}

function AttrTable({ it, rows }: { it: SwapItem | GapItem; rows: Attr[] }) {
  const [all, setAll] = useState(false);
  const gap = it.kind === 'gap';
  const hideable = (r: Attr) => (r.state === 'same' || r.state === 'near') && r.label !== 'Form' && r.label !== 'Price';
  const hidden = rows.filter(hideable).length;
  return (
    <div className="at">
      <div className="ah" />
      <div className="ah">Theirs</div>
      <div className="ah" />
      <div className="ah">{gap ? 'Our closest' : 'Ours'}</div>
      <div className="ah" />
      {rows.map((r) => {
        const x = !all && hideable(r) ? { display: 'none' } : undefined;
        return (
          <div key={r.label} style={{ display: 'contents' }}>
            <div className="al" style={x}>
              {r.label}
            </div>
            <div className="av" style={x}>
              {r.theirs}
            </div>
            <div className={`ag ${r.state}`} style={x}>
              <i>{GLYPH[r.state]}</i>
            </div>
            <div className={`av o ${r.state}`} style={x}>
              {r.ours}
            </div>
            <div className={`an ${r.state}`} style={x}>
              {r.note ?? (r.state === 'diff' ? (gap ? 'rules it out' : 'check') : '')}
            </div>
          </div>
        );
      })}
      {hidden && !all ? (
        <div className="more">
          {`${hidden} more ${hidden === 1 ? 'line matches or is close' : 'lines match or are close'} · `}
          <button type="button" onClick={() => setAll(true)}>
            show all
          </button>
        </div>
      ) : null}
    </div>
  );
}

function RejectButton({ it }: { it: SwapItem }) {
  const { showReject } = useV2();
  return (
    <button type="button" className="btn" onClick={(e) => showReject(it, e.currentTarget)}>
      Reject ▾
    </button>
  );
}

export function PairCard({ it }: { it: SwapItem | GapItem }) {
  const { d, genie, ev } = useV2();
  const [open, setOpen] = useState(false);
  const dec = d.dec[it.key];
  const gap = it.kind === 'gap';
  const rows: Attr[] = [...it.attrs];
  if (it.kind === 'swap' && it.pairPrice) {
    const pp = it.pairPrice;
    const diff = Math.round((1 - pp.own / pp.tp) * 100);
    rows.push({
      label: 'Price',
      theirs: `${usd(pp.tp)} ${pp.basisLabel}`,
      ours: `${usd(pp.own)} ${pp.basisLabel}`,
      state: Math.abs(diff) < 3 ? 'same' : diff > 0 ? 'better' : 'worse',
      note: Math.abs(diff) < 3 ? 'about the same' : diff > 0 ? `${diff}% less` : `${-diff}% more`,
    });
  }
  if (it.kind === 'swap' && it.marginPts !== null) {
    rows.push({
      label: 'Margin',
      theirs: 'base',
      ours: `${it.marginPts >= 0 ? '+' : '−'}${Math.abs(Math.round(it.marginPts))} pts`,
      state: it.marginPts >= 0 ? 'better' : 'worse',
      note: it.marginPts >= 0 ? 'more per unit' : 'less per unit',
    });
  }
  const nDiff = rows.filter((r) => r.state === 'diff' || r.state === 'worse').length;
  const nOk = rows.length - nDiff;

  if (dec) {
    return (
      <div className={`pc decided ${['reject', 'pass'].includes(dec.value) ? 'rej' : ''}`} id={`c-${it.key}`}>
        <DecidedRow it={it} />
      </div>
    );
  }
  return (
    <div className={`pc ${open ? 'open' : ''}`} id={`c-${it.key}`}>
      <div className="hd">
        <div className="tags">
          <span className={`tag ${it.kind}`}>{it.kind}</span>
          {it.kind === 'swap' ? (
            <span className={`str ${it.strong ? '' : 'close'}`}>{it.strong ? 'Strong match' : 'Close match'}</span>
          ) : null}
        </div>
        {it.attrs.length ? (
          gap ? (
            <span className="sum">
              <span className="ck">{`${nDiff} ${nDiff === 1 ? 'difference' : 'differences'}`}</span>
              {nDiff ? ' rule it out' : ' to check'}
            </span>
          ) : (
            <span className="sum">
              <b>{`${nOk} of ${rows.length}`}</b> line up
              {nDiff ? (
                <>
                  {' '}
                  · <span className="ck">{`${nDiff} to check`}</span>
                </>
              ) : null}
            </span>
          )
        ) : null}
        <span className="sp" />
        {gap ? (
          <div className="val1">
            <b className="num">
              <Why k="units">{fmt(it.value)}</Why>
            </b>
            units a month with no GNC option
          </div>
        ) : (
          <div className="val1">
            <b className="num">
              <Why k="value">{`+${fmt(it.value)}`}</Why>
            </b>
            units a month to GNC
            <span className="est">{`est., if ${Math.round(it.capture * 100)}% of their shoppers switch`}</span>
          </div>
        )}
      </div>
      <div className="ptop">
        <div className="pside t">
          <div className="role">Shoppers buy today</div>
          <div className="pbrand">{it.tpBrand}</div>
          <div className="pname">{it.tpName}</div>
          <div className="pmeta">
            <span>
              <b className="num">{fmt(it.kind === 'swap' ? it.tpUnitsMonth : it.unitsMonth)}</b> units a month
            </span>
            <span>
              <b className="num">{sgn(it.kind === 'swap' ? it.tpGrowth : it.growth)}</b> growth
            </span>
          </div>
        </div>
        <div className={`arrow ${gap ? 'x' : ''}`}>
          <span>{gap ? '×' : '→'}</span>
        </div>
        {it.kind === 'gap' ? (
          <div className="pside none o">
            <div className="role">We offer</div>
            <div className="pname">No fair GNC alternative</div>
            {it.closest ? (
              <div className="closest">{`Closest: ${it.closest.brand} ${it.closest.name}`}</div>
            ) : (
              <div className="closest">No GNC product came close</div>
            )}
          </div>
        ) : (
          <div className="pside ours o">
            <div className="role">We offer instead</div>
            <div className="pbrand">{it.ownBrand}</div>
            <div className="pname">{it.ownName}</div>
            <div className="pmeta">
              <span>
                <b className="num">{fmt(it.ownUnitsMonth)}</b> units a month
              </span>
              <span>
                <b className="num">{sgn(it.ownGrowth)}</b> growth
              </span>
            </div>
          </div>
        )}
      </div>
      {(it.kind === 'swap' ? it.reason : it.closest?.why) ? (
        <div className="verdict">
          <span className="gl">✦</span>
          <div>
            {it.kind === 'swap' ? it.reason : it.closest?.why}
            {it.kind === 'swap' && it.reasonIsAi ? (
              <span className="srcline" style={{ display: 'block' }}>
                AI-written from the product attributes
              </span>
            ) : null}
          </div>
        </div>
      ) : null}
      <div className="acts">
        {it.kind === 'gap' ? (
          <>
            <button
              type="button"
              className="btn primary"
              onClick={() => void d.decide(it, { kind: 'gap', value: 'shortlist' })}
            >
              Shortlist for development
            </button>
            <button type="button" className="btn" onClick={() => void d.decide(it, { kind: 'gap', value: 'pass' })}>
              Not now
            </button>
          </>
        ) : (
          <>
            <button
              type="button"
              className="btn primary"
              onClick={() => void d.decide(it, { kind: 'swap', value: 'approve' })}
            >
              Approve swap
            </button>
            <RejectButton it={it} />
          </>
        )}
        <button
          type="button"
          className="btn genie"
          disabled={genie.streaming}
          onClick={() => genie.ask(askAbout(it), { item: it })}
        >
          Ask Genie
        </button>
        <span className="sp" />
        <button type="button" className="btn ghost" aria-expanded={open} onClick={() => setOpen((o) => !o)}>
          {open ? 'Evidence ▴' : 'Evidence ▾'}
        </button>
      </div>
      {rows.length ? <AttrTable it={it} rows={rows} /> : null}
      {it.kind === 'swap' && it.pairPrice && (ev || open) ? (
        <div className="pbase">{`Pair prices from ${fmt(it.pairPrice.ownUnits)} of our units and ${fmt(it.pairPrice.tpUnits)} of theirs, paid lines only.`}</div>
      ) : null}
      {it.kind === 'gap' ? (
        <div className="deals">
          <div className="mini-h">
            Other-brand deals on this product <span className="inf">deal type inferred from the deal code</span>
          </div>
          {it.deals.length ? (
            it.deals.map((x) => (
              <div className="deal" key={`${x.code}-${x.start}`}>
                <b>{x.kind}</b>
                <span>{x.depth}</span>
                <span>{x.scope === 'store' ? `${x.stores} stores` : 'Chain-wide'}</span>
                <span>{x.active ? (x.end ? `ends ${day(x.end)}` : 'no end date') : `ended ${day(x.end)}`}</span>
                {ev ? <span className="src">{`code ${x.code}`}</span> : <span />}
              </div>
            ))
          ) : (
            <div className="deal none">No deals on this product in the last year.</div>
          )}
        </div>
      ) : null}
      {open ? (
        <div className="evd" style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 22 }}>
          <div>
            <div className="mini-h">Why subscribers cancel in this space, top 3</div>
            {it.themes.length ? (
              <div className="themes">
                {it.themes.map((t) => (
                  <div className="t" key={t.theme}>
                    <span>{t.theme}</span>
                    <span className="trk">
                      <i style={{ width: `${Math.min(100, t.share * 2)}%` }} />
                    </span>
                    <span className="num">{pct(t.share)}</span>
                  </div>
                ))}
              </div>
            ) : (
              <div className="srcline">Not enough cancellations in this space to show a mix.</div>
            )}
            {ev ? (
              <div style={{ marginTop: 8 }}>
                <span className="src">wb_cancel_mix_snap</span>
              </div>
            ) : null}
          </div>
          <div>
            <div className="mini-h">How the match was made</div>
            <div style={{ fontSize: 13, color: 'var(--ink2)' }}>
              Embeddings found the closest GNC products in the same division and a similar size. An AI judge scored the
              fit without seeing the similarity score; a second model wrote the reason above.
            </div>
            {ev && it.kind === 'swap' ? (
              <div style={{ marginTop: 8, display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                <span className="src">ai_query embeddings</span>
                <span className="src">{`ai_decide · ${it.judge.toFixed(2)} of 2`}</span>
                <span className="src">pair_reason</span>
                <span className="src">wb_pair_price_snap</span>
              </div>
            ) : null}
          </div>
        </div>
      ) : null}
    </div>
  );
}

export function LotCard({ it }: { it: LotItem }) {
  const { d, genie, ev } = useV2();
  const [open, setOpen] = useState(false);
  const dec = d.dec[it.key];
  if (dec) {
    return (
      <div className={`dc decided ${dec.value === 'Leave as is' ? 'rej' : ''}`} id={`c-${it.key}`}>
        <DecidedRow it={it} />
      </div>
    );
  }
  const where = it.lotNumber ? `lot ${it.lotNumber}` : 'a lot with no lot number';
  return (
    <div className={`dc ${open ? 'open' : ''}`} id={`c-${it.key}`}>
      <div className="main">
        <div>
          <div className="tags">
            <span className="tag lot">Lot</span>
            {it.lotNumber ? null : <span className="str close">No lot number</span>}
          </div>
          <div className="qn">{`${it.productName} at ${it.dc}: ${where} expires in ${it.daysToExpiry} days with stock left.`}</div>
          <div className="why">
            <b>{`Suggested: ${lc1(lotLabel(it))}.`}</b> {it.reason}
          </div>
          <div className="facts">
            <div className="fact">
              <div className="k">On hand</div>
              <div className="v num">{`${fmt(it.onHand)} units`}</div>
            </div>
            <div className="fact">
              <div className="k">Selling pace here</div>
              <div className="v num">
                <Why k="pace">{`${it.unitsPerWk.toFixed(1)} a week`}</Why>
              </div>
            </div>
            <div className="fact">
              <div className="k">Days to sell through</div>
              <div className="v num">
                {it.daysHere === null ? 'not selling here' : `about ${fmt(it.daysHere)}`}{' '}
                <span className="dim">{`vs ${it.daysToExpiry} left`}</span>
              </div>
            </div>
          </div>
        </div>
        <div className="valchip">
          <div className="v num">
            <Why k="value">{fmt(it.unsold)}</Why>
          </div>
          <div className="k">units projected unsold</div>
        </div>
      </div>
      <div className="acts">
        <button
          type="button"
          className="btn primary"
          onClick={() => void d.decide(it, { kind: 'lot', value: it.action, target: it.target })}
        >
          {lotLabel(it)}
        </button>
        <button type="button" className="btn" onClick={() => void d.decide(it, { kind: 'lot', value: 'Leave as is' })}>
          Keep as is
        </button>
        <button
          type="button"
          className="btn genie"
          disabled={genie.streaming}
          onClick={() => genie.ask(askAbout(it), { item: it })}
        >
          Ask Genie
        </button>
        <span className="sp" />
        <button type="button" className="btn ghost" aria-expanded={open} onClick={() => setOpen((o) => !o)}>
          {open ? 'Evidence ▴' : 'Evidence ▾'}
        </button>
      </div>
      {open ? (
        <div className="evd" style={{ display: 'block' }}>
          <div className="mini-h">Centres checked</div>
          {it.centres.length ? (
            <table className="attr">
              <thead>
                <tr>
                  <th>Centre</th>
                  <th>Pace a week</th>
                  <th>Own stock</th>
                  <th>Days to clear with lot</th>
                  <th />
                </tr>
              </thead>
              <tbody>
                {it.centres.map((c) => (
                  <tr key={c.dc}>
                    <td>{c.dc}</td>
                    <td className="num">{c.units_per_wk.toFixed(1)}</td>
                    <td className="num">{fmt(c.own_units)}</td>
                    <td className={`num ${c.ok ? 'okc' : 'diff'}`}>{fmt(c.days_to_clear)}</td>
                    <td>{c.ok ? 'in time' : `needs under ${it.daysToExpiry - it.transitDays}`}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          ) : (
            <div className="srcline">No other centre sells this product.</div>
          )}
          {ev ? (
            <div style={{ marginTop: 8 }}>
              <span className="src">wb_lot_plan_snap · v_lot_plan</span>
            </div>
          ) : null}
        </div>
      ) : null}
    </div>
  );
}

export function Card({ it }: { it: Item }) {
  return it.kind === 'lot' ? <LotCard it={it} /> : <PairCard it={it} />;
}
