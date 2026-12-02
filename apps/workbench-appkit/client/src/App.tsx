import { useEffect, useState, type CSSProperties } from 'react';
import { ActivityPanel } from './workbench/ActivityPanel';
import { QUEUE_ACCENT } from './workbench/constants';
import { Header } from './workbench/Header';
import { Home } from './workbench/Home';
import { parsePage, useHash, useToast, useWorkbenchData } from './workbench/hooks';
import { Queue } from './workbench/Queue';
import { StoryMode } from './workbench/StoryMode';
import { Toast } from './workbench/Toast';

export default function App() {
  const hash = useHash();
  const page = parsePage(hash);
  const { msg, visible, notify } = useToast();
  const wb = useWorkbenchData(notify);
  const [activityOpen, setActivityOpen] = useState(false);
  const [storyOpen, setStoryOpen] = useState(false);
  // #story in the URL opens the story directly, as in the prototype.
  const story = storyOpen || hash.startsWith('#story');
  const model = wb.model;

  useEffect(() => {
    window.scrollTo(0, 0);
  }, [page]);

  useEffect(() => {
    if (!activityOpen) return;
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setActivityOpen(false);
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [activityOpen]);

  const closeStory = () => {
    setStoryOpen(false);
    if (window.location.hash.startsWith('#story')) window.location.hash = '';
  };

  const accent = page === 'home' ? 'var(--red)' : QUEUE_ACCENT[page];

  return (
    <div className="app" style={{ '--accent': accent } as CSSProperties}>
      <Header onActivity={() => setActivityOpen(true)} onStory={() => setStoryOpen(true)} />
      <main>
        {wb.error ? (
          <div className="card" style={{ padding: 18, marginTop: 16 }}>
            <h2 style={{ fontSize: 16 }}>Could not load the workbench</h2>
            <p className="s2" style={{ fontSize: 13, color: 'var(--ink2)', marginTop: 4 }}>
              Refresh the page to try again. {wb.error}
            </p>
          </div>
        ) : null}
        {!model && !wb.error ? <p className="foot">Loading the workbench…</p> : null}
        {model && page === 'home' ? <Home model={model} /> : null}
        {model && page !== 'home' ? (
          <Queue key={page} kind={page} model={model} actions={wb.actions} keysOn={!story} />
        ) : null}
      </main>
      <Toast msg={msg} visible={visible} />
      {activityOpen ? <ActivityPanel model={model} onClose={() => setActivityOpen(false)} /> : null}
      {story && model ? <StoryMode model={model} onClose={closeStory} /> : null}
    </div>
  );
}
