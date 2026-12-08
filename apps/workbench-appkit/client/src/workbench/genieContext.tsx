import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import type { Candidate, Category, LotItem, OppGroup, OppProduct, SwapItem } from './types';

/**
 * What the analyst is looking at. Detail views set this from their real model fields, and the Ask Genie drawer
 * reads it for the context chip and the starter questions. Each variant carries the fields that go into the questions.
 */
export type GenieContext =
  | { kind: 'category'; category: Category; swapCount: number; opportunityCount: number }
  | { kind: 'swap'; swap: SwapItem }
  | { kind: 'opportunity'; group: OppGroup; product: OppProduct; candidates: Candidate[] }
  | { kind: 'lot'; lot: LotItem };

/** Stable identity for a context, so an effect re-runs only when the analyst moves to a different item. */
export function contextKey(ctx: GenieContext): string {
  switch (ctx.kind) {
    case 'category':
      return `category:${ctx.category.category_name}`;
    case 'swap':
      return `swap:${ctx.swap.tp_product_id}:${ctx.swap.own_product_id ?? ctx.swap.own_name}`;
    case 'opportunity':
      return `opportunity:${ctx.group.key}:${ctx.product.tp_product_id}`;
    case 'lot':
      return `lot:${ctx.lot.lot_id}`;
  }
}

interface GenieStore {
  context: GenieContext | null;
  setContext: (ctx: GenieContext | null) => void;
  open: boolean;
  openDrawer: () => void;
  closeDrawer: () => void;
  /** Element that had focus when the drawer opened. Focus goes back there on close. */
  opener: { current: HTMLElement | null };
}

const StoreContext = createContext<GenieStore | null>(null);

export function GenieProvider({ children }: { children: ReactNode }) {
  const [context, setContextState] = useState<GenieContext | null>(null);
  const [open, setOpen] = useState(false);
  const opener = useRef<HTMLElement | null>(null);

  const setContext = useCallback((ctx: GenieContext | null) => setContextState(ctx), []);

  const openDrawer = useCallback(() => {
    opener.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    setOpen(true);
  }, []);

  const closeDrawer = useCallback(() => {
    setOpen(false);
    const back = opener.current;
    opener.current = null;
    // Return focus to the button that opened the drawer, if it is still on the page.
    if (back && document.contains(back)) back.focus();
  }, []);

  const value = useMemo<GenieStore>(
    () => ({ context, setContext, open, openDrawer, closeDrawer, opener }),
    [context, setContext, open, openDrawer, closeDrawer]
  );
  return <StoreContext.Provider value={value}>{children}</StoreContext.Provider>;
}

function useStore(): GenieStore {
  const store = useContext(StoreContext);
  if (!store) throw new Error('Genie store is missing. Wrap the app in GenieProvider.');
  return store;
}

/** Read by the drawer: the current context and whether the drawer is open. */
export function useGenieDrawer(): Pick<GenieStore, 'context' | 'open' | 'closeDrawer' | 'openDrawer'> {
  const { context, open, closeDrawer, openDrawer } = useStore();
  return { context, open, closeDrawer, openDrawer };
}

/**
 * Called by a detail view with the item it is showing. The context is set on mount and on every change of item,
 * and cleared when the view goes away. Pass null when there is nothing to set.
 */
export function useGenieScope(ctx: GenieContext | null): void {
  const { setContext } = useStore();
  const key = ctx ? contextKey(ctx) : '';

  useEffect(() => {
    setContext(ctx);
    return () => setContext(null);
    // Only the identity of the item matters here. The context object itself is read from the render that changed it.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, setContext]);
}

/** Opens the drawer. Used by the Ask buttons on each view and in the header. */
export function useOpenGenie(): () => void {
  return useStore().openDrawer;
}
