import { useState } from 'react';
import { ALL_REASONS } from './constants';
import { useGenieScope, useOpenGenie } from './genieContext';
import { timeOf } from './format';
import { useShortcut, type Actions } from './hooks';
import { isGapReason } from './model';
import { SwapPanels } from './SwapPanels';
import type { CancelRow, PairDec, SwapItem } from './types';

interface Props {
  swap: SwapItem;
  labels: string[];
  cancel: CancelRow[];
  position: string;
  inOpenView: boolean;
  keysOn: boolean;
  actions: Actions;
  onDone: (leaves: boolean) => void;
}

export function SwapDetail({ swap: s, labels, cancel, position, inOpenView, keysOn, actions, onDone }: Props) {
  const [reasonsOpen, setReasonsOpen] = useState(false);
  const d = s.decision;
  const openGenie = useOpenGenie();
  useGenieScope({ kind: 'swap', swap: s });

  const approve = () => {
    void actions.decidePair(s, 'approve');
    onDone(inOpenView);
  };

  const reject = (reason: string) => {
    setReasonsOpen(false);
    void actions.decidePair(s, 'reject', reason);
    // A gap reason moves the product to opportunities, so it leaves this view.
    onDone(isGapReason(reason) || inOpenView);
  };

  useShortcut(keysOn, (key) => {
    if (key === 'a') approve();
    else if (key === 'r') setReasonsOpen(true);
  });

  return (
    <>
      <div className="dtop">
        <div className="pos">{position} · Product swaps</div>
        <h3>
          Is <span style={{ color: 'var(--accent)' }}>{s.own_name}</span> a fair alternative to {s.tp_name}?
        </h3>
        <div className="lead">
          Approve if a shopper looking for theirs would be well served by ours. A rejection for fit, format or dose
          moves the product into development opportunities.
        </div>
      </div>
      <div className="dbody">
        <SwapPanels swap={s} labels={labels} cancel={cancel} />
        {d ? (
          <div className="dsec">
            <DecidedLine decision={d} />
          </div>
        ) : null}
      </div>
      {reasonsOpen ? (
        <div className="reasons on">
          {ALL_REASONS.map((r) => (
            <button key={r} type="button" onClick={() => reject(r)}>
              {r}
            </button>
          ))}
        </div>
      ) : null}
      <div className="dact">
        <button type="button" className="btn ok" onClick={approve}>
          Approve swap<kbd>A</kbd>
        </button>
        <button type="button" className="btn" aria-expanded={reasonsOpen} onClick={() => setReasonsOpen((o) => !o)}>
          Reject<kbd>R</kbd>
        </button>
        <button type="button" className="btn ask" onClick={openGenie}>
          Ask about this
        </button>
        <span className="sp" />
        <button type="button" className="btn ghost" onClick={() => onDone(false)}>
          Skip<kbd>J</kbd>
        </button>
      </div>
    </>
  );
}

function DecidedLine({ decision }: { decision: PairDec }) {
  const when = timeOf(decision.decided_at);
  let text: string;
  let tone: 'ok' | 'no';
  if (decision.decision === 'approve') {
    text = '✓ Saved: swap approved';
    tone = 'ok';
  } else if (decision.decision === 'fair_match') {
    text = '✓ Saved: fair match confirmed by analyst';
    tone = 'ok';
  } else if (isGapReason(decision.reason)) {
    text = `Rejected: ${decision.reason} · Added to development opportunities`;
    tone = 'no';
  } else {
    text = `Saved: ${decision.reason ?? ''}`;
    tone = 'no';
  }
  return <div className={`decided ${tone}`}>{when ? `${text} · ${when}` : text}</div>;
}
