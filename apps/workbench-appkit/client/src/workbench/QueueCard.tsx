import type { CSSProperties, ReactNode } from 'react';
import { QUEUE_ACCENT } from './constants';
import { fmtNum } from './format';
import type { QueueKind } from './types';

interface Props {
  kind: QueueKind;
  title: string;
  count: number;
  unit: string;
  what: string;
  why: ReactNode;
  out: string;
  decided: number;
}

/** A queue summary on home. The whole card links to the queue page. */
export function QueueCard({ kind, title, count, unit, what, why, out, decided }: Props) {
  const pct = count > 0 ? Math.min(100, (decided / count) * 100) : 0;
  const style = { '--c': QUEUE_ACCENT[kind] } as CSSProperties;
  return (
    <a className="card q" href={`#${kind}`} style={style}>
      <div className="hd">
        <div className="k">{title}</div>
        <div className="big">
          {fmtNum(count)} <small>{unit}</small>
        </div>
        <div className="what">{what}</div>
      </div>
      <div className="why">{why}</div>
      <div className="prog">
        <div className="bar">
          <span style={{ width: `${pct}%`, background: 'var(--green)' }} />
        </div>
        <div className="legend">
          <span>
            <b style={{ background: 'var(--green)' }} />
            {`Decided ${fmtNum(decided)}`}
          </span>
          <span>
            <b style={{ background: 'var(--line)' }} />
            {`To do ${fmtNum(Math.max(0, count - decided))}`}
          </span>
        </div>
      </div>
      <div className="ft">
        <span className="out">{out}</span>
        <span className="go">Start →</span>
      </div>
    </a>
  );
}
