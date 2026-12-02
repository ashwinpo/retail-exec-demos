import { fmtNum } from '../format';

export interface Series {
  name: string;
  values: number[];
  color: string;
}

interface Props {
  a: Series;
  b: Series;
  labels: string[];
  w?: number;
  h?: number;
}

const P = { l: 44, r: 70, t: 12, b: 26 };

/** Two monthly series on shared axes. The last point of each series is labelled. */
export function LineChart({ a, b, labels, w = 520, h = 200 }: Props) {
  const count = Math.max(a.values.length, 1);
  const mx = Math.max(1, ...a.values, ...b.values) * 1.1;
  const X = (i: number) => P.l + (i * (w - P.l - P.r)) / Math.max(1, count - 1);
  const Y = (v: number) => P.t + (1 - v / mx) * (h - P.t - P.b);
  const ticks = [0, 1, 2, 3, 4];

  return (
    <svg viewBox={`0 0 ${w} ${h}`} width="100%" role="img" aria-label={`${a.name} and ${b.name}, monthly units`}>
      {ticks.map((k) => {
        const v = (mx * k) / 4;
        return (
          <g key={`g${k}`}>
            <line x1={P.l} x2={w - P.r} y1={Y(v)} y2={Y(v)} stroke="#EEF0F3" />
            <text x={P.l - 6} y={Y(v) + 4} fontSize={10} textAnchor="end" fill="#6B7280">
              {fmtNum(v)}
            </text>
          </g>
        );
      })}
      {labels.map((l, i) =>
        i % 3 === 0 || i === labels.length - 1 ? (
          <text key={l} x={X(i)} y={h - 8} fontSize={10} textAnchor="middle" fill="#6B7280">
            {l}
          </text>
        ) : null
      )}
      {[a, b].map((s) => {
        if (s.values.length === 0) return null;
        const last = s.values.length - 1;
        const d = s.values.map((v, i) => `${i === 0 ? 'M' : 'L'}${X(i)},${Y(v)}`).join('');
        return (
          <g key={s.name}>
            <path d={d} fill="none" stroke={s.color} strokeWidth={2.4} />
            <circle cx={X(last)} cy={Y(s.values[last])} r={3.5} fill={s.color} />
            <text x={X(last) + 8} y={Y(s.values[last]) + 4} fontSize={11} fontWeight={700} fill={s.color}>
              {s.name}
            </text>
          </g>
        );
      })}
    </svg>
  );
}
