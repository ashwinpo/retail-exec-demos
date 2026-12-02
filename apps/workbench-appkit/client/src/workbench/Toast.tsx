import type { ToastMsg } from './hooks';

interface Props {
  msg: ToastMsg | null;
  visible: boolean;
}

/** The live region is always mounted so screen readers announce each save. */
export function Toast({ msg, visible }: Props) {
  const classes = ['toast'];
  if (visible) classes.push('on');
  if (msg?.tone === 'err') classes.push('err');
  return (
    <div className={classes.join(' ')} role="status" aria-live="polite">
      {msg ? (
        <>
          {msg.title}
          <small>{msg.detail}</small>
        </>
      ) : null}
    </div>
  );
}
