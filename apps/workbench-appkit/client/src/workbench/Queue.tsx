import { GapsQueue } from './GapsQueue';
import type { Actions } from './hooks';
import { LotsQueue } from './LotsQueue';
import { SwapsQueue } from './SwapsQueue';
import type { Model, QueueKind } from './types';

interface Props {
  kind: QueueKind;
  model: Model;
  actions: Actions;
  keysOn: boolean;
}

export function Queue({ kind, model, actions, keysOn }: Props) {
  if (kind === 'swaps') return <SwapsQueue model={model} actions={actions} keysOn={keysOn} />;
  if (kind === 'gaps') return <GapsQueue model={model} actions={actions} keysOn={keysOn} />;
  return <LotsQueue model={model} actions={actions} keysOn={keysOn} />;
}
