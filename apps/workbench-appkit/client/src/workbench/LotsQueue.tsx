import { useMemo, useState } from 'react';
import { useCursor } from './cursor';
import { EmptyDetail } from './EmptyDetail';
import type { Actions } from './hooks';
import { ListPanel, type FilterOption } from './ListPanel';
import { LotDetail } from './LotDetail';
import { LotRow } from './LotRow';
import { QueueShell } from './QueueShell';
import { queueCopy } from './queueCopy';
import type { Model } from './types';

type Filter = 'all' | 'open';

const FILTERS: FilterOption<Filter>[] = [
  { id: 'all', label: 'All' },
  { id: 'open', label: 'To do' },
];

interface Props {
  model: Model;
  actions: Actions;
  keysOn: boolean;
}

export function LotsQueue({ model, actions, keysOn }: Props) {
  const [filter, setFilter] = useState<Filter>('all');
  const rows = useMemo(() => model.lots.filter((l) => filter === 'all' || !l.decision), [model.lots, filter]);
  const cur = useCursor(rows.length, keysOn);
  const sel = rows[cur.idx];

  return (
    <QueueShell
      copy={queueCopy('lots', model)}
      list={
        <ListPanel
          filters={FILTERS}
          active={filter}
          onFilter={(f) => {
            setFilter(f);
            cur.reset();
          }}
          shown={rows.length}
          total={model.counts.lots}
          decided={model.counts.lotsDecided}
        >
          {rows.map((l, i) => (
            <LotRow key={l.lot_id} lot={l} selected={i === cur.idx} onSelect={() => cur.select(i)} />
          ))}
        </ListPanel>
      }
      detail={
        sel ? (
          <LotDetail
            key={sel.lot_id}
            lot={sel}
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
