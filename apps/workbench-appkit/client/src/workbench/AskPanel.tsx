import { useState } from 'react';
import { GenieChat } from '@databricks/appkit-ui/react';
import { ASK_QUESTIONS } from './constants';

interface Props {
  chips?: boolean;
}

/**
 * Genie chat with the three prototype questions. GenieChat does not take a prefilled
 * question, so a chip shows the question as a hint to paste into the chat.
 */
export function AskPanel({ chips = true }: Props) {
  const [hint, setHint] = useState<string | null>(null);
  const [open, setOpen] = useState(false);

  const copy = (text: string) => {
    void navigator.clipboard?.writeText(text).catch(() => undefined);
  };

  return (
    <div>
      {chips ? (
        <div className="gq">
          {ASK_QUESTIONS.map((q) => (
            <button key={q} type="button" aria-pressed={hint === q} onClick={() => setHint(q)}>
              {q}
            </button>
          ))}
        </div>
      ) : null}
      {hint ? (
        <div className="gans on">
          <b>{hint}</b>
          <div style={{ marginTop: 4 }}>
            Paste this question into the Genie chat below. Genie answers from the governed tables.
          </div>
          <button
            type="button"
            className="btn"
            style={{ marginTop: 8, fontSize: 12, padding: '4px 9px' }}
            onClick={() => copy(hint)}
          >
            Copy question
          </button>
        </div>
      ) : null}
      <div style={{ marginTop: 10 }}>
        <button type="button" className="btn" aria-expanded={open} onClick={() => setOpen((o) => !o)}>
          {open ? 'Hide Genie chat' : 'Open Genie chat'}
        </button>
      </div>
      {open ? (
        <div className="genie-wrap">
          <GenieChat alias="default" placeholder="Ask about this product" />
        </div>
      ) : null}
    </div>
  );
}
