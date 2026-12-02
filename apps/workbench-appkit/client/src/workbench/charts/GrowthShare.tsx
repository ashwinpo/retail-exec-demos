import { Fragment } from 'react';
import { fmtNum, fmtPct } from '../format';
import type { Category } from '../types';

interface Props {
  rows: Category[];
  dark: boolean;
}

/** Growth and our share per category, one ranked table. Opportunity rows are highlighted. */
export function GrowthShare({ rows, dark }: Props) {
  const gMax = Math.max(1, ...rows.map((r) => r.growth_pct));
  const sMax = Math.max(1, ...rows.map((r) => r.our_share_pct));

  return (
    <div className={`gs${dark ? ' dk' : ''}`}>
      <div className="hd">Category</div>
      <div className="hd">Category growth vs last year</div>
      <div className="hd">Our share of category sales</div>
      {rows.map((r) => {
        const hi = r.opportunity;
        return (
          <Fragment key={r.category_name}>
            <div className={`rc nm${hi ? ' hi' : ''}`}>
              <span className={hi ? 'nmx' : undefined}>{r.category_name}</span>
              {hi ? <span className="opp">Opportunity</span> : null}
            </div>
            <div className={`rc c${hi ? ' hi' : ''}`}>
              <span
                className={`bar ${hi ? 'r' : 'g'}`}
                style={{ width: `${(Math.max(0, r.growth_pct) / gMax) * 100}%` }}
              />
              <span className="v">{fmtPct(r.growth_pct)}</span>
            </div>
            <div className={`rc c${hi ? ' hi' : ''}`}>
              <span className={`bar ${hi ? 'r' : 'g'}`} style={{ width: `${(r.our_share_pct / sMax) * 100}%` }} />
              <span className="v">{`${fmtNum(r.our_share_pct)}%`}</span>
            </div>
          </Fragment>
        );
      })}
    </div>
  );
}
