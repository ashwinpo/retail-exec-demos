import { CAT_TAIL, LEVER, RED } from './constants';
import { fmtNum } from './format';
import type { CancelRow } from './types';

interface Props {
  rows: CancelRow[];
  subclass: string;
}

/** Cancellation themes for one subclass: specific reasons by share, then the catch-all reasons. */
export function CancelPanel({ rows, subclass }: Props) {
  const header = (
    <div className="h">
      Why subscribers cancel · {subclass} <i>ai_classify over cancel reasons · SQL aggregate</i>
    </div>
  );

  if (rows.length === 0) {
    return (
      <div className="panel wide">
        {header}
        <div className="none">No cancellation mix for this subclass yet.</div>
      </div>
    );
  }

  const specific = rows.filter((r) => !CAT_TAIL.includes(r.theme)).sort((a, b) => b.share_pct - a.share_pct);
  const tail = rows.filter((r) => CAT_TAIL.includes(r.theme));
  const top = specific[0];
  const oos = rows.find((r) => r.theme.startsWith('Out of stock'));
  const oosHigh = !!oos && oos.share_pct >= 5;
  const max = Math.max(1, ...rows.map((r) => r.share_pct));
  const isHigh = (r: CancelRow) => r.theme.startsWith('Out of stock') && r.share_pct >= 5;

  return (
    <div className="panel wide">
      {header}
      {specific.map((r) => (
        <Bar key={r.theme} row={r} max={max} color={isHigh(r) ? RED : '#8A94A3'} muted={false} />
      ))}
      {tail.length > 0 ? <div style={{ borderTop: '1px dashed var(--line)', margin: '6px 0 2px' }} /> : null}
      {tail.map((r) => (
        <Bar key={r.theme} row={r} max={max} color="#D5DAE1" muted />
      ))}
      <div className="cap">
        {top ? (
          <>
            Top reason: {top.theme.toLowerCase()} ({fmtNum(top.share_pct)}%), which points to{' '}
            {LEVER[top.theme] ?? 'the product'}.
          </>
        ) : null}
        {oosHigh && oos ? (
          <>
            {' '}
            Out of stock is {fmtNum(oos.share_pct)}% here; see{' '}
            <a href="#lots" className="cancel-link">
              expiring lots and stock
            </a>
            .
          </>
        ) : null}
      </div>
    </div>
  );
}

function Bar({ row, max, color, muted }: { row: CancelRow; max: number; color: string; muted: boolean }) {
  return (
    <div
      style={{
        display: 'grid',
        gridTemplateColumns: '200px 1fr 44px',
        gap: 8,
        alignItems: 'center',
        fontSize: 12,
        margin: '4px 0',
      }}
    >
      <span style={{ color: muted ? 'var(--mute)' : 'var(--ink2)' }}>{row.theme}</span>
      <span style={{ background: '#EEF0F3', borderRadius: 4, height: 12, display: 'block' }}>
        <span
          style={{
            display: 'block',
            height: 12,
            borderRadius: 4,
            width: `${(row.share_pct / max) * 100}%`,
            background: color,
          }}
        />
      </span>
      <b style={{ textAlign: 'right' }}>{`${fmtNum(row.share_pct)}%`}</b>
    </div>
  );
}
