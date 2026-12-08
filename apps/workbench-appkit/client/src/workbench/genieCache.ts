import type { GenieMessageItem } from '@databricks/appkit-ui/react';

/*
 * Last answer per self-standing question, kept in sessionStorage for this browser tab. A starter or follow-up chip that
 * was answered earlier in the session shows that answer at once. Typed questions are not cached, because their answer
 * depends on the conversation before them.
 */

const PREFIX = 'gnc-wb-genie:v1:';
const MAX_CHARS = 400_000;

export interface CachedAnswer {
  /** Local time the answer was received, shown on the badge. */
  at: string;
  content: string;
  attachments: GenieMessageItem['attachments'];
  /** Statement results keyed by attachment id, as [id, result] pairs so they survive JSON. */
  results: [string, unknown][];
}

function key(question: string): string {
  return PREFIX + question;
}

export function readAnswer(question: string): CachedAnswer | null {
  try {
    const raw = window.sessionStorage.getItem(key(question));
    return raw ? (JSON.parse(raw) as CachedAnswer) : null;
  } catch {
    return null;
  }
}

/** Stores an answer. Skipped quietly when storage is full or the answer is very large. */
export function writeAnswer(question: string, entry: CachedAnswer): void {
  try {
    const raw = JSON.stringify(entry);
    if (raw.length > MAX_CHARS) return;
    window.sessionStorage.setItem(key(question), raw);
  } catch {
    // Storage unavailable or full: the answer is simply not cached.
  }
}
