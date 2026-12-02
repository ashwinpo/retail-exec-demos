// Stand-in for @ast-grep/napi in the standalone build. AppKit imports it for type generation, which never runs in a
// deployed app. Any call fails loudly instead of loading a native binary.
export const Lang = {} as Record<string, string>;
export function parse(): never {
  throw new Error('@ast-grep/napi is not available in the standalone build (type generation runs at dev time only)');
}
