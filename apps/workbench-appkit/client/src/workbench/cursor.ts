import { useCallback, useState } from 'react';
import { useShortcut } from './hooks';

export interface Cursor {
  idx: number;
  select: (i: number) => void;
  reset: () => void;
  step: (delta: number) => void;
  /** Called after a decision or skip. A decided row that leaves the view keeps the index, so the next row takes it. */
  done: (leaves: boolean) => void;
}

export function useCursor(count: number, keysOn: boolean): Cursor {
  const [pos, setPos] = useState(0);
  const idx = Math.max(0, Math.min(pos, count - 1));

  const step = useCallback((delta: number) => setPos(Math.max(0, Math.min(idx + delta, count - 1))), [idx, count]);
  const done = useCallback(
    (leaves: boolean) => {
      if (!leaves) step(1);
    },
    [step]
  );
  const select = useCallback((i: number) => setPos(i), []);
  const reset = useCallback(() => setPos(0), []);

  useShortcut(keysOn, (key) => {
    if (key === 'arrowdown' || key === 'j') step(1);
    else if (key === 'arrowup') step(-1);
  });

  return { idx, select, reset, step, done };
}
