import { useEffect, useState } from 'react';

// Data label from the server config (WB_DATA_LABEL in app.yaml). Fetched once and shared.
// On a failed fetch the label stays empty and the next mount retries, so real data is never shown as synthetic.
let cached: string | null = null;
let pending: Promise<string> | null = null;

function load(): Promise<string> {
  pending ??= fetch('/api/config')
    .then((r) => {
      if (!r.ok) throw new Error(`config ${r.status}`);
      return r.json() as Promise<{ dataLabel?: string }>;
    })
    .then((c) => (cached = c.dataLabel ?? ''))
    .catch(() => {
      pending = null;
      return '';
    });
  return pending;
}

export function useDataLabel(): string {
  const [label, setLabel] = useState(cached ?? '');
  useEffect(() => {
    let live = true;
    void load().then((l) => live && setLabel(l));
    return () => {
      live = false;
    };
  }, []);
  return label;
}
