import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { OPP_LABEL } from './constants';
import { fetchDecisions, loadRaw, postLot, postOpportunity, postPair, type LotBody, type SaveResult } from './api';
import { pairLabel, type LotChoice } from './choices';
import { buildModel } from './model';
import type {
  Candidate,
  DecisionState,
  LotItem,
  Model,
  OppKind,
  OppProduct,
  PairKind,
  Page,
  RawData,
  SwapItem,
} from './types';

export interface ToastMsg {
  title: string;
  detail: string;
  tone: 'ok' | 'err';
}

export type Notify = (m: ToastMsg) => void;

export function useToast(): { msg: ToastMsg | null; visible: boolean; notify: Notify } {
  const [msg, setMsg] = useState<ToastMsg | null>(null);
  const [visible, setVisible] = useState(false);
  const timer = useRef<number | undefined>(undefined);

  const notify = useCallback<Notify>((m) => {
    window.clearTimeout(timer.current);
    setMsg(m);
    setVisible(true);
    timer.current = window.setTimeout(() => setVisible(false), 2600);
  }, []);

  useEffect(() => () => window.clearTimeout(timer.current), []);

  return { msg, visible, notify };
}

export function parsePage(hash: string): Page {
  const h = hash.replace(/^#/, '');
  if (h === 'swaps' || h === 'gaps' || h === 'lots') return h;
  return 'home';
}

export function useHash(): string {
  const [hash, setHash] = useState(() => window.location.hash);
  useEffect(() => {
    const onChange = () => setHash(window.location.hash);
    window.addEventListener('hashchange', onChange);
    return () => window.removeEventListener('hashchange', onChange);
  }, []);
  return hash;
}

export function isTyping(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false;
  return ['INPUT', 'TEXTAREA', 'SELECT'].includes(target.tagName) || target.isContentEditable;
}

/** Window key shortcuts. Ignored while typing in a field, and when disabled (story mode open). */
export function useShortcut(enabled: boolean, onKey: (key: string) => void): void {
  useEffect(() => {
    if (!enabled) return;
    const handler = (e: KeyboardEvent) => {
      if (isTyping(e.target) || e.metaKey || e.ctrlKey || e.altKey) return;
      onKey(e.key.toLowerCase());
    };
    window.addEventListener('keydown', handler);
    return () => window.removeEventListener('keydown', handler);
  }, [enabled, onKey]);
}

function errorText(e: unknown): string {
  return e instanceof Error ? e.message : 'Unknown error';
}

export interface Actions {
  decidePair: (s: SwapItem, decision: PairKind, reason?: string) => Promise<boolean>;
  promote: (p: OppProduct, c: Candidate) => Promise<boolean>;
  saveOpp: (key: string, decision: OppKind, note: string) => Promise<boolean>;
  proposeLot: (lot: LotItem, choice: LotChoice) => Promise<boolean>;
}

export interface Workbench {
  model: Model | null;
  error: string | null;
  actions: Actions;
}

export function useWorkbenchData(notify: Notify): Workbench {
  const [raw, setRaw] = useState<RawData | null>(null);
  const [dec, setDec] = useState<DecisionState | null>(null);
  const [error, setError] = useState<string | null>(null);
  // The latest decisions, read synchronously by the write path so rollback restores the right snapshot.
  const decRef = useRef<DecisionState | null>(null);

  const apply = useCallback((next: DecisionState) => {
    decRef.current = next;
    setDec(next);
  }, []);

  useEffect(() => {
    let alive = true;
    Promise.all([loadRaw(), fetchDecisions()])
      .then(([r, d]) => {
        if (!alive) return;
        setRaw(r);
        apply(d);
      })
      .catch((e: unknown) => {
        if (alive) setError(errorText(e));
      });
    return () => {
      alive = false;
    };
  }, [apply]);

  const refresh = useCallback(() => {
    fetchDecisions()
      .then(apply)
      .catch(() =>
        notify({
          title: 'Could not refresh decisions',
          detail: 'Reload the page to see the latest saves.',
          tone: 'err',
        })
      );
  }, [apply, notify]);

  /** Optimistic write: show the change at once, roll back and re-fetch if the save fails. */
  const commit = useCallback(
    async (
      title: string,
      change: (d: DecisionState) => DecisionState,
      send: () => Promise<SaveResult>
    ): Promise<boolean> => {
      const prev = decRef.current;
      if (!prev) return false;
      apply(change(prev));
      try {
        const r = await send();
        notify({ title, detail: `Saved · Lakebase · ${r.ms} ms`, tone: 'ok' });
        return true;
      } catch {
        apply(prev);
        notify({ title: 'Not saved', detail: 'The write failed and the change was rolled back.', tone: 'err' });
        refresh();
        return false;
      }
    },
    [apply, notify, refresh]
  );

  const decidePair = useCallback(
    (s: SwapItem, decision: PairKind, reason?: string) => {
      const at = new Date().toISOString();
      return commit(
        pairLabel(decision, reason),
        (d) => ({
          ...d,
          pairs: {
            ...d.pairs,
            [s.tp_product_id]: { decision, pair_id: s.pair_id, reason: reason ?? null, who: 'you', decided_at: at },
          },
        }),
        () =>
          postPair({
            pair_id: s.pair_id,
            tp_product_id: s.tp_product_id,
            decision,
            reason,
            own_product_id: s.own_product_id ?? undefined,
          })
      );
    },
    [commit]
  );

  const promote = useCallback(
    (p: OppProduct, c: Candidate) => {
      const at = new Date().toISOString();
      return commit(
        'Moved to swaps',
        (d) => ({
          ...d,
          pairs: {
            ...d.pairs,
            [p.tp_product_id]: { decision: 'fair_match', pair_id: c.pair_id, reason: null, who: 'you', decided_at: at },
          },
        }),
        () =>
          postPair({
            pair_id: c.pair_id,
            tp_product_id: p.tp_product_id,
            decision: 'fair_match',
            own_product_id: c.owned_product_id ?? undefined,
          })
      );
    },
    [commit]
  );

  const saveOpp = useCallback(
    (key: string, decision: OppKind, note: string) => {
      const at = new Date().toISOString();
      return commit(
        OPP_LABEL[decision],
        (d) => ({ ...d, opps: { ...d.opps, [key]: { decision, note, who: 'you', decided_at: at } } }),
        () => postOpportunity({ opp_key: key, decision, note })
      );
    },
    [commit]
  );

  const proposeLot = useCallback(
    (lot: LotItem, choice: LotChoice) => {
      const at = new Date().toISOString();
      const body: LotBody = { lot_id: lot.lot_id, action: choice.action };
      if (choice.target) body.target_dc = choice.target;
      return commit(
        choice.label,
        (d) => ({
          ...d,
          lots: {
            ...d.lots,
            [lot.lot_id]: { action: choice.action, target_dc: choice.target, who: 'you', decided_at: at },
          },
        }),
        () => postLot(body)
      );
    },
    [commit]
  );

  const actions = useMemo<Actions>(
    () => ({ decidePair, promote, saveOpp, proposeLot }),
    [decidePair, promote, saveOpp, proposeLot]
  );

  const model = useMemo(() => (raw && dec ? buildModel(raw, dec) : null), [raw, dec]);

  return { model, error, actions };
}
