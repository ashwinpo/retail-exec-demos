import type { ReactNode } from 'react';
import type { QueueCopy } from './queueCopy';

interface Props {
  copy: QueueCopy;
  list: ReactNode;
  detail: ReactNode;
}

/** Crumb, context card, decision records card, then the list and detail panels. */
export function QueueShell({ copy, list, detail }: Props) {
  return (
    <>
      <div className="crumb">
        <a href="#">← Queues</a> &nbsp;/&nbsp; {copy.title}
      </div>
      <div className="qhead">
        <div className="card ctx">
          <div className="kicker">{copy.title}</div>
          <h1 style={{ fontSize: 22, marginTop: 4 }}>{copy.head}</h1>
          <p>{copy.ctx}</p>
          <div className="facts">
            {copy.facts.map(([value, label]) => (
              <div className="fact" key={label}>
                <div className="v">{value}</div>
                <div className="l">{label}</div>
              </div>
            ))}
          </div>
        </div>
        <div className="card does">
          <div className="h">Your decision records</div>
          <p>{copy.rec}</p>
          <div className="h">Who acts on it</div>
          <p>{copy.use}</p>
          <div className="h">What we track</div>
          <p>{copy.track}</p>
        </div>
      </div>
      <div className="work">
        {list}
        <div className="card detail">{detail}</div>
      </div>
    </>
  );
}
