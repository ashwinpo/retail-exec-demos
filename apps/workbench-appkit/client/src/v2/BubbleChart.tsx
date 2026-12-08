import { useMemo, useState } from 'react';
import { pct, sgn, usd } from './format';
import type { Category, Thresholds } from './types';

const W = 680;
const H = 370;
const M = { l: 44, r: 16, t: 18, b: 38 };
/** Plotted growth is clamped so one outlier cannot flatten the chart. Labels and tooltips keep the true figure. */
export const GROWTH_CLAMP = 100;

export interface Scale {
  xMin: number;
  xMax: number;
  yMax: number;
  X: (v: number) => number;
  Y: (v: number) => number;
  xTicks: number[];
  yTicks: number[];
  clamped: boolean;
}

let measureCtx: CanvasRenderingContext2D | null | undefined;
/** Width of a label in SVG user units (the chart's viewBox), measured with the page font. Falls back to an estimate. */
export function textWidth(text: string, size: number, weight: number): number {
  if (measureCtx === undefined) {
    try {
      measureCtx = typeof document !== 'undefined' ? document.createElement('canvas').getContext('2d') : null;
    } catch {
      measureCtx = null;
    }
  }
  if (!measureCtx) return text.length * size * (weight >= 600 ? 0.6 : 0.55);
  const family = typeof document !== 'undefined' ? getComputedStyle(document.body).fontFamily : 'sans-serif';
  measureCtx.font = `${weight} ${size}px ${family}`;
  return measureCtx.measureText(text).width;
}

const niceStep = (span: number): number => (span > 120 ? 40 : span > 60 ? 20 : span > 25 ? 10 : 5);

/** Axis domain from the data: negative growth extends left of zero; share axis zooms to the data. Pure, for tests. */
export function scaleFor(
  cats: { growth: number; share: number }[],
  t: Pick<Thresholds, 'growthMin' | 'shareMax'>,
  zoom = false
): Scale {
  const gs = cats.map((c) => Math.max(-GROWTH_CLAMP, Math.min(GROWTH_CLAMP, c.growth)));
  // Zoomed, the axis starts just below the slowest category shown instead of at zero, so close categories separate.
  const lo = zoom ? Math.min(...gs) - 2 : Math.min(0, ...gs);
  const hi = zoom ? Math.max(...gs) + 2 : Math.max(t.growthMin * 2, ...gs);
  const step = zoom ? (hi - lo > 30 ? 10 : hi - lo > 12 ? 5 : 2) : niceStep(hi - lo);
  const xMin = zoom ? Math.floor(lo / step) * step : lo < 0 ? Math.floor((lo - 2) / step) * step : 0;
  const clamped = cats.some((c) => c.growth > GROWTH_CLAMP);
  const xMaxRaw = Math.ceil(hi / step) * step;
  const xMax = clamped ? GROWTH_CLAMP : zoom ? xMaxRaw : Math.ceil((hi + 2) / step) * step;
  const sMax = zoom
    ? Math.max(t.shareMax + 5, ...cats.map((c) => c.share))
    : Math.max(t.shareMax * 1.6, ...cats.map((c) => c.share));
  const yStep = sMax > 60 ? 20 : zoom ? 5 : 10;
  const yMax = Math.min(100, Math.ceil((sMax + 4) / yStep) * yStep);
  const iw = W - M.l - M.r;
  const ih = H - M.t - M.b;
  const X = (v: number) => M.l + ((Math.max(-GROWTH_CLAMP, Math.min(GROWTH_CLAMP, v)) - xMin) / (xMax - xMin)) * iw;
  const Y = (v: number) => M.t + (1 - Math.min(v, yMax) / yMax) * ih;
  const xTicks: number[] = [];
  for (let v = xMin; v <= xMax + 1e-9; v += step) xTicks.push(v);
  if (clamped && xTicks[xTicks.length - 1] !== GROWTH_CLAMP) {
    if (GROWTH_CLAMP - xTicks[xTicks.length - 1] < step / 2) xTicks.pop();
    xTicks.push(GROWTH_CLAMP);
  }
  const yTicks: number[] = [];
  for (let v = 0; v <= yMax + 1e-9; v += yStep) yTicks.push(v);
  return { xMin, xMax, yMax, X, Y, xTicks, yTicks, clamped };
}

