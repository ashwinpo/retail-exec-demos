import { TEAL } from '../constants';
import { fmtPct } from '../format';
import type { NeedGrowth } from '../types';

interface Props {
  rows: NeedGrowth[];
  dark: boolean;
}

const W = 560;
const RH = 34;
const L = 190;

/** Growth by shopper need. The three fastest are teal. */
export function NeedBars({ rows, dark }: Props) {
  const ink = dark ? '#C9CED6' : '#3B4250';
  const H = rows.length * RH + 8;
  const maxG = Math.max(1, ...rows.map((r) => r.growth));

  return (
    <svg viewBox={`0 0 ${W} ${H}`} width="100%" role="img" aria-label="Growth by shopper need">
      {rows.map((r, i) => {
        const y = 4 + i * RH;
        const w = ((W - L - 60) * Math.max(0, r.growth)) / maxG;
        return (
          <g key={r.need}>
            <text x={L - 10} y={y + 20} fontSize={13} textAnchor="end" fill={ink}>
              {r.need}
            </text>
            <rect x={L} y={y + 7} width={w} height={18} rx={4} fill={i < 3 ? TEAL : dark ? '#3A414D' : '#B9C0CA'} />
            <text x={L + w + 8} y={y + 21} fontSize={13} fontWeight={700} fill={dark ? '#fff' : '#14171C'}>
              {fmtPct(r.growth)}
            </text>
          </g>
        );
      })}
    </svg>
  );
}
