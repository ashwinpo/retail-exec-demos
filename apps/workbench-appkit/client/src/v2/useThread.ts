import { useCallback, useEffect, useRef, useState } from 'react';
import { useGenieChat, type GenieMessageItem } from '@databricks/appkit-ui/react';
import { readAnswer, writeAnswer } from '../workbench/genieCache';
import type { GenieThread, ThreadRec } from './ctx';
import type { Item } from './types';

const clock = (): number => Date.now();
const clockLabel = (): string => new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });

/**
 * The inline Genie thread for the room and home. One conversation at a time: opening another category starts a new
 * one, so follow-ups never resolve against the wrong category. Suggested and Why? questions are cached for the session
 * (a repeat is instant); typed questions always go live and carry the category as scope.
 */
export function useThread(offline: boolean): GenieThread {
  const chat = useGenieChat({ alias: 'default', persistInUrl: false });
  const [recs, setRecs] = useState<ThreadRec[]>([]);
  const [scope, setScope] = useState('');
  const pending = useRef<{ rec: number; index: number; start: number; cacheKey: string | null } | null>(null);
  const streaming = chat.status === 'streaming';
  const messages = chat.messages;
  // Refs so a question sent right after a reset or a route change (setTimeout) sees the current chat, not a stale one.
  const msgCount = useRef(0);
  const scopeRef = useRef('');
  const busy = useRef(false);
  useEffect(() => {
    msgCount.current = messages.length;
    busy.current = streaming;
  }, [messages.length, streaming]);

  useEffect(() => {
    if (streaming || !pending.current) return;
    const { rec, index, start, cacheKey } = pending.current;
    pending.current = null;
    const secs = Math.round((clock() - start) / 1000);
    setRecs((r) => r.map((x, i) => (i === rec ? { ...x, secs } : x)));
    const asst = messages[index + 1];
    if (cacheKey && asst && asst.status === 'COMPLETED' && asst.content) {
      writeAnswer(cacheKey, {
        at: clockLabel(),
        content: asst.content,
        attachments: asst.attachments,
        results: [...asst.queryResults.entries()],
      });
    }
  }, [streaming, messages]);

  const reset = useCallback(
    (next: string) => {
      if (next === scopeRef.current) return;
      if (!offline) chat.reset();
      pending.current = null;
      msgCount.current = 0;
      scopeRef.current = next;
      setRecs([]);
      setScope(next);
    },
    [chat, offline]
  );

  const ask = useCallback(
    (question: string, opts: { item?: Item | null; typed?: boolean; scope?: string } = {}) => {
      const q = question.trim();
      if (!q || busy.current) return;
      const recScope = opts.scope ?? scopeRef.current;
      const cacheKey = opts.typed ? null : q;
      const hit = cacheKey ? readAnswer(cacheKey) : null;
      if (hit || offline) {
        const msg = {
          id: `cached-${Date.now()}`,
          role: 'assistant',
          content: hit
            ? hit.content
            : 'Genie is not connected in fixture mode. In the app this question goes to the Genie space.',
          status: 'COMPLETED',
          attachments: hit ? hit.attachments : [],
          queryResults: new Map((hit ? hit.results : []) as [string, never][]),
        } as unknown as GenieMessageItem;
        setRecs((r) => [
          ...r,
          {
            question: q,
            index: -1,
            start: clock(),
            cached: { at: hit ? hit.at : '', msg },
            item: opts.item ?? null,
            scope: recScope,
          },
        ]);
        return;
      }
      const outgoing = opts.typed && recScope && recScope !== 'home' ? `${q}\n\nScope: category ${recScope}` : q;
      const start = clock();
      const index = msgCount.current;
      msgCount.current = index + 2;
      busy.current = true;
      setRecs((r) => {
        pending.current = { rec: r.length, index, start, cacheKey };
        return [...r, { question: q, index, start, item: opts.item ?? null, scope: recScope }];
      });
      chat.sendMessage(outgoing);
    },
    [chat, offline]
  );

  return {
    recs,
    messages,
    streaming,
    error: chat.status === 'error' ? (chat.error ?? 'Genie stopped with an error') : null,
    scope,
    ask,
    reset,
  };
}
