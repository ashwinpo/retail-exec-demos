import type { sql } from '@databricks/appkit';

type SqlParam = ReturnType<typeof sql.string>;

// Minimal structural type for the AppKit handle this app uses, so route modules do not depend on plugin internals.
export interface AppKitLike {
  lakebase: {
    query: (text: string, params?: unknown[]) => Promise<{ rows: Record<string, unknown>[] }>;
  };
  analytics: {
    query: (text: string, parameters?: Record<string, SqlParam>) => Promise<unknown>;
  };
  server: {
    extend: (fn: (app: import('express').Application) => void) => void;
  };
}
