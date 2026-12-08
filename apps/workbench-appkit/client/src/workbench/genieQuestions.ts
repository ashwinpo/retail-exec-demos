import type { GenieContext } from './genieContext';

/*
 * Starter questions and follow-up chips for the Ask Genie drawer. Each chip shows a short label and sends the full
 * question, which names the products, ids or lot numbers on screen, so Genie can answer without the page. The
 * questions were run against the Assortment & Science Workbench space (genie/workbench.json lists its tables) before
 * they were added here.
 */

export interface Chip {
  /** Short text shown on the chip, about eight words at most. */
  label: string;
  /** The full, self-standing question sent to Genie. */
  question: string;
}

export function chipLabel(ctx: GenieContext | null): string {
  if (!ctx) return 'Whole workbench';
  switch (ctx.kind) {
    case 'category':
      return `Category: ${ctx.category.category_name}`;
    case 'swap':
      return `Swap: ${ctx.swap.tp_name} vs ${ctx.swap.own_name}`;
    case 'opportunity':
      return `Opportunity: ${ctx.group.title}`;
    case 'lot':
      return `Lot ${ctx.lot.lot_number || ctx.lot.lot_id}: ${ctx.lot.product_name} at ${ctx.lot.dc}`;
  }
}

/** The kind label used in the context chip caption and the "questions for this" heading. */
export function kindLabel(ctx: GenieContext | null): string {
  if (!ctx) return 'workbench';
  return { category: 'category', swap: 'swap', opportunity: 'opportunity', lot: 'lot' }[ctx.kind];
}

const DEFAULT_STARTERS: Chip[] = [
  {
    label: 'Fastest-growing low-share categories',
    question: "Which categories are growing fastest where GNC's share of category sales is below 25 percent?",
  },
  {
    label: 'Expiring lots with a transfer option',
    question: 'Which expiring lots have a transfer option, and how many units are at risk?',
  },
  {
    label: 'Categories with most unmatched products',
    question: 'Which categories have the most other-brand products with no GNC alternative?',
  },
  {
    label: 'Review decisions this week',
    question: 'What review decisions were saved this week, and which were swaps, opportunities or lot proposals?',
  },
];

/** Fallback follow-ups, used only when Genie returns no suggested questions for an answer. */
const DEFAULT_FOLLOW_UPS: Chip[] = [
  {
    label: 'Fastest-growing low-share categories',
    question: 'Which categories are growing fastest where GNC share is below 25 percent?',
  },
  { label: 'Lots expiring within 30 days', question: 'Which expiring lots expire within 30 days?' },
];

