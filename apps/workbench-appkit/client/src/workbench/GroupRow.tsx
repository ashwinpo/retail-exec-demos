import { fmtPct } from './format';
import type { OppGroup, OppKind } from './types';

interface Props {
  group: OppGroup;
  selected: boolean;
  onSelect: () => void;
}

const MARK: Record<OppKind, string> = { shortlist: '✓', watch: '…', pass: '–' };
const SHORT: Record<OppKind, string> = { shortlist: 'Shortlisted', watch: 'Watching', pass: 'Passed' };

export function GroupRow({ group: g, selected, onSelect }: Props) {
  const d = g.decision;
  const decided = d ? ` · ${SHORT[d.decision]}` : '';
  return (
    <button type="button" className="row" aria-current={selected ? 'true' : undefined} onClick={onSelect}>
      <span className={`cb${d ? ' on' : ''}`} aria-hidden="true">
        {d ? MARK[d.decision] : ''}
      </span>
      <span>
        <span className="t">{g.title}</span>
        <span className="s">{`${g.count} other-brand products · ${g.form} · ${g.band} per serving${decided}`}</span>
      </span>
      <span className="r">
        <b>{fmtPct(g.growth)}</b>no GNC offer
      </span>
    </button>
  );
}
