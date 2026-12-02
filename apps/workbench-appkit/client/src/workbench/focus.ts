// Hand-off from the home charts to the swaps queue: the category a user clicked on the bubble chart.
// The queue reads it on first render and clears it after mount, so a later visit starts unfiltered.
// Reading and clearing are separate so a double render (React StrictMode) cannot lose the value.
let pending: string | null = null;

export function setFocusCategory(category: string | null): void {
  pending = category;
}

export function peekFocusCategory(): string | null {
  return pending;
}

export function clearFocusCategory(): void {
  pending = null;
}
