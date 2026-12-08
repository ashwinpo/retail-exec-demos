import { useCallback, useEffect, useState } from 'react';
import { Ctx, type V2Ctx } from './ctx';
import { buildModel, loadRawV2, LOAD_STEPS, V2_KEYS, type RawV2, type V2Key } from './data';
import { LoadScreen } from './LoadScreen';
import { REJECT_REASONS, useDecisions } from './decisions';
import { fixtureRaw } from './fixtures';
import { fmt } from './format';
import { Handoff, totals } from './Handoff';
import { Home } from './Home';
import { Queues } from './Queues';
import { Room } from './Room';
import type { Category, Item, ItemKind, Model } from './types';
import { useThread } from './useThread';
import { whyFor, type WhyKey } from './why';

function useHashRoute(): string {
  const [h, setH] = useState(() => window.location.hash || '#/home');
  useEffect(() => {
    const on = () => setH(window.location.hash || '#/home');
    window.addEventListener('hashchange', on);
    return () => window.removeEventListener('hashchange', on);
  }, []);
  return h;
}

const params = new URLSearchParams(window.location.search);
const FIXTURE = params.get('fixture');
/** Page start, for the load time shown in Evidence mode. */
const T0 = performance.now();
/** Decisions made before this page load are on the hand-off, but the tray only appears for this session's work. */
const SESSION_START = new Date().toISOString();

function readFlag(key: string): boolean {
  try {
    return window.localStorage.getItem(key) === '1';
  } catch {
    return false;
  }
}
function writeFlag(key: string, v: boolean): void {
  try {
    window.localStorage.setItem(key, v ? '1' : '0');
  } catch {
    /* storage blocked: the toggle still works for this page */
  }
}

interface Pop {
  route: string;
  key: WhyKey;
  cat: Category | null;
  x: number;
  y: number;
}

