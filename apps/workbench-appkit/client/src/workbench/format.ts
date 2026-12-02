export function fmtNum(value: number): string {
  return Math.round(value).toLocaleString('en-US');
}

/** Growth values are percentages, so 23 renders as "+23%". */
export function fmtPct(value: number): string {
  const rounded = Math.round(value);
  return `${rounded > 0 ? '+' : ''}${rounded}%`;
}

export function timeOf(iso: string): string {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  return d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
}

export function dateLabel(value: string): string {
  const d = new Date(value);
  if (Number.isNaN(d.getTime())) return value;
  return d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' });
}

export function todayLabel(): string {
  const d = new Date();
  const weekday = d.toLocaleDateString('en-GB', { weekday: 'long' });
  const rest = d.toLocaleDateString('en-GB', { day: 'numeric', month: 'long' });
  return `${weekday}, ${rest}`;
}

/** The twelve months ending in the month of `asof`, oldest first. */
export function monthLabels(asof: string): string[] {
  const parsed = new Date(asof);
  const end = Number.isNaN(parsed.getTime()) ? new Date() : parsed;
  const labels: string[] = [];
  for (let i = 11; i >= 0; i--) {
    const d = new Date(end.getFullYear(), end.getMonth() - i, 1);
    labels.push(d.toLocaleDateString('en-GB', { month: 'short' }));
  }
  return labels;
}

export function plural(count: number, one: string, many: string): string {
  return `${fmtNum(count)} ${count === 1 ? one : many}`;
}
