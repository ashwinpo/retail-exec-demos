import { useDataLabel } from './dataLabel';

interface Props {
  onActivity: () => void;
  onAsk: () => void;
  onStory: () => void;
}

export function Header({ onActivity, onAsk, onStory }: Props) {
  const dataLabel = useDataLabel();
  return (
    <header className="top">
      <div className="brand">
        <i />
        GNC <span>· Assortment Workbench</span>
      </div>
      {dataLabel ? <span className="pill">{dataLabel}</span> : null}
      <div className="sp" />
      <span style={{ fontSize: 12, color: 'var(--mute)' }}>Powered by Databricks</span>
      <button type="button" className="btn askbtn" onClick={onAsk}>
        Ask Genie
      </button>
      <button type="button" className="btn actv" onClick={onActivity}>
        Activity
      </button>
      <button type="button" className="btn storybtn" onClick={onStory}>
        ▶ Present the story
      </button>
    </header>
  );
}
