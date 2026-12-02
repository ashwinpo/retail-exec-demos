import type { CSSProperties } from 'react';
import { fmtNum, fmtPct } from './format';
import type { Candidate, OppProduct } from './types';

interface Props {
  product: OppProduct;
  candidates: Candidate[];
  onPromote: (c: Candidate) => void;
}

const MISMATCH: CSSProperties = { color: 'var(--red)', fontWeight: 600, background: 'var(--red-soft)' };

/** The closest GNC candidates for one gap product. Red cells are attributes that differ. */
export function CandidateTable({ product: p, candidates, onPromote }: Props) {
  if (candidates.length === 0) {
    return (
      <div style={{ marginTop: 12 }}>
        <div style={{ fontWeight: 700 }}>{p.product_name}</div>
        <div className="none">No candidates logged for this product yet.</div>
      </div>
    );
  }

  return (
    <div style={{ marginTop: 12 }}>
      <div style={{ fontWeight: 700 }}>
        {p.product_name}
        <span style={{ color: 'var(--mute)', fontWeight: 400 }}>
          {` · ${fmtNum(p.units52)} units · ${fmtPct(p.growth_pct)}`}
        </span>
      </div>
      <div style={{ overflowX: 'auto' }}>
        <table className="gtab cand">
          <thead>
            <tr>
              <th style={{ width: 110 }} />
              <th>
                <b style={{ color: 'var(--ink)' }}>Gap product</b>
              </th>
              {candidates.map((c, i) => (
                <th key={c.pair_id}>{`Candidate ${i + 1}`}</th>
              ))}
            </tr>
          </thead>
          <tbody>
            <tr>
              <td className="lab2">Product</td>
              <td>
                <b>{p.product_name}</b>
              </td>
              {candidates.map((c) => (
                <td key={c.pair_id}>
                  <b>{c.owned_name}</b>
                </td>
              ))}
            </tr>
            <tr>
              <td className="lab2">Form</td>
              <td>{p.form}</td>
              {candidates.map((c) => {
                const bad = c.owned_form !== p.form;
                return (
                  <td key={c.pair_id} style={bad ? MISMATCH : undefined}>
                    {c.owned_form}
                    {bad ? ' ≠' : ''}
                  </td>
                );
              })}
            </tr>
            <tr>
              <td className="lab2">Size</td>
              <td className="none">n/a</td>
              {candidates.map((c) => (
                <td key={c.pair_id}>{c.owned_size}</td>
              ))}
            </tr>
            <tr>
              <td className="lab2">Price band</td>
              <td>{p.price_band}</td>
              {candidates.map((c) => {
                const bad = c.owned_price_band !== p.price_band;
                return (
                  <td key={c.pair_id} style={bad ? MISMATCH : undefined}>
                    {c.owned_price_band}
                    {bad ? ' ≠' : ''}
                  </td>
                );
              })}
            </tr>
            <tr>
              <td className="lab2">AI judge</td>
              <td className="none">n/a</td>
              {candidates.map((c) => (
                <td key={c.pair_id}>
                  <span className={`badge ${c.judge_score < 0.75 ? 'b-no' : 'b-close'}`}>
                    {c.judge_score < 0.75 ? 'Different use' : 'Close, not fair'}
                  </span>
                </td>
              ))}
            </tr>
            <tr>
              <td className="lab2">Score</td>
              <td className="none">n/a</td>
              {candidates.map((c) => (
                <td key={c.pair_id}>
                  {c.judge_score.toFixed(2)} <span className="none">of 2</span>
                </td>
              ))}
            </tr>
            <tr>
              <td className="lab2">What matches and what differs</td>
              <td className="none">n/a</td>
              {candidates.map((c) => (
                <td key={c.pair_id} style={{ color: 'var(--ink2)' }}>
                  {c.why}
                  {c.why_is_ai ? <div className="cap">AI-written from the product attributes (ai_query)</div> : null}
                </td>
              ))}
            </tr>
            <tr>
              <td />
              <td />
              {candidates.map((c) => (
                <td key={c.pair_id}>
                  <button
                    type="button"
                    className="btn"
                    style={{ fontSize: 12, padding: '5px 9px' }}
                    onClick={() => onPromote(c)}
                  >
                    Actually a fair match → move to swaps
                  </button>
                </td>
              ))}
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  );
}
