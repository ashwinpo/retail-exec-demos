import { Fragment, useEffect, useState, type ReactNode } from 'react';
import { GenieQueryVisualization, type GenieMessageItem } from '@databricks/appkit-ui/react';
import type { Chip } from './genieQuestions';

type ResultData = Parameters<typeof GenieQueryVisualization>[0]['data'];

/** Results under this many rows show as a plain table, never a chart. Small results are easier to read as rows. */
export const TABLE_BELOW_ROWS = 5;

/** The four steps the analyst sees while Genie works. Genie's own status words map onto them. */
export const STEPS = ['Reading the question', 'Writing SQL', 'Running the query', 'Summarising'] as const;

/** Above this many seconds the wait says why it can be long. Genie can take up to about a minute. */
const LONG_WAIT_SECS = 40;

/**
 * Genie status to a plain step. The hook starts the placeholder at ASKING_AI, so the first two seconds read as
 * Reading the question. A table or a completed status means the answer is being written.
 */
export function stageFor(status: string, hasTable: boolean, elapsed: number): { step: number; label: string } {
  if (hasTable) return { step: 3, label: 'Summarising' };
  switch (status) {
    case 'SUBMITTED':
    case 'FETCHING_METADATA':
    case 'FILTERING_CONTEXT':
      return { step: 0, label: 'Reading the question' };
    case 'ASKING_AI':
      return elapsed < 2 ? { step: 0, label: 'Reading the question' } : { step: 1, label: 'Writing SQL' };
    case 'PENDING_WAREHOUSE':
      return { step: 2, label: 'Waiting for the SQL warehouse' };
    case 'EXECUTING_QUERY':
      return { step: 2, label: 'Running the query' };
    case 'COMPLETED':
      return { step: 3, label: 'Summarising' };
    default:
      return { step: 1, label: 'Working on it' };
  }
}

/** Whole seconds since `since`, ticking every half second. 0 when there is no start time. */
export function useElapsedSeconds(since: number | null): number {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    if (since === null) return;
    const timer = window.setInterval(() => setNow(Date.now()), 500);
    return () => window.clearInterval(timer);
  }, [since]);
  return since === null ? 0 : Math.max(0, Math.floor((now - since) / 1000));
}

interface WaitingProps {
  status: string;
  hasTable: boolean;
  startedAt: number | null;
}

/** Progress while a question runs: the question is already shown above, then the step, a counter and the steps. */
export function Waiting({ status, hasTable, startedAt }: WaitingProps) {
  const elapsed = useElapsedSeconds(startedAt);
  const { step, label } = stageFor(status, hasTable, elapsed);
  return (
    <div className="gd-wait">
      <div className="gd-wait-top">
        <span className="gd-wait-label" role="status" aria-live="polite">
          {label}
          <span className="gd-dots" aria-hidden="true" />
        </span>
        <span className="gd-wait-secs">{`${elapsed} s`}</span>
      </div>
      <div className="gd-bar" aria-hidden="true">
        <i />
      </div>
      <ol className="gd-steps">
        {STEPS.map((name, i) => (
          <li key={name} className={i < step ? 'done' : i === step ? 'now' : undefined}>
            {name}
          </li>
        ))}
      </ol>
      {elapsed >= LONG_WAIT_SECS ? (
        <p className="gd-muted">Still working. Genie can take close to a minute when the warehouse is starting.</p>
      ) : null}
    </div>
  );
}

/** Genie's text answer. Blank lines separate paragraphs, lines starting with a dash are bullets, and **bold** is kept. */
export { stripTables } from './genieText';
import { stripTables } from './genieText';

export function AnswerText({ text }: { text: string }) {
  const blocks = text
    .split(/\n\s*\n/)
    .map((b) => b.trim())
    .filter(Boolean);
  return (
    <div className="ga-text">
      {blocks.map((block, i) => {
        const lines = block.split('\n').map((l) => l.trim());
        if (lines.every((l) => /^[-*] /.test(l))) {
          return (
            <ul key={i}>
              {lines.map((l, j) => (
                <li key={j}>{inline(l.replace(/^[-*] /, ''))}</li>
              ))}
            </ul>
          );
        }
        return (
          <p key={i}>
            {lines.map((l, j) => (
              <Fragment key={j}>
                {j > 0 ? <br /> : null}
                {inline(l)}
              </Fragment>
            ))}
          </p>
        );
      })}
    </div>
  );
}