export function App2() {
  const route = useHashRoute();
  const [model, setModel] = useState<Model | null>(() =>
    FIXTURE && !FIXTURE.startsWith('shape-') ? buildModel(fixtureRaw()) : null
  );
  // ?fixture=shape-<name>: the ugly fixture with categories, ranking and brief from scripts/test_rank.py (real ranking
  // SQL run on a fixed data shape). Loaded on demand so the fixtures never ship in the normal page load.
  useEffect(() => {
    if (!FIXTURE?.startsWith('shape-')) return;
    void import('./shapes.gen.json').then((m) => {
      const all = (m.default ?? m) as unknown as Record<string, Partial<RawV2>>;
      const shape = all[FIXTURE.slice(6)];
      setModel(buildModel({ ...fixtureRaw(), ...(shape ?? {}) }));
    });
  }, []);
  const [error, setError] = useState<string | null>(null);
  const [label, setLabel] = useState(FIXTURE ? 'Fixture data' : 'Synthetic data');
  const [ev, setEv] = useState(() => readFlag('wb2-ev'));
  const [pr, setPr] = useState(() => readFlag('wb2-pr'));
  const [pop, setPop] = useState<Pop | null>(null);
  const [rej, setRej] = useState<{ route: string; item: Item; x: number; y: number } | null>(null);
  const [toastMsg, setToastMsg] = useState<{ text: string; id: number } | null>(null);
  const toast = useCallback((m: string) => setToastMsg({ text: m, id: Date.now() }), []);
  useEffect(() => {
    if (!toastMsg) return;
    const t = window.setTimeout(() => setToastMsg(null), 3600);
    return () => window.clearTimeout(t);
  }, [toastMsg]);
  const [loadMs, setLoadMs] = useState<number | null>(null);
  const [doneKeys, setDoneKeys] = useState<V2Key[]>([]);
  const [attempt, setAttempt] = useState(0);
  const d = useDecisions(Boolean(FIXTURE), toast);
  const genie = useThread(Boolean(FIXTURE));

  useEffect(() => {
    let live = true;
    if (FIXTURE) return;
    fetch('/api/config')
      .then((r) => (r.ok ? r.json() : null))
      .then((c: { dataLabel?: string } | null) => {
        if (live && c?.dataLabel) setLabel(c.dataLabel);
      })
      .catch(() => undefined);
    const started = performance.now();
    loadRawV2((k) => live && setDoneKeys((prev) => (prev.includes(k) ? prev : [...prev, k])))
      .then((raw) => {
        if (!live) return;
        setModel(buildModel(raw));
        setLoadMs(Math.round(performance.now() - (attempt ? started : T0)));
      })
      .catch((e: unknown) => live && setError(e instanceof Error ? e.message : 'unknown error'));
    return () => {
      live = false;
    };
  }, [attempt]);

  useEffect(() => {
    window.scrollTo(0, 0);
  }, [route]);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        setPop(null);
        setRej(null);
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  const go = useCallback((h: string) => {
    window.location.hash = h;
  }, []);

  const waiting = useCallback(
    (f?: (it: Item) => boolean) => (model ? model.items.filter((it) => !d.dec[it.key] && (!f || f(it))) : []),
    [model, d.dec]
  );

  const ctx: V2Ctx | null = model
    ? {
        model,
        d,
        ev: ev && !pr,
        pr,
        offline: Boolean(FIXTURE),
        dataLabel: label,
        genie,
        showWhy: (key, anchor, cat) => {
          const r = anchor.getBoundingClientRect();
          setRej(null);
          setPop({
            route: window.location.hash || '#/home',
            key,
            cat,
            x: Math.min(r.left + window.scrollX, window.innerWidth - 360),
            y: r.bottom + window.scrollY + 8,
          });
        },
        showReject: (item, anchor) => {
          const r = anchor.getBoundingClientRect();
          setPop(null);
          setRej({
            route: window.location.hash || '#/home',
            item,
            x: r.left + window.scrollX,
            y: r.bottom + window.scrollY + 6,
          });
        },
        toast,
        go,
        waiting,
      }
    : null;

  const [, view, arg] = route.split('/');
  const roomSlug = view === 'room' ? decodeURIComponent(arg ?? '') : '';
  const top = model?.categories
    .filter((c) => c.focus && c.rank !== null)
    .sort((a, b) => (a.rank ?? 99) - (b.rank ?? 99))[0];

  // Six-minute path for Present mode. Each step is done when the screen state shows it.
  const inTop = (k: ItemKind) =>
    top && model ? model.items.filter((it) => it.kind === k && it.category === top.name) : [];
  const stepsAll: [string, string, boolean, ItemKind | null][] = top
    ? [
        ['0:00', `Read the brief, then open ${top.name}`, view === 'room' || view === 'handoff', null],
        ['1:00', 'Tap a number, then Ask Genie why. Talk over the wait', genie.recs.length > 0, null],
        ['2:00', 'Approve the first strong swap', inTop('swap').some((it) => d.dec[it.key]), 'swap'],
        ['3:00', 'Shortlist the top gap and show its deals', inTop('gap').some((it) => d.dec[it.key]), 'gap'],
        [
          '4:00',
          'Send a lot decision. The suggestion explains itself',
          inTop('lot').some((it) => d.dec[it.key]),
          'lot',
        ],
        ['5:00', 'Review the hand-off', view === 'handoff', null],
      ]
    : [];
  // Steps for a kind the top category does not have are dropped, so the path never asks for a card that is not there.
  const steps: [string, string, boolean][] = stepsAll
    .filter((s) => s[3] === null || inTop(s[3]).length > 0)
    .map((s, i) => [`${i}:00`, s[1], s[2]]);
  const cur = Math.max(0, steps.findIndex((s) => !s[2]) === -1 ? steps.length - 1 : steps.findIndex((s) => !s[2]));
  const decidedN = Object.keys(d.dec).length + d.notes.length;
  const tt = model ? totals(model.items, d.dec) : { gain: 0, saved: 0, dev: 0, n: 0 };
  const lastKey = d.stack[d.stack.length - 1];
  const lastItem = lastKey && model ? model.items.find((it) => it.key === lastKey) : undefined;
  const popOn = pop && pop.route === route ? pop : null;
  const rejOn = rej && rej.route === route ? rej : null;
  const why = popOn && model ? whyFor(popOn.key, popOn.cat, model.thresholds, model.asof) : null;

  const rootCls = `v2 ${ev && !pr ? 'evidence' : ''} ${pr ? 'present' : ''}`;
  return (
    <div
      className={rootCls}
      style={{ minHeight: '100vh' }}
      onClick={(e) => {
        const t = e.target as HTMLElement;
        if (!t.closest('.pop') && !t.closest('.whyable') && !t.closest('.claim') && !t.closest('.info')) setPop(null);
        if (!t.closest('.menu') && !t.closest('.btn')) setRej(null);
      }}
    >
      <header className="top">
        <div className="wrap">
          <div className="brand">
            <span className="sq" />
            GNC <span className="app">Assortment Workbench</span>
          </div>
          <span className="pill">{label}</span>
          <nav className="main" aria-label="Main">
            <a href="#/home" className={view === 'home' || !view ? 'on' : ''}>
              Where to act
            </a>
            <a href="#/queues/swap" className={view === 'queues' ? 'on' : ''}>
              Queues
            </a>
            <a href="#/handoff" className={view === 'handoff' ? 'on' : ''}>
              Hand-off <span className="ct">{decidedN || ''}</span>
            </a>
          </nav>
          <div className="hdr-right">
            <button
              type="button"
              className={`toggle ${ev && !pr ? 'on' : ''}`}
              aria-pressed={ev && !pr}
              onClick={() => {
                const v = !(ev && !pr);
                setEv(v);
                writeFlag('wb2-ev', v);
                if (v) {
                  setPr(false);
                  writeFlag('wb2-pr', false);
                }
              }}
            >
              <span className="sw" />
              Evidence
            </button>
            <button
              type="button"
              className={`toggle ${pr ? 'on' : ''}`}
              aria-pressed={pr}
              onClick={() => {
                setPr(!pr);
                writeFlag('wb2-pr', !pr);
              }}
            >
              <span className="sw" />
              Present
            </button>
          </div>
        </div>
      </header>
      {pr && steps.length ? (
        <div className="stephint" style={{ display: 'block' }}>
          <div className="wrap">
            <div className="dots">
              {steps.map((s, i) => (
                <i key={s[0]} className={i < cur ? 'on' : i === cur ? 'cur' : ''} />
              ))}
            </div>
            <span>
              <b>{steps[cur][0]}</b>
              {`Step ${cur + 1} of ${steps.length} · ${steps[cur][1]}`}
            </span>
          </div>
        </div>
      ) : null}
      <main className="wrap">
        {error || !model || !ctx ? (
          <LoadScreen
            key={attempt}
            steps={LOAD_STEPS}
            done={doneKeys}
            total={V2_KEYS.length}
            error={error}
            onRetry={() => {
              setError(null);
              setDoneKeys([]);
              setAttempt((x) => x + 1);
            }}
          />        ) : (
          <Ctx.Provider value={ctx}>
            {view === 'room' ? <Room key={roomSlug} slug={roomSlug} /> : null}
            {view === 'queues' ? (
              <Queues key={arg} kind={(['swap', 'gap', 'lot'].includes(arg ?? '') ? arg : 'swap') as ItemKind} />
            ) : null}
            {view === 'handoff' ? <Handoff /> : null}
            {!view || view === 'home' || !['room', 'queues', 'handoff'].includes(view) ? <Home /> : null}
            {ev && !pr && model ? (
              <div className="foot-note">
                {`Loaded in ${loadMs ?? '?'} ms from ${16} snapshot tables. Assertions: ${model.assertions.length ? model.assertions.map((a) => `${a.id} ${a.severity} ${a.failures}`).join(', ') : 'all passing'}. Deals dropped before the app: ${model.dealsDropped.map((x) => `${x.n} ${x.why}`).join(', ') || 'none'}.`}
              </div>
            ) : null}
          </Ctx.Provider>
        )}
      </main>

      <div
        className={`tray ${(d.stack.length || d.notes.some((n) => n.id < 0 || n.at > SESSION_START)) && view !== 'handoff' ? 'show' : ''}`}
      >
        <span className="n">{`${decidedN} decision${decidedN === 1 ? '' : 's'}`}</span>
        <span className="sep" />
        <span className="s">
          {[
            tt.gain ? (
              <span key="g">
                est. <b>{`+${fmt(tt.gain)}`}</b> units a month to GNC brands{' '}
                <span className="as">{`at a ${Math.round((model?.thresholds.capture ?? 0.2) * 100)}% switch rate`}</span>
              </span>
            ) : null,
            tt.saved ? (
              <span key="s">
                {' · '}
                <b>{fmt(tt.saved)}</b> units kept from expiring unsold
              </span>
            ) : null,
            tt.dev ? (
              <span key="d">
                {' · '}
                <b>{tt.dev}</b> for development
              </span>
            ) : null,
          ]}
          {!tt.gain && !tt.saved && !tt.dev ? 'Saved' : null}
        </span>
        <span className="sep" />
        <button type="button" className="undo" disabled={!lastItem} onClick={() => lastItem && void d.undo(lastItem)}>
          Undo last
        </button>
        <button type="button" className="go" onClick={() => go('#/handoff')}>
          Review hand-off
        </button>
      </div>

      {why && popOn ? (
        <div
          className="pop"
          style={{ display: 'block', left: popOn.x, top: popOn.y }}
          role="dialog"
          aria-label={why.title}
        >
          <h4>{why.title}</h4>
          <p>{why.what}</p>
          <div className="base">{why.base}</div>
          {ev && !pr ? <pre>{why.sql}</pre> : null}
          <div className="foot">
            {ev && !pr ? <span className="src">{why.source}</span> : <span />}
            {why.question ? (
              <button
                type="button"
                className="btn genie sm"
                disabled={genie.streaming}
                onClick={() => {
                  const q = why.question as string;
                  const cat = popOn.cat;
                  setPop(null);
                  if (cat && roomSlug !== cat.slug) {
                    genie.reset(cat.name);
                    go(`#/room/${cat.slug}`);
                    window.setTimeout(() => genie.ask(q, { scope: cat.name }), 60);
                  } else genie.ask(q, { scope: cat?.name ?? genie.scope });
                }}
              >
                Ask Genie why
              </button>
            ) : null}
          </div>
        </div>
      ) : null}

      {rejOn ? (
        <div className="menu" style={{ display: 'block', left: rejOn.x, top: rejOn.y }} role="menu">
          <div className="mh">Why is it not a fair alternative?</div>
          {REJECT_REASONS.map((r) => (
            <button
              key={r}
              type="button"
              role="menuitem"
              onClick={() => {
                const it = rejOn.item;
                setRej(null);
                void d.decide(it, { kind: 'swap', value: 'reject', reason: r });
                toast('Rejected. Product development will see it with your reason.');
              }}
            >
              {r}
            </button>
          ))}
        </div>
      ) : null}
      {toastMsg ? (
        <div className="toast" style={{ display: 'block' }} role="status">
          {toastMsg.text}
        </div>
      ) : null}
    </div>
  );
}