interface Props {
  cats: Category[];
  t: Thresholds;
  selected: string | null;
  waiting: (c: Category) => number;
  onSelect: (c: Category) => void;
}

/**
 * Categories for the zoomed view: the ones in the shaded zone, plus any others inside the box around them (padded by
 * half its size), so the zoom never hides a neighbour that would change how the cluster reads.
 */
export function nearZone<T extends { growth: number; share: number; inZone?: boolean; focus?: boolean }>(
  cats: T[],
  t: Pick<Thresholds, 'growthMin' | 'shareMax'>
): T[] {
  const flagged = cats.some((c) => c.inZone !== undefined);
  const inZone = flagged
    ? cats.filter((c) => c.inZone || c.focus)
    : cats.filter((c) => c.growth >= t.growthMin && c.share < t.shareMax);
  if (inZone.length < 2) return cats;
  const g = inZone.map((c) => c.growth);
  const sh = inZone.map((c) => c.share);
  const gPad = Math.max(4, (Math.max(...g) - Math.min(...g)) / 2);
  const sPad = Math.max(4, (Math.max(...sh) - Math.min(...sh)) / 2);
  return cats.filter(
    (c) =>
      c.growth >= Math.min(...g) - gPad &&
      c.growth <= Math.max(...g) + gPad &&
      c.share >= Math.min(...sh) - sPad &&
      c.share <= Math.max(...sh) + sPad
  );
}

