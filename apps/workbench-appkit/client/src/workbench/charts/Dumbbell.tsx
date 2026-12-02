import { GREEN, GREY, RED } from '../constants';
import { fmtNum } from '../format';
import type { Category } from '../types';

interface Props {
  rows: Category[];
  dark?: boolean;
  /** Category selected on the bubble chart; its row is highlighted. */
  selected?: string | null;
}

const W = 600;
const RH = 46;
const L = 215;
const R = W - 130;
const TOP = 34;

/** Our growth vs other brands' growth per category. Our brands are the red dot. */
export function Dumbbell({ rows, dark = false, selected = null }: Props) {
  const ink = dark ? '#C9CED6' : '#3B4250';
  const grid = dark ? '#262C36' : '#EEF0F3';
  const mute = dark ? '#7A828F' : '#8A929E';
  const H = TOP + rows.length * RH + 14;
  const values = rows.flatMap((r) => [r.other_growth_pct, r.our_growth_pct]);
  const xmin = 0;
  const xmax = Math.ceil(Math.max(10, ...values)) + 2;
  const X = (v: number) => L + ((v - xmin) / (xmax - xmin)) * (R - L);
  const ticks: number[] = [];
  const stepT = xmax > 50 ? 20 : 10;
  for (let v = 0; v <= xmax; v += stepT) ticks.push(v);

  return (
    <>
      <svg viewBox={`0 0 ${W} ${H}`} width="100%" role="img" aria-label="Our growth vs other brands' growth">
        {ticks.map((v) => (
          <g key={`t${v}`}>
            <line x1={X(v)} x2={X(v)} y1={TOP - 6} y2={H - 10} stroke={grid} />
            <text x={X(v)} y={TOP - 12} fontSize={11} textAnchor="middle" fill={mute}>
              {`+${v}%`}
            </text>
          </g>
        ))}
        {rows.map((r, i) => {
          const y = TOP + i * RH + RH / 2;
          const other = r.other_growth_pct;
          const ours = r.our_growth_pct;
          const hi = other - ours >= 3;
          const gap = Math.round(other - ours);
          return (
            <g key={r.category_name} opacity={selected && selected !== r.category_name ? 0.35 : 1}>
              {selected === r.category_name ? (
                <rect
                  x={4}
                  y={y - RH / 2 + 3}
                  width={W - 8}
                  height={RH - 6}
                  rx={8}
                  fill={dark ? '#26181C' : '#FDF1F3'}
                />
              ) : null}
              <text
                x={L - 14}
                y={y + 4}
                fontSize={13}
                textAnchor="end"
                fontWeight={hi ? 700 : 500}
                fill={hi ? (dark ? '#fff' : '#14171C') : ink}
              >
                {r.category_name}
              </text>
              <line
                x1={X(Math.min(other, ours))}
                x2={X(Math.max(other, ours))}
                y1={y}
                y2={y}
                stroke={hi ? (dark ? '#7A3341' : '#F2B8C2') : dark ? '#3A414D' : '#DDE1E6'}
                strokeWidth={8}
                strokeLinecap="round"
              />
              <circle cx={X(other)} cy={y} r={8} fill={GREY} />
              <circle cx={X(ours)} cy={y} r={8} fill={RED} />
              <text
                x={R + 14}
                y={y + 4}
                fontSize={12}
                fontWeight={700}
                fill={gap > 0 ? (dark ? '#F2A3B0' : RED) : gap < 0 ? GREEN : mute}
              >
                {gap > 0 ? `${fmtNum(gap)} pts behind` : gap < 0 ? `${fmtNum(-gap)} pts ahead` : 'Level'}
              </text>
            </g>
          );
        })}
      </svg>
      <div style={{ display: 'flex', gap: 18, fontSize: 12, color: ink, marginTop: 6 }}>
        <span>
          <b
            style={{
              display: 'inline-block',
              width: 10,
              height: 10,
              borderRadius: '50%',
              background: RED,
              marginRight: 6,
              verticalAlign: -1,
            }}
          />
          {"Our brands' growth"}
        </span>
        <span>
          <b
            style={{
              display: 'inline-block',
              width: 10,
              height: 10,
              borderRadius: '50%',
              background: GREY,
              marginRight: 6,
              verticalAlign: -1,
            }}
          />
          {"Other brands' growth"}
        </span>
      </div>
    </>
  );
}
