import { createContext, useContext } from 'react';
import type { GenieMessageItem } from '@databricks/appkit-ui/react';
import type { DecisionsApi } from './decisions';
import type { Category, Item, Model } from './types';
import type { WhyKey } from './why';

/** One question in the inline Genie thread. */
export interface ThreadRec {
  question: string;
  /** Index of the user message in the chat, or -1 for a cached answer. */
  index: number;
  start: number;
  secs?: number;
  cached?: { at: string; msg: GenieMessageItem };
  /** The card the question was asked from, so the answer can offer that card's decision. */
  item: Item | null;
  scope: string;
}

export interface GenieThread {
  recs: ThreadRec[];
  messages: GenieMessageItem[];
  streaming: boolean;
  error: string | null;
  scope: string;
  ask: (question: string, opts?: { item?: Item | null; typed?: boolean; scope?: string }) => void;
  reset: (scope: string) => void;
}

export interface V2Ctx {
  model: Model;
  d: DecisionsApi;
  ev: boolean;
  pr: boolean;
  offline: boolean;
  dataLabel: string;
  genie: GenieThread;
  showWhy: (key: WhyKey, anchor: HTMLElement, cat: Category | null) => void;
  showReject: (item: Item, anchor: HTMLElement) => void;
  toast: (html: string) => void;
  go: (hash: string) => void;
  /** Items still waiting (no current decision). */
  waiting: (filter?: (it: Item) => boolean) => Item[];
}

export const Ctx = createContext<V2Ctx | null>(null);

export function useV2(): V2Ctx {
  const c = useContext(Ctx);
  if (!c) throw new Error('useV2 outside the v2 app');
  return c;
}