export function BubbleChart({ cats: all, t, selected, waiting, onSelect }: Props) {
  const [tip, setTip] = useState<{ c: Category; x: number; y: number } | null>(null);
  const near = nearZone(all, t);
  const [zoom, setZoom] = useState(false);
  const canZoom = near.length >= 2 && near.length < all.length;
  const zoomed = zoom && canZoom;
  const cats = zoomed ? near : all;
  const sc = useMemo(() => scaleFor(cats, t, zoomed), [cats, t, zoomed]);
  // Red = the picks from the ranked list (wb_category_rank), the same categories as the Start here tiles.
  const isFocus = (c: Category) => c.focus;
  const maxNet = Math.max(1, ...all.map((c) => c.net52));
  const R = (net: number) => Math.sqrt(net / maxNet) * 15 + 3;

  const labels = useMemo(() => {
    const boxes = cats.map((c) => ({ x: sc.X(c.growth), y: sc.Y(c.share), r: R(c.net52) }));
    const placed: { x: number; y: number; w: number; h: number }[] = [];
    const out: { c: Category; x: number; y: number; lead: [number, number, number, number] | null }[] = [];
    const fs = 12;
    const pad = 3;
    const overlaps = (bx: { x: number; y: number; w: number; h: number }) => {
      if (bx.x < M.l || bx.x + bx.w > W - 2 || bx.y < 2 || bx.y + bx.h > H - M.b) return true;
      for (const p of placed)
        if (!(bx.x + bx.w < p.x || p.x + p.w < bx.x || bx.y + bx.h < p.y || p.y + p.h < bx.y)) return true;
      for (const c of boxes) {
        const nx = Math.max(bx.x, Math.min(c.x, bx.x + bx.w));
        const ny = Math.max(bx.y, Math.min(c.y, bx.y + bx.h));
        if ((nx - c.x) ** 2 + (ny - c.y) ** 2 < (c.r + 1) ** 2) return true;
      }
      return false;
    };
    const order = [...cats].sort((a, c) => Number(isFocus(c)) - Number(isFocus(a)) || c.net52 - a.net52);
    for (const c of order) {
      const cx = sc.X(c.growth);
      const cy = sc.Y(c.share);
      const r = R(c.net52);
      const w = textWidth(c.name, fs, isFocus(c) ? 600 : 400) + pad;
      const h = fs + 3;
      const cands: [number, number][] = [
        [cx + r + 5, cy - h / 2],
        [cx - r - 5 - w, cy - h / 2],
        [cx - w / 2, cy - r - 4 - h],
        [cx - w / 2, cy + r + 3],
        [cx + r * 0.7 + 4, cy - r * 0.7 - h],
        [cx + r * 0.7 + 4, cy + r * 0.7],
        [cx - r * 0.7 - 4 - w, cy - r * 0.7 - h],
        [cx - r * 0.7 - 4 - w, cy + r * 0.7],
      ];
      let ok: { x: number; y: number; w: number; h: number } | null = null;
      let lead: [number, number, number, number] | null = null;
      for (const [x, y] of cands) {
        const bx = { x, y, w, h };
        if (!overlaps(bx)) {
          ok = bx;
          break;
        }
      }
      if (!ok) {
        outer: for (const d of [16, 28, 40, 56]) {
          for (const ang of [-90, -60, -120, -30, -150, 90, 60, 120, 0, 180]) {
            const a = (ang * Math.PI) / 180;
            const px = cx + Math.cos(a) * (r + d);
            const py = cy + Math.sin(a) * (r + d);
            const bxx = Math.cos(a) > 0.3 ? px : Math.cos(a) < -0.3 ? px - w : px - w / 2;
            const bx = { x: bxx, y: py - h / 2, w, h };
            if (!overlaps(bx)) {
              ok = bx;
              lead = [cx + Math.cos(a) * r, cy + Math.sin(a) * r, px, py];
              break outer;
            }
          }
        }
      }
      if (!ok && isFocus(c)) {
        // A pick always gets a label: stack it in a free column beside the cluster, with a leader line.
        const colX = Math.min(W - M.r - w - 2, Math.max(...boxes.map((b) => b.x + b.r)) + 18);
        for (let k = 0; k < 24 && !ok; k++) {
          for (const sgnY of [-1, 1]) {
            const y = cy - h / 2 + sgnY * k * (h + 2);
            const bx = { x: colX, y, w, h };
            if (!overlaps(bx)) {
              ok = bx;
              lead = [cx + r, cy, colX - 2, y + h / 2];
              break;
            }
          }
        }
      }
      if (!ok) continue;
      placed.push(ok);
      out.push({ c, x: ok.x, y: ok.y + fs - 1, lead });
    }
    return out;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [cats, sc]);

  const zoneX = sc.X(Math.max(0, t.growthMin));
  return (
    <div style={{ position: 'relative' }}>
      {canZoom ? (
        <button type="button" className="btn ghost sm zoombtn" aria-pressed={zoomed} onClick={() => setZoom(!zoomed)}>
          {zoomed ? `Show all ${all.length} categories` : 'Zoom to the shaded zone'}
        </button>
      ) : null}
      <svg
        className={selected ? 'bub dim' : 'bub'}
        viewBox={`0 0 ${W} ${H}`}
        role="img"
        aria-label="Category growth against GNC brand share"
      >
        <g className="grid">
          {sc.yTicks.map((v) => (
            <line key={v} x1={M.l} x2={W - M.r} y1={sc.Y(v)} y2={sc.Y(v)} />
          ))}
          {sc.xMin < 0 ? <line className="zero" x1={sc.X(0)} x2={sc.X(0)} y1={M.t} y2={sc.Y(0)} /> : null}
        </g>
        {t.nZone === 0 && t.nEligible > 0 ? null : (
          <rect
            className="zone"
            x={zoneX}
            y={sc.Y(t.shareMax)}
            width={Math.max(0, sc.X(sc.xMax) - zoneX)}
            height={sc.Y(0) - sc.Y(t.shareMax)}
            rx={4}
          />
        )}
        <g className="axis">
          {sc.yTicks.map((v) => (
            <text key={v} x={M.l - 8} y={sc.Y(v) + 4} textAnchor="end">{`${v}%`}</text>
          ))}
          {sc.xTicks.map((v) => (
            <text key={v} x={sc.X(v)} y={H - M.b + 18} textAnchor="middle">
              {`${v > 0 ? '+' : v < 0 ? '−' : ''}${Math.abs(v)}%${sc.clamped && v === GROWTH_CLAMP ? ' or more' : ''}`}
            </text>
          ))}
          <text x={W - M.r} y={H - 4} textAnchor="end">
            Category growth, last 52 weeks →
          </text>
          <text x={M.l} y={M.t - 6} textAnchor="start" style={{ fontSize: 11 }}>
            ↑ GNC share of category sales
          </text>
        </g>
        {[...cats]
          .sort((a, c) => Number(isFocus(a)) - Number(isFocus(c)) || c.net52 - a.net52)
          .map((c) => (
            <circle
              key={c.name}
              className={`b ${isFocus(c) ? 'focus' : 'other'} ${selected === c.slug ? 'sel' : ''}`}
              cx={sc.X(c.growth)}
              cy={sc.Y(c.share)}
              r={R(c.net52)}
              tabIndex={0}
              role="button"
              aria-label={`${c.name}: growth ${sgn(c.growth)}, GNC share ${pct(c.share)}`}
              onMouseMove={(e) => setTip({ c, x: e.clientX, y: e.clientY })}
              onMouseLeave={() => setTip(null)}
              onClick={() => onSelect(c)}
              onKeyDown={(e) => {
                if (e.key === 'Enter' || e.key === ' ') onSelect(c);
              }}
            />
          ))}
        {/* The pick number inside each red bubble matches its Start here tile, so the link holds even in a cluster. */}
        {cats
          .filter((c) => isFocus(c) && c.rank !== null)
          .map((c) => (
            <text
              key={`n-${c.name}`}
              className="pickno"
              x={sc.X(c.growth)}
              y={sc.Y(c.share) + 4}
              textAnchor="middle"
              pointerEvents="none"
            >
              {c.rank}
            </text>
          ))}
        {labels.map(({ c, x, y, lead }) => (
          <g key={c.name}>
            {lead ? (
              <line
                x1={lead[0]}
                y1={lead[1]}
                x2={lead[2]}
                y2={lead[3]}
                stroke="#B9B2AA"
                strokeWidth={1}
                pointerEvents="none"
              />
            ) : null}
            <text className={`lbl ${isFocus(c) ? 'focus' : ''} ${selected === c.slug ? 'sel' : ''}`} x={x} y={y}>
              {c.name}
            </text>
          </g>
        ))}
      </svg>
      {tip ? (
        <div
          className="tip"
          style={{ display: 'block', left: Math.min(tip.x + 14, window.innerWidth - 260), top: tip.y + 14 }}
        >
          <b>{tip.c.name}</b>
          <div className="r">
            <span>Growth</span>
            <span>{sgn(tip.c.growth)}</span>
          </div>
          <div className="r">
            <span>GNC share</span>
            <span>{pct(tip.c.share)}</span>
          </div>
          <div className="r">
            <span>Ours / theirs growth</span>
            <span>{`${sgn(tip.c.ourGrowth)} / ${sgn(tip.c.otherGrowth)}`}</span>
          </div>
          {tip.c.price?.ok && tip.c.price.gnc !== null && tip.c.price.other !== null ? (
            <>
              <div className="r">
                <span>{`Median price ${tip.c.price.label}, ours`}</span>
                <span>{usd(tip.c.price.gnc)}</span>
              </div>
              <div className="r">
                <span>{`Median price ${tip.c.price.label}, others`}</span>
                <span>{usd(tip.c.price.other)}</span>
              </div>
            </>
          ) : (
            <div className="r">
              <span>Price</span>
              <span>not enough data</span>
            </div>
          )}
          <div className="r">
            <span>Decisions waiting</span>
            <span>{waiting(tip.c)}</span>
          </div>
        </div>
      ) : null}
    </div>
  );
}
