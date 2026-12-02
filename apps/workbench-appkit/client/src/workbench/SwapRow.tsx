import { fmtNum } from './format';
import type { SwapItem } from './types';

interface Props {
  swap: SwapItem;
  selected: boolean;
  onSelect: () => void;
}

export function SwapRow({ swap, selected, onSelect }: Props) {
  const d = swap.decision;
  const mark = d ? (d.decision === 'reject' ? '–' : '✓') : '';
  const monthly = Math.round(swap.tp_units52 / 12);
  return (
    <button type="button" className="row" aria-current={selected ? 'true' : undefined} onClick={onSelect}>
      <span className={`cb${d ? ' on' : ''}`} aria-hidden="true">
        {mark}
      </span>
      <span>
        <span className="t">
          {swap.tp_name}
          <span className={`badge ${swap.strong ? 'b-same' : 'b-close'}`}>{swap.strong ? 'Strong' : 'Close'}</span>
        </span>
        <span className="s">{`→ ${swap.own_name}`}</span>
      </span>
      <span className="r">
        <b>{fmtNum(monthly)}</b>units / mo
      </span>
    </button>
  );
}
