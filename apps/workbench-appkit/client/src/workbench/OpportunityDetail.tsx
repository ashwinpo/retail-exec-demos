import { useState } from 'react';
import { CancelPanel } from './CancelPanel';
import { CandidateTable } from './CandidateTable';
import { LAUNCH_COST_PTS } from './constants';
import { fmtNum, fmtPct, timeOf } from './format';
import { useGenieScope, useOpenGenie } from './genieContext';
import { useShortcut, type Actions } from './hooks';
import type { Candidate, CancelRow, OppGroup, OppKind } from './types';

const SHORTCUT: Partial<Record<string, OppKind>> = { s: 'shortlist', w: 'watch', p: 'pass' };

const CHOICES: { id: OppKind; label: string; key: string }[] = [
  { id: 'shortlist', label: 'Shortlist for development', key: 'S' },
  { id: 'watch', label: 'Watch for a quarter', key: 'W' },
  { id: 'pass', label: 'Pass', key: 'P' },
];

const SAVED: Record<OppKind, string> = {
  shortlist: 'shortlisted for development',
  watch: 'watching for a quarter',
  pass: 'passed',
};

interface Props {
  group: OppGroup;
  candidates: Record<string, Candidate[]>;
  cancel: CancelRow[];
  position: string;
  inOpenView: boolean;
  keysOn: boolean;
  actions: Actions;
  onDone: (leaves: boolean) => void;
}

export function OpportunityDetail({
  group: g,
  candidates,
  cancel,
  position,
  inOpenView,
  keysOn,
  actions,
  onDone,
}: Props) {
  const d = g.decision;
  const [choice, setChoice] = useState<OppKind>(d?.decision ?? 'shortlist');
  const [note, setNote] = useState(d?.note ?? '');
  const openGenie = useOpenGenie();
  // The largest product in the group stands for it, with its closest GNC candidates.
  const top = g.products[0];
  useGenieScope(
    top ? { kind: 'opportunity', group: g, product: top, candidates: candidates[top.tp_product_id] ?? [] } : null
  );

  const save = (kind: OppKind, text: string) => {
    void actions.saveOpp(g.key, kind, text);
    onDone(inOpenView);
  };

  // S, W and P save straight away and keep the note already on file, as in the prototype.
  useShortcut(keysOn, (key) => {
    const kind = SHORTCUT[key];
    if (kind) save(kind, d?.note ?? '');
  });

  return (
    <>
      <div className="dtop">
        <div className="pos">{position} · Development opportunities</div>
        <h3>{g.title}</h3>
        <div className="lead">
          {`${g.count} top sellers with no fair GNC alternative · ${g.need} · ${g.form} · ${g.band} price per serving · ${fmtPct(g.growth)} · no GNC offer`}
        </div>
      </div>
      <div className="dbody">
        <div className="dgrid">
          <div className="panel wide">
            <div className="h">
              Demand <i>sales_line · SQL</i>
            </div>
            <div className="kpis">
              <div>
                <div className="v">{fmtNum(g.units)}</div>
                <div className="l">units, last 52 weeks</div>
              </div>
              <div>
                <div className="v">{fmtPct(g.growth)}</div>
                <div className="l">growth vs prior year</div>
              </div>
              <div>
                <div className="v">{fmtNum(g.count)}</div>
                <div className="l">other-brand products</div>
              </div>
              <div>
                <div className="v">{fmtNum(g.monthsAhead)}</div>
                <div className="l">months ahead, earliest product</div>
              </div>
            </div>
            <div className="cap">Units and growth are summed over the other-brand products in this opportunity.</div>
          </div>

          <div className="panel wide" style={{ border: '2px solid var(--teal)' }}>
            <div className="h">
              Closest GNC products we found, and why they don&apos;t fit <i>ai_decide · pairing run</i>
            </div>
            <div className="cap" style={{ margin: '0 0 4px' }}>
              Each gap product is checked against its nearest GNC candidates. Red cells are the attributes that differ.
              If the analyst judges a candidate a fair match, move it to swaps; the product leaves this opportunity.
            </div>
            {g.products.map((p) => (
              <CandidateTable
                key={p.tp_product_id}
                product={p}
                candidates={candidates[p.tp_product_id] ?? []}
                onPromote={(c) => void actions.promote(p, c)}
              />
            ))}
          </div>

          <div className="panel">
            <div className="h">
              GNC margin in this subclass <i>proxy for a launch · SQL</i>
            </div>
            {g.margin === null ? (
              <div className="none">Not in data for this subclass.</div>
            ) : (
              <div className="kpis" style={{ gridTemplateColumns: '1fr 1fr' }}>
                <div>
                  <div className="v">{`${Math.round(g.margin)}%`}</div>
                  <div className="l">{`GNC own-brand margin, ${g.sub}`}</div>
                </div>
                <div>
                  <div className="v">{`${Math.round(g.margin - LAUNCH_COST_PTS)}%`}</div>
                  <div className="l">{`for a new launch, allow ${LAUNCH_COST_PTS} pts for launch cost`}</div>
                </div>
              </div>
            )}
          </div>

          <CancelPanel rows={cancel} subclass={g.sub} />
        </div>

        <div className="dsec">
          <div className="h">Your decision</div>
          <div className="radios">
            {CHOICES.map((c) => (
              <label key={c.id}>
                <input
                  type="radio"
                  name="opp-decision"
                  value={c.id}
                  checked={choice === c.id}
                  onChange={() => setChoice(c.id)}
                />
                {c.label} <kbd>{c.key}</kbd>
              </label>
            ))}
          </div>
          <textarea
            className="note"
            aria-label="Your judgement"
            value={note}
            onChange={(e) => setNote(e.target.value)}
            placeholder="Your judgement: why this matters or doesn't, what would change your mind, who should look at it."
          />
          <div className="cap" style={{ fontSize: 12, color: 'var(--mute)', marginTop: 4 }}>
            The note is saved with the decision and is the expert input the next review reads.
          </div>
        </div>

        {d ? (
          <div className="dsec">
            <div className="decided gap">{`Saved: ${SAVED[d.decision]} · ${timeOf(d.decided_at)}`}</div>
          </div>
        ) : null}
      </div>
      <div className="dact">
        <button type="button" className="btn ok" onClick={() => save(choice, note)}>
          Save decision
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