function inline(text: string): ReactNode[] {
  return text.split(/(\*\*[^*]+\*\*|`[^`]+`)/g).map((part, i) => {
    if (part.startsWith('**') && part.endsWith('**') && part.length > 4) return <b key={i}>{part.slice(2, -2)}</b>;
    if (part.startsWith('`') && part.endsWith('`') && part.length > 2) return <code key={i}>{part.slice(1, -1)}</code>;
    return <Fragment key={i}>{part}</Fragment>;
  });
}

interface TurnProps {
  msg: GenieMessageItem;
  live: boolean;
  startedAt: number | null;
  secs: number | undefined;
  /** Follow-up chips, shown only under the latest finished answer. */
  followUps: { items: Chip[]; from: 'genie' | 'screen' } | null;
  onAsk: (question: string) => void;
  disabled: boolean;
  /** Set when the answer comes from this session's cache, not a live call. */
  cachedAt?: string;
  onRefresh?: () => void;
  /** Compact inline view: text only (tables stripped), the SQL behind a disclosure, no result table or chart. */
  compact?: boolean;
}

/** One answer: text first, then the SQL disclosure, then the table or chart, then follow-ups. */
export function Turn({
  msg,
  live,
  startedAt,
  secs,
  followUps,
  onAsk,
  disabled,
  cachedAt,
  onRefresh,
  compact,
}: TurnProps) {
  const queries = msg.attachments.filter((a) => a.query?.query);
  const hasTable = queries.some((a) => a.attachmentId && msg.queryResults.has(a.attachmentId));
  const failed = msg.status === 'FAILED' || Boolean(msg.error);
  const answering = live && (msg.status !== 'COMPLETED' || !msg.content);

  if (answering) {
    return (
      <div className="gd-turn">
        <Waiting status={msg.status} hasTable={hasTable} startedAt={startedAt} />
      </div>
    );
  }

  return (
    <div className="gd-turn">
      {failed ? (
        <div className="gd-error" role="alert">
          <b>Genie could not answer this question.</b>
          {msg.error ? <span> {msg.error}</span> : null}
          <span> Try a rephrase, or pick a starter question.</span>
        </div>
      ) : msg.content ? (
        <AnswerText text={compact ? stripTables(msg.content) : msg.content} />
      ) : (
        <p className="gd-muted">Genie returned no text for this question.</p>
      )}

      {!failed
        ? queries.map((att) => {
            const data = att.attachmentId ? msg.queryResults.get(att.attachmentId) : undefined;
            return (
              <div className="ga-result" key={att.attachmentId ?? att.query?.statementId}>
                <details className="ga-sql">
                  <summary>Show the SQL</summary>
                  <pre>{att.query?.query}</pre>
                </details>
                {compact ? null : att.query?.title ? <div className="ga-title">{att.query.title}</div> : null}
                {compact ? null : data && resultRows(data) < TABLE_BELOW_ROWS ? (
                  <div className="ga-table">
                    <ResultTable data={data} />
                  </div>
                ) : data ? (
                  <div className="ga-table">
                    <GenieQueryVisualization data={data} />
                  </div>
                ) : (
                  <p className="gd-muted">The table for this answer is not available.</p>
                )}
              </div>
            );
          })
        : null}

      {cachedAt ? (
        <div className="gd-secs gd-cached">
          <span className="gd-badge">Answered earlier</span> {`at ${cachedAt}`}
          {onRefresh ? (
            <button type="button" className="gd-refresh" disabled={disabled} onClick={onRefresh}>
              Refresh
            </button>
          ) : null}
        </div>
      ) : !live && secs !== undefined ? (
        <div className="gd-secs">{`Answered in ${secs} s`}</div>
      ) : null}

      {followUps && followUps.items.length > 0 ? (
        <div className="gd-next">
          <div className="gd-cap">
            {followUps.from === 'genie' ? 'Suggested by Genie' : 'Suggested from this screen'}
          </div>
          <div className="gd-chips">
            {followUps.items.map((c) => (
              <button
                key={c.question}
                type="button"
                className={followUps.from === 'genie' ? 'gd-chip gd-chip-clamp' : 'gd-chip'}
                title={c.question}
                disabled={disabled}
                onClick={() => onAsk(c.question)}
              >
                {c.label}
              </button>
            ))}
          </div>
        </div>
      ) : null}
    </div>
  );
}

/** Genie's suggested follow-ups from every attachment of one answer, without repeats. Genie's own text is the label. */
export function genieSuggestions(msg: GenieMessageItem): Chip[] {
  const seen = new Set<string>();
  for (const att of msg.attachments) {
    for (const q of att.suggestedQuestions ?? []) {
      const t = q.trim();
      if (t) seen.add(t);
    }
  }
  return [...seen].slice(0, 3).map((q) => ({ label: q, question: q }));
}

/** Rows in a statement result. */
export function resultRows(data: ResultData): number {
  const rows = data.result?.dataArray ?? data.result?.data_array ?? [];
  return rows.length;
}

/** A plain table for small results. Columns and values come from the statement result as Genie returned them. */
export function ResultTable({ data }: { data: ResultData }) {
  const columns = (data.manifest?.schema?.columns ?? []).map((c) => c.name);
  const rows = data.result?.dataArray ?? data.result?.data_array ?? [];
  return (
    <table className="gd-tbl">
      <thead>
        <tr>
          {columns.map((c, i) => (
            <th key={`${c}-${i}`}>{c}</th>
          ))}
        </tr>
      </thead>
      <tbody>
        {rows.map((row, r) => (
          <tr key={r}>
            {row.map((v, i) => (
              <td key={i}>{v ?? '—'}</td>
            ))}
          </tr>
        ))}
      </tbody>
    </table>
  );
}
