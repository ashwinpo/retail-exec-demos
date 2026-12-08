import { useState } from 'react';
import { RED } from '../constants';
import { fmtNum } from '../format';
import type { Category } from '../types';
import { clampPlot, PLOT_MAX, PLOT_MIN } from './scale';

interface Props {
  rows: Category[];
  dark: boolean;
  /** Selected category name, or null. Selection dims the other bubbles. */
  selected?: string | null;
  onSelect?: (category: string | null) => void;
}

const W = 600;
const H = 360;
const P = { l: 50, r: 20, t: 20, b: 46 };

export function Bubble({ rows, dark, selected = null, onSelect }: Props) {
  const [hover, setHover] = useState<string | null>(null);
  const focus = hover ?? selected;
  const ink = dark ? '#C9CED6' : '#3B4250';
  const grid = dark ? '#262C36' : '#EEF0F3';
  const mute = dark ? '#7A828F' : '#8A929E';
  const bg = dark ? '#161A21' : '#fff';
  // Plotted growth is clamped so one outlier cannot stretch the axis. The tooltip keeps the true figure.
  const growths = rows.map((r) => clampPlot(r.growth_pct));
  const shares = rows.map((r) => r.our_share_pct);
  const maxNet = Math.max(1, ...rows.map((r) => r.net52));

  const xmin = Math.floor(Math.min(0, ...growths)) - 4;
  const xmax = Math.ceil(Math.max(10, ...growths)) + 4;
  const ymax = Math.max(20, Math.ceil((Math.max(0, ...shares) + 5) / 10) * 10);
  const X = (v: number) => P.l + ((v - xmin) / (xmax - xmin)) * (W - P.l - P.r);
  const Y = (v: number) => P.t + (1 - v / ymax) * (H - P.t - P.b);
  const radius = (net: number) => 6 + Math.sqrt(net / maxNet) * 22;

  const yTicks: number[] = [];
  for (let v = 0; v <= ymax; v += 10) yTicks.push(v);
  const xTicks: number[] = [];
  for (let v = Math.ceil(xmin / 10) * 10; v <= xmax; v += 10) xTicks.push(v);

  const points = rows
    .map((r) => ({
      name: r.category_name,
      x: X(clampPlot(r.growth_pct)),
      y: Y(r.our_share_pct),
      r: radius(r.net52),
      hi: r.opportunity,
      share: r.our_share_pct,
    }))
    .sort((a, b) => b.r - a.r);

  // Label layout. Highlighted bubbles cluster in the shaded zone, so their labels stack in a column
  // inside the zone with leader lines. Other labels try right, left, above, below and skip any spot that
  // collides with a placed label or a bubble.
  type Box = { x0: number; y0: number; x1: number; y1: number };
  const textW = (t: string, bold: boolean) => t.length * (bold ? 7 : 6.6);
  const hit = (a: Box, b: Box) => a.x0 < b.x1 && b.x0 < a.x1 && a.y0 < b.y1 && b.y0 < a.y1;
  const discs: Box[] = points.map((p) => ({ x0: p.x - p.r, y0: p.y - p.r, x1: p.x + p.r, y1: p.y + p.r }));
  const placed: Box[] = [];
  type Label = {
    key: string;
    text: string;
    x: number;
    y: number;
    anchor: 'start' | 'end' | 'middle';
    hi: boolean;
    lead?: [number, number, number, number];
  };
  const labels: Label[] = [];

  const hiPts = points.filter((p) => p.hi).sort((p, q) => p.y - q.y);
  if (hiPts.length) {
    const longest = Math.max(...hiPts.map((p) => textW(`${p.name} · ${fmtNum(p.share)}%`, true)));
    const colX = Math.min(W - P.r - longest, Math.max(...hiPts.map((p) => p.x + p.r)) + 34);
    const step = 17;
    const top = Math.max(P.t + 12, Y(20) + 16);
    hiPts.forEach((p, i) => {
      const text = `${p.name} · ${fmtNum(p.share)}%`;
      const y = Math.min(top + i * step, Y(0) - 6 - (hiPts.length - 1 - i) * step);
      labels.push({
        key: p.name,
        text,
        x: colX,
        y,
        anchor: 'start',
        hi: true,
        lead: [p.x + p.r * 0.7, p.y, colX - 5, y - 4],
      });
      placed.push({ x0: colX, y0: y - 12, x1: colX + textW(text, true), y1: y + 3 });
    });
  }
  for (const p of points.filter((q) => !q.hi)) {
    const w = textW(p.name, false);
    const tries: Array<[number, number, 'start' | 'end' | 'middle', Box]> = [
      [p.x + p.r + 7, p.y + 4, 'start', { x0: p.x + p.r + 5, y0: p.y - 8, x1: p.x + p.r + 9 + w, y1: p.y + 6 }],
      [p.x - p.r - 7, p.y + 4, 'end', { x0: p.x - p.r - 9 - w, y0: p.y - 8, x1: p.x - p.r - 5, y1: p.y + 6 }],
      [p.x, p.y - p.r - 7, 'middle', { x0: p.x - w / 2, y0: p.y - p.r - 19, x1: p.x + w / 2, y1: p.y - p.r - 4 }],
      [p.x, p.y + p.r + 15, 'middle', { x0: p.x - w / 2, y0: p.y + p.r + 3, x1: p.x + w / 2, y1: p.y + p.r + 18 }],
    ];
    const own = discs[points.indexOf(p)];
    const ok = tries.find(
      ([, , , box]) =>
        box.x0 >= P.l + 4 &&
        box.x1 <= W - 2 &&
        box.y0 >= 0 &&
        box.y1 <= H - P.b &&
        !placed.some((q) => hit(q, box)) &&
        !discs.some((d) => d !== own && hit(d, box))
    );
    if (!ok) continue;
    const [x, y, anchor, box] = ok;
    labels.push({ key: p.name, text: p.name, x, y, anchor, hi: false });
    placed.push(box);
  }

  // Tooltip follows mouse hover and keyboard focus. A mouse click does not keep it open.
  const tip = hover ? points.find((p) => p.name === hover) : undefined;
  const tipRow = tip ? rows.find((r) => r.category_name === tip.name) : undefined;

  return (
    <div style={{ position: 'relative' }}>
      <svg
        viewBox={`0 0 ${W} ${H}`}
        width="100%"
        role="group"
        aria-label="Category growth vs our share. Each bubble is a category; select one to see what is waiting in it."
      >
        <rect
          x={X(10)}
          y={Y(20)}
          width={X(xmax) - X(10)}
          height={Y(0) - Y(20)}
          rx={10}
          fill={dark ? '#26181C' : '#FDF1F3'}
        />
        {yTicks.map((v) => (
          <g key={`y${v}`}>
            <line x1={P.l} x2={W - P.r} y1={Y(v)} y2={Y(v)} stroke={grid} />
            <text x={P.l - 10} y={Y(v) + 4} fontSize={11} textAnchor="end" fill={mute}>
              {`${v}%`}
            </text>
          </g>
        ))}
        {xTicks.map((v) => (
          <text key={`x${v}`} x={X(v)} y={H - P.b + 18} fontSize={11} textAnchor="middle" fill={mute}>
            {`${v > 0 ? '+' : ''}${v}%`}
          </text>
        ))}
        <line x1={X(0)} x2={X(0)} y1={P.t} y2={Y(0)} stroke={dark ? '#3A414D' : '#D5DAE1'} strokeDasharray="3 3" />
        <text x={(P.l + W - P.r) / 2} y={H - 6} fontSize={12} textAnchor="middle" fill={ink}>
          {'Category growth vs last year →'}
        </text>
        <text transform={`translate(14 ${(P.t + Y(0)) / 2}) rotate(-90)`} fontSize={12} textAnchor="middle" fill={ink}>
          {"Our brands' share →"}
        </text>
        {points.map((p) => {
          const on = focus === p.name;
          const dim = focus !== null && !on;
          const pick = () => onSelect?.(selected === p.name ? null : p.name);
          return (
            <circle
              key={p.name}
              cx={p.x}
              cy={p.y}
              r={p.r}
              fill={p.hi ? RED : dark ? '#4A5361' : '#C9CFD7'}
              fillOpacity={dim ? 0.3 : p.hi ? 0.92 : 0.9}
              stroke={on ? (dark ? '#fff' : '#14171C') : bg}
              strokeWidth={on ? 3 : 2}
              style={{ cursor: onSelect ? 'pointer' : 'default', transition: 'fill-opacity 120ms' }}
              tabIndex={onSelect ? 0 : -1}
              role={onSelect ? 'button' : undefined}
              aria-label={`${p.name}: growth ${fmtNum(rows.find((r) => r.category_name === p.name)?.growth_pct ?? 0)}%, our share ${fmtNum(p.share)}%`}
              aria-pressed={onSelect ? selected === p.name : undefined}
              onMouseEnter={() => setHover(p.name)}
              onMouseLeave={() => setHover(null)}
              onClick={pick}
              onKeyDown={(e) => {
                if (e.key === 'Enter' || e.key === ' ') {
                  e.preventDefault();
                  pick();
                }
              }}
            />
          );
        })}
        {labels.map((l) =>
          l.lead ? (
            <line
              key={`k${l.key}`}
              x1={l.lead[0]}
              y1={l.lead[1]}
              x2={l.lead[2]}
              y2={l.lead[3]}
              stroke={RED}
              strokeWidth={1}
              strokeOpacity={0.6}
              style={{ pointerEvents: 'none' }}
            />
          ) : null
        )}
        {labels.map((l) => (
          <text
            key={`l${l.key}`}
            x={l.x}
            y={l.y}
            textAnchor={l.anchor}
            fontSize={12}
            fontWeight={l.hi || focus === l.key ? 700 : 500}
            fill={l.hi || focus === l.key ? (dark ? '#fff' : '#14171C') : ink}
            opacity={focus !== null && focus !== l.key ? 0.35 : 1}
            style={{ pointerEvents: 'none' }}
            paintOrder="stroke"
            stroke={bg}
            strokeWidth={3}
            strokeLinejoin="round"
          >
            {l.text}
          </text>
        ))}
      </svg>
      {tip && tipRow ? (
        <div
          className="bubtip"
          style={{
            left: `${(tip.x / W) * 100}%`,
            top: `${((tip.y - tip.r) / H) * 100}%`,
            transform: tip.x > W * 0.6 ? 'translate(-100%, -110%)' : 'translate(-10%, -110%)',
          }}
        >
          <b>{tip.name}</b>
          <span>{`Growth ${tipRow.growth_pct >= 0 ? '+' : ''}${fmtNum(tipRow.growth_pct)}% · our share ${fmtNum(tipRow.our_share_pct)}%`}</span>
          <span>{`Our brands ${tipRow.our_growth_pct >= 0 ? '+' : ''}${fmtNum(tipRow.our_growth_pct)}% vs other brands ${tipRow.other_growth_pct >= 0 ? '+' : ''}${fmtNum(tipRow.other_growth_pct)}%`}</span>
          {tipRow.growth_pct > PLOT_MAX || tipRow.growth_pct < PLOT_MIN ? (
            <span>{`Past the chart edge, drawn at ${tipRow.growth_pct > 0 ? '+' : ''}${tipRow.growth_pct > 0 ? PLOT_MAX : PLOT_MIN}%`}</span>
          ) : null}
          {onSelect ? <i>{selected === tip.name ? 'Click to clear' : 'Click to select'}</i> : null}
        </div>
      ) : null}
    </div>
  );
}