export function startersFor(ctx: GenieContext | null): Chip[] {
  if (!ctx) return DEFAULT_STARTERS;
  switch (ctx.kind) {
    case 'category': {
      const c = ctx.category.category_name;
      return [
        {
          label: 'Growth vs other brands',
          question: `For the ${c} category, compare GNC brands' sales growth with other brands' growth over the last 52 weeks, and give GNC's share of category sales.`,
        },
        {
          label: 'Swaps and opportunities in this category',
          question: `In ${c}, how many swaps and development opportunities are there, and which other-brand products sell the most units with no GNC alternative?`,
        },
        {
          label: 'Rank by sales and growth',
          question: `Where does ${c} rank among categories by net sales and by growth?`,
        },
        {
          label: 'Fastest-growing other brands',
          question: `In ${c}, which other-brand products grew fastest over the last 52 weeks, and how many units did each sell?`,
        },
      ];
    }
    case 'swap': {
      const s = ctx.swap;
      const tp = `other-brand product ${s.tp_product_id} ${s.tp_name}`;
      const own = `GNC product${s.own_product_id ? ` ${s.own_product_id}` : ''} ${s.own_name}`;
      return [
        {
          label: 'Compare units, share and margin',
          question: `For ${tp} and ${own}, compare 52-week units, share of category sales and margin index, and say whether the GNC product is a fair swap.`,
        },
        {
          label: 'Compare growth vs prior year',
          question: `For ${tp} and ${own}, compare growth versus the prior year and say which one is growing faster.`,
        },
        {
          label: 'Other close GNC alternatives',
          question: `Besides ${own}, which GNC products are judged close alternatives to ${tp}, and what are their judge scores?`,
        },
        {
          label: 'Form, price band and AI reason',
          question: `Are ${tp} and ${own} the same form and price band, and what reason did the AI give for the match?`,
        },
      ];
    }
    case 'opportunity': {
      const g = ctx.group;
      const p = ctx.product;
      const opp = `development opportunity ${g.key}`;
      const top = `other-brand product ${p.tp_product_id} ${p.product_name}`;
      return [
        {
          label: 'Units and growth by product',
          question: `For ${opp}, list the other-brand products with no fair GNC alternative (gap is true) with their 52-week units, growth versus the prior year and months ahead of last year, and say which sells the most.`,
        },
        {
          label: 'Closest GNC candidates and why not',
          question: `For ${top}, list the closest GNC candidates with their judge scores and the reason each is not a swap.`,
        },
        {
          label: 'Margin: GNC vs other brands',
          question: `For development opportunity ${g.key} in ${g.sub}, what is GNC's own-brand margin percentage, and what is the margin of the other-brand products in it?`,
        },
        ctx.group.products.length > 1
          ? {
              label: 'Units and months ahead of last year',
              question: `For other-brand product ${ctx.group.products[1].tp_product_id} ${ctx.group.products[1].product_name}, how many units did it sell in the last 52 weeks, and was it ahead of last year in most months?`,
            }
          : {
              label: 'Units and months ahead of last year',
              question: `For ${top}, how many units did it sell in the last 52 weeks, and was it ahead of last year in most months?`,
            },
      ];
    }
    case 'lot': {
      const l = ctx.lot;
      const lot = `lot ${l.lot_number} of ${l.product_name}`;
      return [
        {
          label: 'Days to sell at this DC',
          question: `For ${lot} at ${l.dc}, how many units are on hand, how many days until it expires, and how many days would it take to sell them at ${l.dc}'s current pace? Pace is units per week, so days to sell is units on hand divided by pace over 7.`,
        },
        l.transfer_to
          ? {
              label: 'Can the transfer centre sell it in time',
              question: `For ${lot}, would ${l.transfer_to} sell the units before expiry, given its weekly pace and 5 days of transit?`,
            }
          : {
              label: 'Can another DC sell it in time',
              question: `For ${lot}, which DC sells ${l.product_name} fast enough to clear the units before expiry?`,
            },
        {
          label: 'Every expiring lot of this product',
          question: `For ${l.product_name}, list every expiring lot with its DC, days to expiry, units remaining and suggested action.`,
        },
        l.transfer_to
          ? {
              label: 'Pace at each centre',
              question: `For ${l.product_name}, compare the weekly selling pace (units per week) at ${l.dc} with ${l.transfer_to}.`,
            }
          : {
              label: 'Pace at each centre',
              question: `For ${l.product_name}, compare the weekly selling pace (units per week) at each DC.`,
            },
      ];
    }
  }
}

export function followUpsFor(ctx: GenieContext | null): Chip[] {
  if (!ctx) return DEFAULT_FOLLOW_UPS;
  switch (ctx.kind) {
    case 'category': {
      const c = ctx.category.category_name;
      return [
        {
          label: 'Fastest other brands here',
          question: `Which other-brand products in ${c} are growing fastest over the last 52 weeks?`,
        },
        { label: 'Highest margin-index swaps', question: `Which swaps in ${c} have the highest margin index?` },
      ];
    }
    case 'swap': {
      const s = ctx.swap;
      return [
        {
          label: 'Last 12 months vs a year earlier',
          question: `How has ${s.tp_name} (product ${s.tp_product_id}) changed over the last 12 months, compared with a year earlier?`,
        },
        {
          label: 'Other close GNC alternatives',
          question: `Which other GNC products are close alternatives to ${s.tp_name} (product ${s.tp_product_id})?`,
        },
      ];
    }
    case 'opportunity': {
      const p = ctx.product;
      return [
        {
          label: 'Last 12 months vs a year earlier',
          question: `How has ${p.product_name} (product ${p.tp_product_id}) changed over the last 12 months, compared with a year earlier?`,
        },
        {
          label: 'Top sellers in this opportunity',
          question: `Which other-brand products in ${ctx.group.key} sold the most units in the last 52 weeks?`,
        },
      ];
    }
    case 'lot': {
      const l = ctx.lot;
      return [
        {
          label: 'Fastest DCs for this product',
          question: `Which DCs sell ${l.product_name} fastest, and how do their weekly paces compare?`,
        },
        {
          label: 'Other lots expiring within 90 days',
          question: `Which other lots of ${l.product_name} expire within 90 days?`,
        },
      ];
    }
  }
}
