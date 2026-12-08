import { useCallback, useEffect, useState } from 'react';
import type { Decision, HandoffNote, Item, Row } from './types';

/** What the card offers, per kind. Values are what the server stores. */
export type Choice =
  | { kind: 'swap'; value: 'approve' }
  | { kind: 'swap'; value: 'reject'; reason: string }
  | { kind: 'gap'; value: 'shortlist' | 'pass' }
  | { kind: 'lot'; value: 'Transfer' | 'Mark down' | 'Leave as is'; target?: string | null };

export const REJECT_REASONS = [
  'Not a fair match',
  'Different format',
  'Different dose or ingredient',
  'Shopper would not switch',
  'Vendor relationship',
] as const;

const s = (v: unknown): string =>
  v === null || v === undefined
    ? ''
    : typeof v === 'string'
      ? v
      : typeof v === 'number' || typeof v === 'boolean'
        ? String(v)
        : JSON.stringify(v);

async function call<T>(path: string, body?: unknown): Promise<T> {
  const res = await fetch(path, {
    method: body === undefined ? 'GET' : 'POST',
    headers:
      body === undefined
        ? { Accept: 'application/json' }
        : { Accept: 'application/json', 'Content-Type': 'application/json' },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  if (!res.ok) {
    let msg = `${res.status}`;
    try {
      msg = ((await res.json()) as { error?: string }).error ?? msg;
    } catch {
      /* keep the status */
    }
    throw new Error(msg);
  }
  return (await res.json()) as T;
}

function toState(body: { pairs?: Row[]; opportunities?: Row[]; lots?: Row[] }): Record<string, Decision> {
  const out: Record<string, Decision> = {};
  for (const r of body.pairs ?? []) {
    if (s(r.decision) === 'undo') continue;
    out[`swap:${s(r.tp_product_id)}`] = {
      value: s(r.decision),
      reason: r.reason ? s(r.reason) : null,
      who: s(r.who),
      at: s(r.decided_at),
    };
  }
  for (const r of body.opportunities ?? []) {
    const key = s(r.opp_key);
    if (!key.startsWith('prod:') || s(r.decision) === 'undo') continue;
    out[`gap:${key.slice(5)}`] = { value: s(r.decision), who: s(r.who), at: s(r.decided_at) };
  }
  for (const r of body.lots ?? []) {
    if (s(r.action) === 'Undo') continue;
    out[`lot:${s(r.lot_id)}`] = {
      value: s(r.action),
      target: r.target_dc ? s(r.target_dc) : null,
      who: s(r.who),
      at: s(r.decided_at),
    };
  }
  return out;
}

function bodyFor(it: Item, c: Choice | 'undo'): { path: string; body: Record<string, unknown> } {
  if (it.kind === 'swap') {
    const decision = c === 'undo' ? 'undo' : c.value;
    return {
      path: '/api/decisions/pair',
      body: {
        pair_id: it.pairId,
        tp_product_id: it.tpId,
        decision,
        ...(c !== 'undo' && c.value === 'reject' ? { reason: c.reason } : {}),
        ...(it.ownId ? { own_product_id: it.ownId } : {}),
      },
    };
  }
  if (it.kind === 'gap') {
    return {
      path: '/api/decisions/opportunity',
      body: { opp_key: `prod:${it.tpId}`, decision: c === 'undo' ? 'undo' : c.value, note: '' },
    };
  }
  if (c === 'undo') return { path: '/api/decisions/lot', body: { lot_id: it.lotKey, action: 'Undo' } };
  const lot = c as Extract<Choice, { kind: 'lot' }>;
  return {
    path: '/api/decisions/lot',
    body: {
      lot_id: it.lotKey,
      action: lot.value,
      ...(lot.value === 'Transfer' && lot.target ? { target_dc: lot.target } : {}),
    },
  };
}

export interface DecisionsApi {
  dec: Record<string, Decision>;
  notes: HandoffNote[];
  ready: boolean;
  /** Keys decided in this browser session, newest last, for Undo last. */
  stack: string[];
  decide: (it: Item, c: Choice) => Promise<void>;
  undo: (it: Item) => Promise<void>;
  addNote: (scope: string, team: string, text: string) => Promise<void>;
  undoNote: (id: number) => Promise<void>;
}

/**
 * Decisions live in Lakebase. Writes are optimistic: the card updates at once, and a failed save rolls back with a
 * message. In fixture mode nothing is sent to the server.
 */
export function useDecisions(offline: boolean, onError: (msg: string) => void): DecisionsApi {
  const [dec, setDec] = useState<Record<string, Decision>>({});
  const [notes, setNotes] = useState<HandoffNote[]>([]);
  const [ready, setReady] = useState(offline);
  const [stack, setStack] = useState<string[]>([]);

  useEffect(() => {
    if (offline) return;
    let live = true;
    Promise.all([
      call<{ pairs?: Row[]; opportunities?: Row[]; lots?: Row[] }>('/api/decisions'),
      call<{ rows?: Row[] }>('/api/handoff-notes'),
    ])
      .then(([d, nts]) => {
        if (!live) return;
        setDec(toState(d));
        setNotes(
          (nts.rows ?? []).map((r) => ({
            id: Number(r.note_id),
            scope: s(r.scope_key),
            team: s(r.owner_team),
            text: s(r.text),
            who: s(r.who),
            at: s(r.created_at),
          }))
        );
        setReady(true);
      })
      .catch((e: unknown) => {
        if (!live) return;
        setReady(true);
        onError(`Decisions could not be loaded: ${e instanceof Error ? e.message : 'unknown error'}`);
      });
    return () => {
      live = false;
    };
  }, [offline, onError]);

  const decide = useCallback(
    async (it: Item, c: Choice) => {
      const prev = dec[it.key];
      const value = c.value;
      setDec((d) => ({
        ...d,
        [it.key]: {
          value,
          reason: c.kind === 'swap' && c.value === 'reject' ? c.reason : null,
          target: c.kind === 'lot' ? (c.target ?? null) : null,
          who: 'you',
          at: new Date().toISOString(),
        },
      }));
      setStack((st) => [...st.filter((k) => k !== it.key), it.key]);
      if (offline) return;
      const { path, body } = bodyFor(it, c);
      try {
        await call(path, body);
      } catch (e) {
        setDec((d) => {
          const next = { ...d };
          if (prev) next[it.key] = prev;
          else delete next[it.key];
          return next;
        });
        setStack((st) => st.filter((k) => k !== it.key));
        onError(`Not saved: ${e instanceof Error ? e.message : 'unknown error'}`);
      }
    },
    [dec, offline, onError]
  );

  const undo = useCallback(
    async (it: Item) => {
      const prev = dec[it.key];
      setDec((d) => {
        const next = { ...d };
        delete next[it.key];
        return next;
      });
      setStack((st) => st.filter((k) => k !== it.key));
      if (offline) return;
      const { path, body } = bodyFor(it, 'undo');
      try {
        await call(path, body);
      } catch (e) {
        if (prev) setDec((d) => ({ ...d, [it.key]: prev }));
        onError(`Undo not saved: ${e instanceof Error ? e.message : 'unknown error'}`);
      }
    },
    [dec, offline, onError]
  );

  const addNote = useCallback(
    async (scope: string, team: string, text: string) => {
      const temp: HandoffNote = { id: -Date.now(), scope, team, text, who: 'you', at: new Date().toISOString() };
      setNotes((x) => [...x, temp]);
      if (offline) return;
      try {
        const r = await call<{ note_id: number; created_at: string }>('/api/handoff-notes', {
          scope_key: scope,
          owner_team: team,
          text,
        });
        setNotes((x) =>
          x.map((nt) => (nt.id === temp.id ? { ...nt, id: Number(r.note_id), at: s(r.created_at) } : nt))
        );
      } catch (e) {
        setNotes((x) => x.filter((nt) => nt.id !== temp.id));
        onError(`Not saved: ${e instanceof Error ? e.message : 'unknown error'}`);
      }
    },
    [offline, onError]
  );

  const undoNote = useCallback(
    async (id: number) => {
      const prev = notes;
      setNotes((x) => x.filter((nt) => nt.id !== id));
      if (offline || id < 0) return;
      try {
        await call(`/api/handoff-notes/${id}/undo`, {});
      } catch (e) {
        setNotes(prev);
        onError(`Undo not saved: ${e instanceof Error ? e.message : 'unknown error'}`);
      }
    },
    [notes, offline, onError]
  );

  return { dec, notes, ready, stack, decide, undo, addNote, undoNote };
}
