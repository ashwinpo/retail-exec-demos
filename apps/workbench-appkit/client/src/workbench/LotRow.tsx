import { fmtNum } from './format';
import type { LotItem } from './types';

interface Props {
  lot: LotItem;
  selected: boolean;
  onSelect: () => void;
}

export function LotRow({ lot, selected, onSelect }: Props) {
  const high = /^h/i.test(lot.risk);
  return (
    <button type="button" className="row" aria-current={selected ? 'true' : undefined} onClick={onSelect}>
      <span className={`cb${lot.decision ? ' on' : ''}`} aria-hidden="true">
        {lot.decision ? '✓' : ''}
      </span>
      <span>
        <span className="t">
          {lot.product_name}
          <span className={`badge ${high ? 'b-h' : 'b-m'}`}>{`${lot.days} days`}</span>
        </span>
        <span className="s">{`Lot ${lot.lot_number} · ${lot.dc} · suggested: ${lot.suggested_action}`}</span>
      </span>
      <span className="r">
        <b>{fmtNum(lot.on_hand)}</b>units
      </span>
    </button>
  );
}
