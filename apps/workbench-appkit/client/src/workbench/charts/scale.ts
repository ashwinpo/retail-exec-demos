/** Growth figures are plotted within this range. A value outside it is drawn at the edge; its label keeps the true number. */
export const PLOT_MIN = -100;
export const PLOT_MAX = 100;

export function clampPlot(v: number): number {
  return Math.max(PLOT_MIN, Math.min(PLOT_MAX, v));
}

/**
 * Axis for values that can be negative or positive. The axis always includes 0. Ticks are every 10, 20 or 50 points.
 * Ten points up to a span of 40, twenty up to 160, fifty beyond that, so tick labels never run together.
 */
export function niceAxis(values: number[]): { lo: number; hi: number; step: number; ticks: number[] } {
  const lowest = Math.min(0, ...values);
  const highest = Math.max(0, ...values);
  const span = Math.max(10, highest - lowest);
  const step = span <= 40 ? 10 : span <= 160 ? 20 : 50;
  const lo = Math.floor(lowest / step) * step;
  let hi = Math.ceil(highest / step) * step;
  if (hi === lo) hi = lo + step;
  const ticks: number[] = [];
  for (let v = lo; v <= hi; v += step) ticks.push(v);
  return { lo, hi, step, ticks };
}
