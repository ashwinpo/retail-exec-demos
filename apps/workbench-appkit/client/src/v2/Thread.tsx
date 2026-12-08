import { genieSuggestions, Turn } from '../workbench/GenieAnswer';
import { useV2, type ThreadRec } from './ctx';
import { lotLabel } from './format';
import type { Item } from './types';

function firstSentence(text: string): string {
  const t = text.replace(/\*\*/g, '').replace(/\s+/g, ' ').trim();
  const m = t.match(/^(.{20,240}?[.!?])(\s|$)/);
  return (m ? m[1] : t.slice(0, 240)).trim();
}

function actionLabel(it: Item): string {
  if (it.kind === 'swap') return 'Approve this swap';
  if (it.kind === 'gap') return 'Shortlist for development';
  return lotLabel(it);
}

/** The inline Genie conversation: question, live progress, answer, one action, follow-ups. */
export function Thread({ fallback }: { fallback: string[] }) {
  const { genie } = useV2();
  const last = genie.recs.length - 1;
  return (
    <>
      {genie.recs.map((rec, i) => (
        <Rec key={`${rec.index}-${i}`} rec={rec} isLast={i === last} fallback={fallback} />
      ))}
      {genie.error ? (
        <div className="gd-error" role="alert">
          <b>Genie stopped with an error.</b> <span>{genie.error}</span>
        </div>
      ) : null}
    </>
  );
}

function Rec({ rec, isLast, fallback: fb }: { rec: ThreadRec; isLast: boolean; fallback: string[] }) {
  const { genie, d, toast } = useV2();
  const msg = rec.cached ? rec.cached.msg : genie.messages[rec.index + 1];
  const live = !rec.cached && genie.streaming && rec.index + 1 === genie.messages.length - 1;
  const done = !!msg && msg.status === 'COMPLETED' && !live;
  const decided = rec.item ? Boolean(d.dec[rec.item.key]) : false;
  const noted = d.notes.some((n) => n.text.startsWith(rec.question.slice(0, 60)));
  const sugg = msg && done ? genieSuggestions(msg) : [];
  const follow =
    isLast && done
      ? sugg.length
        ? { items: sugg, from: 'genie' as const }
        : { items: fb.map((q) => ({ label: q, question: q })), from: 'screen' as const }
      : null;
  return (
    <div className="turn">
      <div className="msg-q">{rec.question}</div>
      {msg ? (
        <Turn
          msg={msg}
          live={live}
          startedAt={rec.start}
          secs={rec.secs}
          cachedAt={rec.cached?.at || undefined}
          disabled={genie.streaming}
          onAsk={(q) => genie.ask(q, { item: rec.item })}
          followUps={follow}
          compact
        />
      ) : (
        <p className="wait">Sending…</p>
      )}
      {done && msg?.content ? (
        <div className="aact">
          {rec.item ? (
            <button
              type="button"
              className="btn primary sm"
              disabled={decided}
              onClick={() => {
                const it = rec.item as Item;
                if (it.kind === 'swap') void d.decide(it, { kind: 'swap', value: 'approve' });
                else if (it.kind === 'gap') void d.decide(it, { kind: 'gap', value: 'shortlist' });
                else void d.decide(it, { kind: 'lot', value: it.action, target: it.target });
                toast('Decision saved. It is on the hand-off.');
              }}
            >
              {decided ? 'Decided ✓' : actionLabel(rec.item)}
            </button>
          ) : (
            <button
              type="button"
              className="btn primary sm"
              disabled={noted}
              onClick={() => {
                void d.addNote(
                  rec.scope || 'home',
                  'Space planning',
                  `${rec.question.slice(0, 120)}: ${firstSentence(msg.content ?? '')}`.slice(0, 400)
                );
                toast('Added to the hand-off for space planning.');
              }}
            >
              {noted ? 'On the hand-off ✓' : 'Add to the hand-off'}
            </button>
          )}
        </div>
      ) : null}
    </div>
  );
}
