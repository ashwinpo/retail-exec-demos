import { normalizeRaw, toActivity, toDecisionState } from './normalize';
import type { ActivityRow, DecisionState, LotAction, OppKind, PairKind, RawData, Row } from './types';

export const WB_KEYS = [
  'wb_kpi',
  'wb_category',
  'wb_swaps',
  'wb_opportunity_products',
  'wb_opportunities',
  'wb_opportunity_candidates',
  'wb_lots',
  'wb_cancel_mix',
] as const;

export type WbKey = (typeof WB_KEYS)[number];

export interface SaveResult {
  decision_id: number;
  decided_at: string;
  ms: number;
}

export interface PairBody {
  pair_id: string;
  tp_product_id: string;
  decision: PairKind;
  reason?: string;
  own_product_id?: string;
}

export interface OppBody {
  opp_key: string;
  decision: OppKind;
  note: string;
}

export interface LotBody {
  lot_id: string;
  action: LotAction;
  target_dc?: string;
}

export class ApiError extends Error {
  status: number;

  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

async function request<T>(path: string, init?: RequestInit): Promise<T> {
  const headers: Record<string, string> = { Accept: 'application/json' };
  if (init?.body) headers['Content-Type'] = 'application/json';
  const res = await fetch(path, { ...init, headers });
  if (!res.ok) {
    throw new ApiError(res.status, `${init?.method ?? 'GET'} ${path} failed with ${res.status}`);
  }
  return (await res.json()) as T;
}

function post(path: string, body: unknown): Promise<SaveResult> {
  return request<SaveResult>(path, { method: 'POST', body: JSON.stringify(body) }).then((r) => ({
    ...r,
    ms: Number(r.ms),
  }));
}

export async function fetchWbRows(key: WbKey): Promise<Row[]> {
  const body = await request<{ rows?: Row[] }>(`/api/wb/${key}`);
  return body.rows ?? [];
}

/** All eight workbench views, fetched together and normalized. */
export async function loadRaw(): Promise<RawData> {
  const entries = await Promise.all(WB_KEYS.map(async (key: WbKey) => [key, await fetchWbRows(key)] as const));
  return normalizeRaw(Object.fromEntries(entries));
}

export async function fetchDecisions(): Promise<DecisionState> {
  const body = await request<{ pairs?: Row[]; opportunities?: Row[]; lots?: Row[] }>('/api/decisions');
  return toDecisionState(body.pairs ?? [], body.opportunities ?? [], body.lots ?? []);
}

export function postPair(body: PairBody): Promise<SaveResult> {
  return post('/api/decisions/pair', body);
}

export function postOpportunity(body: OppBody): Promise<SaveResult> {
  return post('/api/decisions/opportunity', body);
}

export function postLot(body: LotBody): Promise<SaveResult> {
  return post('/api/decisions/lot', body);
}

export async function fetchActivity(): Promise<ActivityRow[]> {
  const body = await request<{ rows?: Row[] }>('/api/activity');
  return toActivity(body.rows ?? []);
}
