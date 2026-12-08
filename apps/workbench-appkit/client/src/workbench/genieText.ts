/**
 * Removes markdown tables (header, separator and body rows) and long raw ids from an answer, for the compact inline
 * view where there is no room for a table. A fallback: the Genie space is told not to write tables at all.
 */
export function stripTables(text: string): string {
  const lines = text.split('\n');
  const out: string[] = [];
  for (let i = 0; i < lines.length; i++) {
    const l = lines[i].trim();
    const isRow = /^\|.*\|$/.test(l);
    const nextSep = i + 1 < lines.length && /^\|?\s*:?-{3,}/.test(lines[i + 1].trim());
    if (isRow || (nextSep && l.includes('|')) || /^\|?\s*:?-{3,}[-|: ]*$/.test(l)) continue;
    out.push(lines[i]);
  }
  return out
    .join('\n')
    .replace(/\b(pair )?id\s+[0-9a-f]{16,}\b/gi, '')
    .replace(/\b[0-9a-f]{24,}\b/gi, '')
    .replace(/\*\*(.+?)\*\*/g, '$1')
    .replace(/\s+\u2014\s+/g, ', ')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}
