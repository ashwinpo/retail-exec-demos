import { useMemo, useState } from 'react';
import { useCursor } from './cursor';
import { EmptyDetail } from './EmptyDetail';
import { GroupRow } from './GroupRow';
import type { Actions } from './hooks';
import { ListPanel, type FilterOption } from './ListPanel';
import { OpportunityDetail } from './OpportunityDetail';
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

export function GapsQueue({ model, actions, keysOn }: Props) {
  const [filter, setFilter] = useState<Filter>('all');
  const rows = useMemo(() => model.groups.filter((g) => filter === 'all' || !g.decision), [model.groups, filter]);
  const cur = useCursor(rows.length, keysOn);
  const sel = rows[cur.idx];

  return (
    <QueueShell
      copy={queueCopy('gaps', model)}
      list={
        <ListPanel
          filters={FILTERS}
          active={filter}
          onFilter={(f) => {
            setFilter(f);
            cur.reset();
          }}
          shown={rows.length}
          total={model.counts.gapOpps}
          decided={model.counts.gapsDecided}
        >
          {rows.map((g, i) => (
            <GroupRow key={g.key} group={g} selected={i === cur.idx} onSelect={() => cur.select(i)} />
          ))}
        </ListPanel>
      }
      detail={
        sel ? (
          <OpportunityDetail
            key={sel.key}
            group={sel}
            candidates={model.candidates}
            cancel={model.cancel.filter((r) => r.subclass_key === sel.sub)}
            position={`${cur.idx + 1} of ${rows.length} opportunities`}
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
