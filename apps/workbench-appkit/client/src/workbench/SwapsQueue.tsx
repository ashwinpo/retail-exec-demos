import { useEffect, useMemo, useState } from 'react';
import { useCursor } from './cursor';
import { EmptyDetail } from './EmptyDetail';
import { clearFocusCategory, peekFocusCategory } from './focus';
import type { Actions } from './hooks';
import { ListPanel, type FilterOption } from './ListPanel';
import { QueueShell } from './QueueShell';
import { queueCopy } from './queueCopy';
import { SwapDetail } from './SwapDetail';
import { SwapRow } from './SwapRow';
import type { Model } from './types';

type Filter = 'all' | 'open' | 'strong';

const FILTERS: FilterOption<Filter>[] = [
  { id: 'all', label: 'All' },
  { id: 'open', label: 'To do' },
  { id: 'strong', label: 'Strong matches' },
];

interface Props {
  model: Model;
  actions: Actions;
  keysOn: boolean;
}

export function SwapsQueue({ model, actions, keysOn }: Props) {
  const [filter, setFilter] = useState<Filter>('all');
  const [category, setCategory] = useState<string | null>(() => peekFocusCategory());
  useEffect(() => clearFocusCategory(), []);
  const rows = useMemo(
    () =>
      model.swaps.filter((s) => {
        if (category && s.category_name !== category) return false;
        if (filter === 'open') return !s.decision;
        if (filter === 'strong') return s.strong;
        return true;
      }),
    [model.swaps, filter, category]
  );
  const cur = useCursor(rows.length, keysOn);
  const sel = rows[cur.idx];

  return (
    <QueueShell
      copy={queueCopy('swaps', model)}
      list={
        <div style={{ minWidth: 0 }}>
          {category ? (
            <div className="catchip">
              {`Category: ${category}`}
              <button
                type="button"
                aria-label="Show all categories"
                onClick={() => {
                  setCategory(null);
                  cur.reset();
                }}
              >
                ×
              </button>
            </div>
          ) : null}
          <ListPanel
            filters={FILTERS}
            active={filter}
            onFilter={(f) => {
              setFilter(f);
              cur.reset();
            }}
            shown={rows.length}
            total={model.counts.swaps}
            decided={model.counts.swapsDecided}
          >
            {rows.map((s, i) => (
              <SwapRow key={s.tp_product_id} swap={s} selected={i === cur.idx} onSelect={() => cur.select(i)} />
            ))}
          </ListPanel>
        </div>
      }
      detail={
        sel ? (
          <SwapDetail
            key={sel.tp_product_id}
            swap={sel}
            labels={model.monthLabels}
            cancel={model.cancel.filter((r) => r.subclass_key === sel.cancel_key)}
            position={`${cur.idx + 1} of ${rows.length} in this view`}
            inOpenView={filter === 'open'}
            keysOn={keysOn}
            actions={actions}
            onDone={cur.done}
          />
        ) : (
          <EmptyDetail />
        )
      }
    />
  );
}
