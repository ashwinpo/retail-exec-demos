import type { OppKind, QueueKind } from './types';

/** Rejections that move the product into development opportunities. */
export const GAP_REASONS: readonly string[] = ['Not a fair match', 'Different format', 'Different dose or ingredient'];

/** Rejections that only reject the pair. */
export const STAY_REASONS: readonly string[] = ['Shopper would not switch', 'Vendor relationship'];

export const ALL_REASONS: readonly string[] = [...GAP_REASONS, ...STAY_REASONS];

export const ASK_QUESTIONS: readonly string[] = [
  'Who buys this?',
  'Has this been tried before?',
  'What is our price per serving vs theirs?',
];

/** Cancel themes that are not product-specific. They sit below the specific reasons. */
export const CAT_TAIL: readonly string[] = ['No reason given', 'Other or unclear'];

export const LEVER: Record<string, string> = {
  'Too much product or cadence': 'delivery cadence and pack size, not the product',
  Price: 'price against the nearest alternative',
  'Out of stock': 'stock cover, linked to the expiring lots and stock story',
  'Product issue (taste, results, side effects)': 'a product quality and taste review',
  'Switched to another brand': 'the competing brand offer, a price or format check',
  "Didn't mean to subscribe": 'checkout and subscription sign-up copy',
  Disengaged: 'reminder cadence and first-order reminders',
  Discontinued: 'range changes and substitution messages',
  'Payment failed': 'payment retry rules',
};

export const TRANSIT_DAYS = 5;
export const LAUNCH_COST_PTS = 6;
export const DUMBBELL_COUNT = 6;
export const FALLBACK_CHART_COUNT = 10;
export const CATALOGUE_SQUARES = 200;

export const QUEUE_ACCENT: Record<QueueKind, string> = {
  swaps: 'var(--red)',
  gaps: 'var(--teal)',
  lots: 'var(--amber)',
};

export const QUEUE_TITLE: Record<QueueKind, string> = {
  swaps: 'Product swaps',
  gaps: 'Development opportunities',
  lots: 'Expiring lots',
};

export const RED = '#C8102E';
export const TEAL = '#2BB3B1';
export const GREY = '#8A94A3';
export const AMBER = '#E3A34C';
export const GREEN = '#1F7A4D';

export const OPP_LABEL: Record<OppKind, string> = {
  shortlist: 'Shortlisted for development',
  watch: 'Watching for a quarter',
  pass: 'Passed',
};
