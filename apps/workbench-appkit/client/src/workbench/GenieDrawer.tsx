import { useEffect, useRef, useState } from 'react';
import { useGenieChat, type GenieMessageItem } from '@databricks/appkit-ui/react';
import { useGenieDrawer } from './genieContext';
import { readAnswer, writeAnswer, type CachedAnswer } from './genieCache';
import { genieSuggestions, Turn } from './GenieAnswer';
import { chipLabel, followUpsFor, kindLabel, startersFor, type Chip } from './genieQuestions';

/** Wall-clock time for the wait counter. Kept out of the component body so the render stays pure. */
const clock = (): number => Date.now();
const clockLabel = (): string => new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });

const HEADING: Record<string, string> = {
  category: 'Questions about this category',
  swap: 'Questions about this swap',
  opportunity: 'Questions about this opportunity',
  lot: 'Questions about this lot',
  workbench: 'Questions about the workbench',
};

/** One question in the conversation: a live turn (index into the chat messages) or an answer from the session cache. */
type Rec = { kind: 'live'; index: number } | { kind: 'cached'; question: string; entry: CachedAnswer };

interface Pending {
  index: number;
  start: number;
  /** Set for self-standing questions, so the answer can be cached under its text. */
  cacheKey: string | null;
}

/**
 * Ask Genie drawer. It is always mounted so the conversation survives closing it and moving around the app. The
 * drawer slides in from the right over the page and does not reflow it.
 */
