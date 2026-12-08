import { Fragment } from 'react';
import { CancelPanel } from './CancelPanel';
import { HBars } from './charts/Bars';
import { LineChart } from './charts/LineChart';
import { AMBER, GREY, RED } from './constants';
import { fmtNum } from './format';
import type { CancelRow, SwapItem } from './types';

interface Props {
  swap: SwapItem;
  labels: string[];
  cancel: CancelRow[];
}

/** The evidence panels for one swap: attributes, AI score, trend, margin, share, cancellation. */
export function SwapPanels({ swap: s, labels, cancel }: Props) {
  const attrs: [string, string | null, string | null][] = [
    ['Form', s.tp_form, s.own_form],
    ['Size', s.tp_size, s.own_size],
    ['Price band', s.tp_price_band, s.own_price_band],
  ];
  const matches = attrs.filter(([, a, b]) => a !== null && a === b).length;
  const ratio = s.own_units52 && s.tp_units52 ? (s.tp_units52 / s.own_units52).toFixed(1) : null;
  const dir = (v: number) => (v > 0 ? 'up' : 'down');
  // A negative margin on either product means the cost data is wrong, so the index is hidden rather than shown.
  const costLooksWrong = (s.tp_margin_pct ?? 0) < 0 || (s.own_margin_pct ?? 0) < 0;

  return (
    <div className="dgrid">
      <div className="panel">
        <div className="h">
          Side by side <i>product master</i>
        </div>
        <div className="sbs">
          <div className="hh" />
          <div className="hh">Other brand</div>
          <div className="hh">Ours</div>
          {attrs.map(([label, a, b]) => {
            const same = a !== null && a === b;
            return (
              <Fragment key={label}>
                <div className="lab">{label}</div>
                <div>{a ?? 'n/a'}</div>
                <div className={same ? 'same' : 'diff'}>
                  {same ? '✓ ' : '≠ '}
                  {b ?? 'n/a'}
                </div>
              </Fragment>
            );
          })}
        </div>
        <div className="cap">
          <b>{`${matches} of ${attrs.length}`}</b> attributes match.
        </div>
      </div>

      <div className="panel">
        <div className="h">
          Why the AI paired them{' '}
          <i>{`ai_decide · score ${s.judge_score === null ? 'n/a' : s.judge_score.toFixed(2)}`}</i>
        </div>
        <div className="ai">
          <b>{s.strong ? 'Strong match: same use and format.' : 'Close alternative.'}</b> {s.reason}
        </div>
        <div className="cap">
          {s.reason_is_ai ? 'Reason written by a second AI call (ai_query) from the product attributes. ' : ''}
          Strong and close thresholds on the 0 to 2 judge score are set in workbench_config; strong also needs the same form.
        </div>
      </div>

      <div className="panel wide">
        <div className="h">
          Monthly units, last 12 months <i>sales_line · SQL</i>
        </div>
        {s.tp_trend && s.own_trend ? (
          <LineChart
            a={{ name: 'Other brand', values: s.tp_trend, color: GREY }}
            b={{ name: 'Ours', values: s.own_trend, color: RED }}
            labels={labels}
            w={900}
            h={180}
          />
        ) : (
          <div className="none">No monthly series for this pair.</div>
        )}
        <div className="cap">
          Theirs is{' '}
          <b>
            {dir(s.tp_growth_pct)} {fmtNum(Math.abs(s.tp_growth_pct))}%
          </b>
          {ratio ? ` and sells ${ratio}x ours` : ''}.
          {s.own_growth_pct !== null ? (
            <>
              {' '}
              Ours is {dir(s.own_growth_pct)} {fmtNum(Math.abs(s.own_growth_pct))}%.
            </>
          ) : null}
        </div>
      </div>

      <div className="panel">
        <div className="h">
          Margin index <i>other brand = 100</i>
        </div>
        {costLooksWrong ? (
          <div
            className="none"
            title="Cost data looks wrong: one of these products shows a negative margin, so the index is not shown."
            aria-label="Margin index n/a. Cost data looks wrong."
          >
            n/a
          </div>
        ) : s.margin_index === null ? (
          <div className="none">Not in data for this pair.</div>
        ) : (
          <>
            <HBars
              items={[
                { label: 'Other brand', value: 100, color: '#B9C0CA' },
                { label: 'Ours', value: s.margin_index, color: s.margin_index >= 100 ? RED : AMBER },
              ]}
            />
            <div className="cap">
              {s.margin_index >= 100 ? (
                <>
                  Every shopper who switches earns us <b>{fmtNum(s.margin_index - 100)} points</b> more margin.
                </>
              ) : (
                <>
                  <b>Ours earns less</b> in this format. Switching would cost margin.
                </>
              )}
            </div>
          </>
        )}
      </div>

      <div className="panel">
        <div className="h">
          Share of {s.category_name.toLowerCase()} sales <i>mv_sales · SQL</i>
        </div>
        {s.tp_share_pct === null || s.own_share_pct === null ? (
          <div className="none">Not in data for this pair.</div>
        ) : (
          <HBars
            unit="%"
            items={[
              { label: 'This product', value: s.tp_share_pct, color: GREY },
              { label: 'Our alternative', value: s.own_share_pct, color: RED },
            ]}
          />
        )}
      </div>

      <CancelPanel rows={cancel} subclass={s.cancel_key} />
    </div>
  );
}
