import { GREEN, GREY, RED } from '../constants';
import { fmtNum } from '../format';
import type { Category } from '../types';
import { clampPlot, PLOT_MAX, PLOT_MIN, niceAxis } from './scale';

interface Props {
  rows: Category[];
  dark?: boolean;
  /** Category selected on the bubble chart; its row is highlighted. */
  selected?: string | null;
}

const W = 600;
const RH = 46;
const L = 215;
// The plot stops short of the right edge so the gap text sits outside it, right-aligned.
const R = W - 150;
const TOP = 34;

/** Our growth vs other brands' growth per category. Our brands are the red dot. */
export function Dumbbell({ rows, dark = false, selected = null }: Props) {
  const ink = dark ? '#C9CED6' : '#3B4250';
  const grid = dark ? '#262C36' : '#EEF0F3';
  const mute = dark ? '#7A828F' : '#8A929E';
  const zero = dark ? '#9AA3AE' : '#5B6371';
  const H = TOP + rows.length * RH + 14;
  // The axis spans the lowest and highest plotted value, and always includes 0.
  const axis = niceAxis(rows.flatMap((r) => [clampPlot(r.other_growth_pct), clampPlot(r.our_growth_pct)]));
  const X = (v: number) => L + ((clampPlot(v) - axis.lo) / (axis.hi - axis.lo)) * (R - L);
  // No plus sign on ticks, so labels 20 points apart do not run together.
  const fmtTick = (v: number) => `${v}%`;

  return (
    <>
      <svg viewBox={`0 0 ${W} ${H}`} width="100%" role="img" aria-label="Our growth vs other brands' growth">
        {axis.ticks.map((v) => (
          <g key={`t${v}`}>
            <line x1={X(v)} x2={X(v)} y1={TOP - 6} y2={H - 10} stroke={grid} />
            <text x={X(v)} y={TOP - 12} fontSize={11} textAnchor="middle" fill={mute}>
              {fmtTick(v)}
            </text>
          </g>
        ))}
        <line x1={X(0)} x2={X(0)} y1={TOP - 6} y2={H - 10} stroke={zero} strokeWidth={1.5} />
        {rows.map((r, i) => {
          const y = TOP + i * RH + RH / 2;
          const other = r.other_growth_pct;
          const ours = r.our_growth_pct;
          const hi = other - ours >= 3;
          // The gap is from the true figures. Only the drawing is clamped.
          const gap = Math.round(other - ours);
          const offOther = clampPlot(other) !== other;
          const offOurs = clampPlot(ours) !== ours;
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
              <circle cx={X(other)} cy={y} r={8} fill={GREY}>
                <title>{`${r.category_name}, other brands: ${fmtTick(Math.round(other))}${offOther ? ' (past the chart edge)' : ''}`}</title>
              </circle>
              <circle cx={X(ours)} cy={y} r={8} fill={RED}>
                <title>{`${r.category_name}, our brands: ${fmtTick(Math.round(ours))}${offOurs ? ' (past the chart edge)' : ''}`}</title>
              </circle>
              <text
                x={W - 4}
                y={y + 4}
                fontSize={12}
                fontWeight={700}
                textAnchor="end"
                fill={gap > 0 ? (dark ? '#F2A3B0' : RED) : gap < 0 ? GREEN : mute}
              >
                {gap > 0 ? `${fmtNum(gap)} pts behind` : gap < 0 ? `${fmtNum(-gap)} pts ahead` : 'Level'}
              </text>
            </g>
          );
        })}
        <text x={X(0)} y={H - 1} fontSize={10} textAnchor="middle" fill={mute}>
          0%
        </text>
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
        {rows.some((r) => r.other_growth_pct > PLOT_MAX || r.our_growth_pct > PLOT_MAX || r.other_growth_pct < PLOT_MIN || r.our_growth_pct < PLOT_MIN) ? (
          <span>{`Markers past ±${PLOT_MAX}% sit at the edge. Hover for the true figure.`}</span>
        ) : null}
      </div>
    </>
  );
}