export function GenieDrawer() {
  const { context, open, closeDrawer } = useGenieDrawer();
  const chat = useGenieChat({ alias: 'default', persistInUrl: false });
  const [draft, setDraft] = useState('');
  const [recs, setRecs] = useState<Rec[]>([]);
  const [turnStart, setTurnStart] = useState<number | null>(null);
  const [secs, setSecs] = useState<Record<number, number>>({});
  const pending = useRef<Pending | null>(null);
  const inputRef = useRef<HTMLInputElement>(null);
  const bodyRef = useRef<HTMLDivElement>(null);

  const streaming = chat.status === 'streaming';
  const messages = chat.messages;
  const starters = startersFor(context);
  const kind = kindLabel(context);

  // When a live answer finishes: record its time and cache it under its question.
  useEffect(() => {
    if (streaming || !pending.current) return;
    const { index, start, cacheKey } = pending.current;
    pending.current = null;
    setSecs((prev) => ({ ...prev, [index]: Math.round((clock() - start) / 1000) }));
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

  // Escape closes. Listening on the window keeps it working wherever focus is.
  useEffect(() => {
    if (!open) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        closeDrawer();
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [open, closeDrawer]);

  // Wait for the slide to finish first: focus on a panel that is still moving can be lost.
  useEffect(() => {
    if (!open) return;
    const t = window.setTimeout(() => inputRef.current?.focus(), 250);
    return () => window.clearTimeout(t);
  }, [open]);

  // A new question scrolls to its top, so the answer is read from the start as it streams in.
  const questionCount = recs.length;
  useEffect(() => {
    const el = bodyRef.current;
    if (!el || questionCount === 0) return;
    const qs = el.querySelectorAll<HTMLElement>('.gd-q');
    const last = qs[qs.length - 1];
    if (last) el.scrollTop = last.offsetTop - 8;
  }, [questionCount]);

  /**
   * Sends a question. Chips and starters are self-standing, so their answer is cached and a repeat click is instant.
   * `fresh` skips the cache (the Refresh link). Typed questions always go live, since they depend on the conversation.
   */
  const send = (text: string, opts: { typed?: boolean; fresh?: boolean } = {}) => {
    const t = text.trim();
    if (!t || streaming) return;
    const cacheKey = opts.typed ? null : t;
    if (cacheKey && !opts.fresh) {
      const hit = readAnswer(cacheKey);
      if (hit) {
        setRecs((r) => [...r, { kind: 'cached', question: t, entry: hit }]);
        setDraft('');
        return;
      }
    }
    const outgoing = opts.typed && context ? `${t}\n\nScope: ${chipLabel(context)}` : t;
    const start = clock();
    pending.current = { index: messages.length, start, cacheKey };
    setRecs((r) => [...r, { kind: 'live', index: messages.length }]);
    setTurnStart(start);
    chat.sendMessage(outgoing);
    setDraft('');
  };

  const newConversation = () => {
    chat.reset();
    pending.current = null;
    setRecs([]);
    setTurnStart(null);
    setSecs({});
    setDraft('');
    inputRef.current?.focus();
  };

  const followUpsFor_ = (msg: GenieMessageItem): { items: Chip[]; from: 'genie' | 'screen' } => {
    const genie = genieSuggestions(msg);
    return genie.length > 0
      ? { items: genie, from: 'genie' }
      : { items: followUpsFor(context), from: 'screen' };
  };

  const lastRec = recs.length - 1;

  return (
    <aside className={open ? 'gdrawer on' : 'gdrawer'} aria-label="Ask Genie" inert={!open}>
      <div className="gd-head">
        <div className="gd-titles">
          <div className="gd-title">Ask Genie</div>
          <div className="gd-sub">Governed tables, answered as you.</div>
        </div>
        <span className="sp" />
        <button type="button" className="btn ghost gd-new" onClick={newConversation} disabled={recs.length === 0}>
          New conversation
        </button>
        <button type="button" className="gd-close" aria-label="Close Ask Genie" onClick={closeDrawer}>
          ×
        </button>
      </div>

      <div className="gd-ctx">
        <span className="gd-ctx-k">Looking at</span>
        <span className="gd-chip-ctx" title={chipLabel(context)}>
          {chipLabel(context)}
        </span>
      </div>

      <div className="gd-body" ref={bodyRef}>
        {recs.length === 0 ? (
          <div className="gd-intro">
            <h3>{HEADING[kind] ?? HEADING.workbench}</h3>
            <p className="gd-muted">Pick one to start. Each question names the products on screen.</p>
            <div className="gd-starters">
              {starters.map((c) => (
                <button
                  key={c.label}
                  type="button"
                  className="gd-starter"
                  title={c.question}
                  disabled={streaming}
                  onClick={() => send(c.question)}
                >
                  {c.label}
                </button>
              ))}
            </div>
          </div>
        ) : (
          recs.map((rec, ri) => {
            const isLast = ri === lastRec;
            if (rec.kind === 'cached') {
              const msg = {
                id: `cached-${ri}`,
                role: 'assistant',
                content: rec.entry.content,
                status: 'COMPLETED',
                attachments: rec.entry.attachments,
                queryResults: new Map(rec.entry.results as [string, never][]),
              } as GenieMessageItem;
              return (
                <div key={`c${ri}`}>
                  <div className="gd-q">
                    <span className="gd-who">You asked</span>
                    <p>{rec.question}</p>
                  </div>
                  <Turn
                    msg={msg}
                    live={false}
                    startedAt={null}
                    secs={undefined}
                    disabled={streaming}
                    onAsk={(q) => send(q)}
                    cachedAt={rec.entry.at}
                    onRefresh={() => send(rec.question, { fresh: true })}
                    followUps={isLast && !streaming ? followUpsFor_(msg) : null}
                  />
                </div>
              );
            }
            const user = messages[rec.index];
            const asst = messages[rec.index + 1];
            if (!user) return null;
            const liveHere = streaming && rec.index + 1 === messages.length - 1;
            return (
              <div key={`l${rec.index}`}>
                <div className="gd-q">
                  <span className="gd-who">You asked</span>
                  <p>{user.content}</p>
                </div>
                {asst ? (
                  <Turn
                    msg={asst}
                    live={liveHere}
                    startedAt={turnStart}
                    secs={secs[rec.index]}
                    disabled={streaming}
                    onAsk={(q) => send(q)}
                    followUps={
                      isLast && !streaming && asst.status === 'COMPLETED' ? followUpsFor_(asst) : null
                    }
                  />
                ) : null}
              </div>
            );
          })
        )}
        {chat.status === 'error' && chat.error ? (
          <div className="gd-error" role="alert">
            <b>Genie stopped with an error.</b> <span>{chat.error}</span>
          </div>
        ) : null}
      </div>

      <div className="gd-foot">
        {recs.length > 0 ? (
          <details className="gd-more">
            <summary>{`Questions for this ${kind}`}</summary>
            <div className="gd-chips">
              {starters.map((c) => (
                <button
                  key={c.label}
                  type="button"
                  className="gd-chip"
                  title={c.question}
                  disabled={streaming}
                  onClick={() => send(c.question)}
                >
                  {c.label}
                </button>
              ))}
            </div>
          </details>
        ) : null}
        <form
          className="gd-form"
          onSubmit={(e) => {
            e.preventDefault();
            send(draft, { typed: true });
          }}
        >
          <input
            ref={inputRef}
            className="gd-input"
            aria-label="Ask Genie a question"
            placeholder={recs.length === 0 ? 'Type a question' : 'Ask a follow-up'}
            value={draft}
            onChange={(e) => setDraft(e.target.value)}
          />
          <button type="submit" className="btn primary gd-send" disabled={streaming || draft.trim().length === 0}>
            Send
          </button>
        </form>
      </div>
    </aside>
  );
}
