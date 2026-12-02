import { fmtNum } from '../format';

export interface BarItem {
  label: string;
  value: number;
  color: string;
}

interface Props {
  items: BarItem[];
  unit?: string;
}

/** Horizontal bars on a shared scale. */
export function HBars({ items, unit = '' }: Props) {
  const mx = Math.max(1, ...items.map((i) => i.value));
  return (
    <>
      {items.map((i) => (
        <div
          key={i.label}
          style={{
            display: 'grid',
            gridTemplateColumns: '150px 1fr 64px',
            gap: 8,
            alignItems: 'center',
            fontSize: 12,
            margin: '5px 0',
          }}
        >
          <span style={{ color: 'var(--ink2)' }}>{i.label}</span>
          <span style={{ background: '#EEF0F3', borderRadius: 4, height: 14, display: 'block' }}>
            <span
              style={{
                display: 'block',
                height: 14,
                borderRadius: 4,
                width: `${(Math.max(0, i.value) / mx) * 100}%`,
                background: i.color,
              }}
            />
          </span>
          <b style={{ textAlign: 'right' }}>
            {fmtNum(i.value)}
            {unit}
          </b>
        </div>
      ))}
    </>
  );
}
