import { useState } from 'react';
import { Card } from './Cards';
import { useV2 } from './ctx';
import type { ItemKind } from './types';

const LABELS: Record<ItemKind, string> = { swap: 'Swaps', gap: 'Gaps', lot: 'Expiring lots' };
const PAGE = 25;

export function Queues({ kind }: { kind: ItemKind }) {
  const { model, waiting, d } = useV2();
  const [cat, setCat] = useState('');
  const [limit, setLimit] = useState(PAGE);
  const all = model.items
    .filter((i) => i.kind === kind && (!cat || i.category === cat))
    .sort((a, b) => b.value - a.value);
  const shown = all.slice(0, limit);
  const strong = kind === 'swap' ? waiting((i) => i.kind === 'swap' && i.strong && (!cat || i.category === cat)) : [];
  return (
    <section>
      <div className="page-hd">
        <div>
          <div className="eyebrow">Queues</div>
          <h1>Everything waiting for a decision</h1>
          <div className="sub">The same cards as in each category, across all categories. Sorted by value.</div>
        </div>
      </div>
      <div className="qtabs">
        {(Object.keys(LABELS) as ItemKind[]).map((k) => (
          <a
            key={k}
            className={`qtab ${k === kind ? 'on' : ''}`}
            href={`#/queues/${k}`}
            style={{ textDecoration: 'none' }}
          >
            {LABELS[k]}{' '}
            <span className="num" style={{ opacity: 0.6 }}>
              {waiting((i) => i.kind === k).length}
            </span>
          </a>
        ))}
        <div className="filters">
          <select
            aria-label="Category"
            value={cat}
            onChange={(e) => {
              setCat(e.target.value);
              setLimit(PAGE);
            }}
          >
            <option value="">Every category</option>
            {model.categories.map((c) => (
              <option key={c.name} value={c.name}>
                {c.name}
              </option>
            ))}
          </select>
          {kind === 'swap' && strong.length ? (
            <button
              type="button"
              className="btn"
              onClick={() => {
                for (const it of strong) void d.decide(it, { kind: 'swap', value: 'approve' });
              }}
            >
              {`Approve all ${strong.length} strong matches`}
            </button>
          ) : null}
        </div>
      </div>
      {shown.length ? (
        shown.map((it) => (
          <div key={it.key}>
            <div className="eyebrow" style={{ margin: '14px 0 6px' }}>
              {it.category}
            </div>
            <Card it={it} />
          </div>
        ))
      ) : (
        <div className="card empty">
          {`Nothing ${kind === 'lot' ? 'expiring' : 'waiting'}${cat ? ` in ${cat}` : ''}. `}
          <a href="#/home">Back to where to act</a>
        </div>
      )}
      {all.length > limit ? (
        <button type="button" className="btn" style={{ marginTop: 10 }} onClick={() => setLimit((l) => l + PAGE)}>
          {`Show ${Math.min(PAGE, all.length - limit)} more of ${all.length - limit}`}
        </button>
      ) : null}
    </section>
  );
}
