import { useState } from 'react';
import { HBars } from './charts/Bars';
import { AMBER, GREEN, TRANSIT_DAYS } from './constants';
import { fmtNum, timeOf } from './format';
import { useGenieScope, useOpenGenie } from './genieContext';
import { useShortcut, type Actions } from './hooks';
import { lotChoices, lotDecisionLabel, lotSuggestedIndex } from './choices';
import type { LotItem } from './types';

interface Props {
  lot: LotItem;
  position: string;
  inOpenView: boolean;
  keysOn: boolean;
  actions: Actions;
  onDone: (leaves: boolean) => void;
}

export function LotDetail({ lot, position, inOpenView, keysOn, actions, onDone }: Props) {
  const choices = lotChoices(lot);
  const openGenie = useOpenGenie();
  useGenieScope({ kind: 'lot', lot });
  const [pick, setPick] = useState(() => lotSuggestedIndex(lot));
  const d = lot.decision;
  const here = lot.here_days ?? 0;
  const there = lot.target_days ?? 0;
  const fits = lot.target_days !== null && there <= lot.days - TRANSIT_DAYS;
  const scale = Math.max(1, lot.days, here, there) * 1.1;
  const dest = lot.transfer_to ?? 'the target centre';

  const propose = () => {
    const choice = choices[pick];
    if (!choice) return;
    void actions.proposeLot(lot, choice);
    onDone(inOpenView);
  };

  useShortcut(keysOn, (key) => {
    if (key === 'a') propose();
  });

  return (
    <>
      <div className="dtop">
        <div className="pos">{position} · Expiring lots</div>
        <h3>{`What should we do with ${lot.product_name}, lot ${lot.lot_number}?`}</h3>
        <div className="lead">Choose the action. Supply Chain executes it; nothing moves from here.</div>
      </div>
      <div className="dbody">
        <div className="dgrid">
          <div className="panel wide">
            <div className="h">
              Days to sell out vs days to expiry <i>{`red line = expires in ${lot.days} days`}</i>
            </div>
            <DaysBar label={`Here · ${fmtNum(here)} days`} days={here} color={AMBER} scale={scale} due={lot.days} />
            <DaysBar
              label={`${dest} · ${fmtNum(there)} days`}
              days={there}
              color={fits ? GREEN : AMBER}
              scale={scale}
              due={lot.days}
            />
            <div className="cap">
              {lot.target_days === null ? (
                'No transfer centre pace in the data for this lot.'
              ) : fits ? (
                <>
                  At {dest} it sells out <b>{fmtNum(lot.days - there)} days before</b> it expires, including{' '}
                  {TRANSIT_DAYS} days transit.
                </>
              ) : (
                <>
                  No centre sells it before it expires. <b>A promotion or markdown</b> is the outlet.
                </>
              )}
            </div>
          </div>

          <div className="panel">
            <div className="h">
              The lot <i>inventory_lot</i>
            </div>
            <div className="sbs" style={{ gridTemplateColumns: '110px 1fr' }}>
              <div className="lab">Where</div>
              <div>{lot.dc}</div>
              <div className="lab">On hand</div>
              <div>{`${fmtNum(lot.on_hand)} units`}</div>
              <div className="lab">Expires in</div>
              <div className="diff">{`${lot.days} days`}</div>
            </div>
          </div>

          <div className="panel">
            <div className="h">
              Selling pace <i>units / day · sales_line</i>
            </div>
            <HBars
              items={[
                { label: lot.dc, value: lot.pace_day, color: AMBER },
                { label: dest, value: lot.target_pace ?? 0, color: GREEN },
              ]}
            />
          </div>
        </div>

        {d ? (
          <div className="dsec">
            <div className="decided ok">{`Proposed: ${lotDecisionLabel(lot, d)} · ${timeOf(d.decided_at)}`}</div>
          </div>
        ) : null}
      </div>
      <div className="dact">
        <select className="btn" aria-label="Action" value={pick} onChange={(e) => setPick(Number(e.target.value))}>
          {choices.map((c, i) => (
            <option key={c.label} value={i}>
              {c.label}
            </option>
          ))}
        </select>
        <button type="button" className="btn ok" onClick={propose}>
          Propose<kbd>A</kbd>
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

function DaysBar({
  label,
  days,
  color,
  scale,
  due,
}: {
  label: string;
  days: number;
  color: string;
  scale: number;
  due: number;
}) {
  return (
    <div className="tl">
      <span style={{ color: 'var(--ink2)' }}>{label}</span>
      <span className="track">
        <span className="fill" style={{ width: `${(days / scale) * 100}%`, background: color }} />
        <span className="due" style={{ left: `${(due / scale) * 100}%` }} />
      </span>
    </div>
  );
}
