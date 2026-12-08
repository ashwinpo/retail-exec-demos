import { useV2 } from './ctx';
import { fmt, itemTitle, lc1, lotLabel, lotTitle } from './format';
import type { Decision, Item } from './types';

const when = (iso: string): string => {
  const d = new Date(iso);
  return Number.isNaN(d.getTime())
    ? ''
    : d.toLocaleString([], { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
};

export function totals(items: Item[], dec: Record<string, Decision>) {
  let gain = 0;
  let saved = 0;
  let dev = 0;
  let n = 0;
  for (const it of items) {
    const d = dec[it.key];
    if (!d || d.value === 'pass' || d.value === 'Leave as is') continue;
    n++;
    if (it.kind === 'swap' && d.value === 'approve') gain += it.value;
    if (it.kind === 'lot') saved += it.unsold;
    if (it.kind === 'gap' || (it.kind === 'swap' && d.value === 'reject')) dev++;
  }
  return { gain, saved, dev, n };
}

export function Handoff() {
  const { model, d, ev } = useV2();
  const decided = model.items.filter((it) => d.dec[it.key]);
  const t = totals(model.items, d.dec);
  const sw = decided.filter((it) => it.kind === 'swap' && d.dec[it.key].value === 'approve');
  const dv = decided.filter(
    (it) =>
      (it.kind === 'gap' && d.dec[it.key].value === 'shortlist') ||
      (it.kind === 'swap' && d.dec[it.key].value === 'reject')
  );
  const lots = decided.filter((it) => it.kind === 'lot' && d.dec[it.key].value !== 'Leave as is');
  const notes = (team: string) => d.notes.filter((n) => n.team === team);
  const first = (a: Item[]) => a.map((it) => d.dec[it.key].at).sort()[0];

  const group = (
    title: string,
    who: string,
    due: string,
    items: Item[],
    team: string,
    line: (it: Item) => React.ReactNode,
    measure: React.ReactNode
  ) => {
    const nts = notes(team);
    const sent = items.length || nts.length ? when(first(items) ?? nts[0]?.at ?? '') : 'Nothing yet';
    return (
      <div className="card owner">
        <div className="oh">
          <div>
            <h3>{title}</h3>
            <div className="who">{who}</div>
          </div>
          <div className="meta">
            <div className="k">First sent</div>
            <div className="v">{sent}</div>
          </div>
          <div className="meta">
            <div className="k">Due (to confirm with the team)</div>
            <div className="v">{due}</div>
          </div>
        </div>
        {items.length || nts.length ? (
          <ul>
            {items.map((it) => (
              <li key={it.key}>
                {line(it)}
                <span className="m">{`by ${d.dec[it.key].who}`}</span>
                <button type="button" className="linkbtn" onClick={() => void d.undo(it)}>
                  Undo
                </button>
              </li>
            ))}
            {nts.map((n) => (
              <li key={n.id}>
                <span>{n.text}</span>
                <span className="sp" />
                <span className="m">{`from a Genie answer, by ${n.who}`}</span>
                <button type="button" className="linkbtn" onClick={() => void d.undoNote(n.id)}>
                  Undo
                </button>
              </li>
            ))}
          </ul>
        ) : (
          <div className="empty" style={{ padding: 16 }}>
            No decisions for this team yet.
          </div>
        )}
        <div className="measure">{measure}</div>
      </div>
    );
  };

  const cats = [...new Set(sw.map((it) => it.category))];
  return (
    <section>
      <div className="page-hd">
        <div>
          <div className="eyebrow">Hand-off</div>
          <h1>What happens next</h1>
          <div className="sub">Each decision goes to the team that acts on it, with the measure we will track.</div>
        </div>
        <div className="asof">
          Saved to the decision log as you go
          {ev ? (
            <>
              <br />
              <span className="src">
                app.review_pair · development_shortlist · proposed_action · handoff_note (Lakebase)
              </span>
            </>
          ) : null}
        </div>
      </div>
      <div className="ho-sum">
        <div className="card">
          <div className="v num">{t.n + d.notes.length}</div>
          <div className="k">decisions and actions</div>
        </div>
        <div className="card">
          <div className="v num">{`+${fmt(t.gain)}`}</div>
          <div className="k">{`est. units a month to GNC brands, at a ${Math.round(model.thresholds.capture * 100)}% switch rate`}</div>
        </div>
        <div className="card">
          <div className="v num">{fmt(t.saved)}</div>
          <div className="k">units kept from expiring unsold, if the actions work</div>
        </div>
      </div>
      {group(
        'Space planning',
        `Category manager${cats.length ? `, ${cats.join(', ')}` : ''}`,
        'Next planogram review',
        sw,
        'Space planning',
        (it) =>
          it.kind === 'swap' ? (
            <>
              <span>
                Add <b>{`${it.ownBrand} ${it.ownName}`}</b>
                {` next to ${itemTitle(it)}`}
              </span>
              <span className="sp" />
              <span className="m num">{`est. +${fmt(it.value)} units a month`}</span>
            </>
          ) : null,
        <>
          We will track <b>GNC share of each category, weekly</b>. A swap counts as working when our units in the pair
          rise for four weeks running.
        </>
      )}
      {group(
        'Product development',
        'Product development lead',
        'Next stage gate',
        dv,
        'Product development',
        (it) => (
          <>
            <span>{itemTitle(it)}</span>
            <span className="sp" />
            <span className="m num">
              {it.kind === 'gap'
                ? `${fmt(it.value)} units a month`
                : `rejected: ${lc1(d.dec[it.key].reason ?? 'no reason')}`}
            </span>
          </>
        ),
        <>
          We will track <b>a go or no-go decision for each item</b> at the stage gate.
        </>
      )}
      {group(
        'DC operations',
        'DC planner',
        'Within 3 working days',
        lots,
        'DC operations',
        (it) =>
          it.kind === 'lot' ? (
            <>
              <span>{`${lotTitle(it)}, ${it.productName} at ${it.dc}: ${lc1(lotLabel(it))}`}</span>
              <span className="sp" />
              <span className="m num">{`${fmt(it.unsold)} units at risk`}</span>
            </>
          ) : null,
        <>
          We will track <b>units sold before expiry</b> against the projection for each lot.
        </>
      )}
      <div className="foot-note">
        Owners and due dates are placeholders to confirm with each team. Nothing here changes the ERP or WMS: these are
        proposals with a named owner.
      </div>
    </section>
  );
}
