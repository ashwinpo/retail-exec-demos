import { useEffect, useState } from 'react';
import type { V2Key } from './data';

type Step = { label: string; keys: V2Key[] };

/** Start screen while the snapshot tables load. Shows what is loading, progress, elapsed time,
 *  a note when the SQL warehouse is waking up, and a retry on failure. */
export function LoadScreen({
  steps,
  done,
  total,
  error,
  onRetry,
}: {
  steps: Step[];
  done: V2Key[];
  total: number;
  error: string | null;
  onRetry: () => void;
}) {
  const [secs, setSecs] = useState(0);
  useEffect(() => {
    if (error) return;
    const t0 = performance.now();
    const id = window.setInterval(() => setSecs(Math.floor((performance.now() - t0) / 1000)), 250);
    return () => window.clearInterval(id);
  }, [error]);
  const pct = Math.round((done.length / Math.max(total, 1)) * 100);
  const slow = !error && secs >= 8;
  return (
    <div className="loadscreen" role={error ? 'alert' : 'status'} aria-busy={!error} aria-live="polite">
      <div className="ls-card">
        <div className="ls-kicker">Assortment Workbench</div>
        <h2 className="ls-title">{error ? 'The workbench could not load' : 'Preparing this week’s view'}</h2>
        <p className="ls-sub">
          {error
            ? `One of the data requests failed: ${error}.`
            : 'Reading the precomputed tables for growth, price, swaps, gaps and expiring stock.'}
        </p>
        <div className="ls-bar" aria-hidden="true">
          <i style={{ width: `${error ? pct : Math.max(pct, 4)}%` }} className={error ? 'err' : ''} />
        </div>
        <div className="ls-meta">
          <span>{`${done.length} of ${total} tables`}</span>
          {!error ? <span>{`${secs} s`}</span> : null}
        </div>
        <ul className="ls-steps">
          {steps.map((st) => {
            const n = st.keys.filter((k) => done.includes(k)).length;
            const state = n === st.keys.length ? 'ls-ok' : error ? 'ls-fail' : n > 0 ? 'ls-run' : 'ls-wait';
            return (
              <li key={st.label} className={state}>
                <b aria-hidden="true">{state === 'ls-ok' ? '✓' : state === 'ls-fail' ? '!' : ''}</b>
                <span>{st.label}</span>
              </li>
            );
          })}
        </ul>
        {slow ? (
          <p className="ls-note">
            Taking longer than usual. The SQL warehouse is probably starting up, which can take up to a minute after a
            quiet period. It stays warm once it is running.
          </p>
        ) : null}
        {error ? (
          <button type="button" className="btn primary" onClick={onRetry}>
            Try again
          </button>
        ) : null}
      </div>
    </div>
  );
}
