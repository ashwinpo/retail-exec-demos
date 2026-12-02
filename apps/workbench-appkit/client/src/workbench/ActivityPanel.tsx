import { useEffect, useState } from 'react';
import { fetchActivity } from './api';
import { timeOf } from './format';
import { OPP_LABEL } from './constants';
import { pairLabel } from './choices';
import type { ActivityRow, Model, OppKind, PairKind } from './types';

interface Props {
  model: Model | null;
  onClose: () => void;
}

const KIND_NAME: Record<ActivityRow['kind'], string> = {
  pair: 'Product swap',
  opportunity: 'Development opportunity',
  lot: 'Stock action',
};

function titleOf(r: ActivityRow, m: Model | null): string {
  if (r.kind === 'pair') {
    const name = m?.swaps.find((s) => s.pair_id === r.subject)?.tp_name;
    const verb = pairLabel(r.decision as PairKind, r.detail ?? undefined);
    return name ? `${verb}: ${name}` : verb;
  }
  if (r.kind === 'opportunity') {
    const name = m?.groups.find((g) => g.key === r.subject)?.title ?? r.subject;
    return `${OPP_LABEL[r.decision as OppKind]}: ${name}`;
  }
  const name = m?.lots.find((l) => l.lot_id === r.subject)?.product_name ?? r.subject;
  return `${r.decision}: ${name}`;
}

/** Slide-over with this session's saved decisions, read back from the server. */
export function ActivityPanel({ model, onClose }: Props) {
  return (
    <aside className="slide on" aria-label="Activity this session">
      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
        <h3>Activity this session</h3>
        <button type="button" className="btn" onClick={onClose}>
          Close
        </button>
      </div>
      <p style={{ fontSize: 12, color: 'var(--mute)', marginTop: 6 }}>
        In the live app this reads back from Lakebase. Each row is one decision with your name on it.
      </p>
      <ActivityList model={model} />
    </aside>
  );
}

function ActivityList({ model }: { model: Model | null }) {
  const [rows, setRows] = useState<ActivityRow[] | null>(null);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let alive = true;
    fetchActivity()
      .then((r) => {
        if (alive) setRows(r);
      })
      .catch(() => {
        if (alive) setFailed(true);
      });
    return () => {
      alive = false;
    };
  }, []);

  if (failed) return <p className="none">Activity is unavailable. Try again in a moment.</p>;
  if (rows === null) return <p className="none">Loading...</p>;
  if (rows.length === 0) return <p style={{ color: 'var(--mute)' }}>Nothing yet.</p>;

  return (
    <div style={{ marginTop: 10 }}>
      {rows.map((r) => (
        <div className="lg" key={`${r.decided_at}-${r.kind}-${r.subject}`}>
          <b>{titleOf(r, model)}</b>
          <div style={{ color: 'var(--mute)', fontSize: 12 }}>
            {KIND_NAME[r.kind]} · {timeOf(r.decided_at)}
          </div>
        </div>
      ))}
    </div>
  );
}
