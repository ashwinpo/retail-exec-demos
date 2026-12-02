import type { ReactNode } from 'react';
import { fmtNum } from './format';

export interface FilterOption<F extends string> {
  id: F;
  label: string;
}

interface Props<F extends string> {
  filters: FilterOption<F>[];
  active: F;
  onFilter: (f: F) => void;
  shown: number;
  total: number;
  decided: number;
  children: ReactNode;
}

export function ListPanel<F extends string>({ filters, active, onFilter, shown, total, decided, children }: Props<F>) {
  return (
    <div className="card list">
      <div className="lbar">
        <div className="seg" role="group" aria-label="Filter rows">
          {filters.map((f) => (
            <button
              key={f.id}
              type="button"
              aria-pressed={active === f.id}
              className={active === f.id ? 'on' : undefined}
              onClick={() => onFilter(f.id)}
            >
              {f.label}
            </button>
          ))}
        </div>
        <span className="sp" />
        <span style={{ fontSize: 12, color: 'var(--mute)' }}>{`showing ${fmtNum(shown)} of ${fmtNum(total)}`}</span>
      </div>
      <div className="rows">{children}</div>
      <div className="lfoot">
        <span style={{ fontSize: 13, color: 'var(--ink2)' }}>{`${fmtNum(decided)} decided this session`}</span>
      </div>
    </div>
  );
}
