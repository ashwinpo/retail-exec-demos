import { CATALOGUE_SQUARES, TEAL, AMBER } from '../constants';
import { fmtNum } from '../format';

interface Props {
  active: number;
  tagged: number;
  dark: boolean;
}

/** One square per 1/200th of the catalogue, teal where the AI tag is sorted with confidence. */
export function Catalogue({ active, tagged, dark }: Props) {
  const ink = dark ? '#C9CED6' : '#3B4250';
  const confident = active > 0 ? Math.round((CATALOGUE_SQUARES * tagged) / active) : 0;
  const squares = Array.from({ length: CATALOGUE_SQUARES }, (_, i) => ({
    x: (i % 25) * 22,
    y: Math.floor(i / 25) * 22,
    fill: i < confident ? TEAL : AMBER,
  }));

  return (
    <>
      <svg viewBox="0 0 548 176" width="100%" role="img" aria-label="Catalogue sorted with confidence">
        {squares.map((s) => (
          <rect key={`${s.x}-${s.y}`} x={s.x} y={s.y} width={18} height={18} rx={3} fill={s.fill} />
        ))}
      </svg>
      <div style={{ display: 'flex', gap: 16, fontSize: 13, color: ink, marginTop: 10 }}>
        <span>{`Sorted with confidence · ${fmtNum(tagged)}`}</span>
        <span>{`For a person to check · ${fmtNum(active - tagged)}`}</span>
      </div>
    </>
  );
}
