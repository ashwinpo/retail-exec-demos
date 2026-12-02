import { isGapReason } from './model';
import type { LotAction, LotDec, LotRow, PairKind } from './types';

const PAIR_VERB: Record<PairKind, string> = {
  approve: 'Swap approved',
  fair_match: 'Moved to swaps',
  reject: 'Rejected',
};

export function pairLabel(decision: PairKind, reason?: string): string {
  if (decision === 'reject') {
    if (!reason) return PAIR_VERB.reject;
    return isGapReason(reason) ? `Rejected: ${reason}, added to development opportunities` : `Rejected: ${reason}`;
  }
  return PAIR_VERB[decision];
}

export interface LotChoice {
  label: string;
  action: LotAction;
  target: string | null;
}

export function lotChoices(lot: LotRow): LotChoice[] {
  const dest = lot.transfer_to ?? 'another centre';
  // Transfer needs a destination centre; the server refuses a Transfer without one.
  const transfer: LotChoice[] = lot.target_dc_id
    ? [{ label: `Transfer to ${dest}`, action: 'Transfer', target: lot.target_dc_id }]
    : [];
  return [
    ...transfer,
    { label: 'Promote in stores', action: 'Promote in stores', target: null },
    { label: 'Mark down', action: 'Mark down', target: null },
    { label: 'Leave as is', action: 'Leave as is', target: null },
  ];
}

export function lotDecisionLabel(lot: LotRow, d: LotDec): string {
  if (d.action === 'Transfer') return `Transfer to ${lot.transfer_to ?? d.target_dc ?? 'another centre'}`;
  return d.action;
}

export function lotSuggestedIndex(lot: LotRow): number {
  return Math.max(
    0,
    lotChoices(lot).findIndex((c) => c.action.startsWith(lot.suggested_action))
  );
}
