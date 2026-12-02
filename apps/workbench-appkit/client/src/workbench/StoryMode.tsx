import { useEffect, useMemo, useState } from 'react';
import { storySlides, type Slide } from './storySlides';
import type { Model } from './types';

interface Props {
  model: Model;
  onClose: () => void;
}

const REVEAL_STEP_MS = 120;

export function StoryMode({ model, onClose }: Props) {
  const slides = useMemo(() => storySlides(model), [model]);
  const [idx, setIdx] = useState(0);
  const last = idx >= slides.length - 1;
  const slide = slides[Math.min(idx, slides.length - 1)];

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.key === 'ArrowRight' || e.key === ' ') {
        e.preventDefault();
        if (last) onClose();
        else setIdx((i) => i + 1);
      } else if (e.key === 'ArrowLeft') {
        setIdx((i) => Math.max(0, i - 1));
      } else if (e.key === 'Escape') {
        onClose();
      }
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [last, onClose]);

  return (
    <div className="story on" role="dialog" aria-modal="true" aria-label="Story mode">
      <div className="st-top">
        <b style={{ color: '#fff' }}>GNC</b> · Assortment Workbench
        <div className="dots" style={{ marginLeft: 16 }}>
          {slides.map((sl, i) => (
            <i key={sl.eyebrow} className={i <= idx ? 'on' : undefined} />
          ))}
        </div>
        <span className="sp" />
        <button type="button" className="btn" onClick={onClose}>
          Skip to the app
        </button>
      </div>
      <SlideBody key={idx} slide={slide} />
      <div className="st-foot">
        <span className="note">{slide.note}</span>
        <div style={{ display: 'flex', gap: 10 }}>
          {idx > 0 ? (
            <button type="button" className="btn" onClick={() => setIdx((i) => i - 1)}>
              ← Back
            </button>
          ) : null}
          <button type="button" className="btn primary" onClick={() => (last ? onClose() : setIdx((i) => i + 1))}>
            {last ? 'Open the workbench →' : 'Next →'}
          </button>
        </div>
      </div>
    </div>
  );
}

/** One slide. Remounted per slide (keyed), so the staggered reveal runs again. */
function SlideBody({ slide }: { slide: Slide }) {
  const [shown, setShown] = useState(false);

  useEffect(() => {
    const t = window.setTimeout(() => setShown(true), 60);
    return () => window.clearTimeout(t);
  }, []);

  // Each block fades in a little after the one before it.
  const reveal = (base: string, step: number) => ({
    className: `${base ? `${base} ` : ''}reveal${shown ? ' in' : ''}`,
    style: { transitionDelay: `${step * REVEAL_STEP_MS}ms` },
  });

  return (
    <div className="st-body">
      <div>
        <div {...reveal('eyebrow', 0)}>{slide.eyebrow}</div>
        <h1 {...reveal('', 1)}>{slide.title}</h1>
        <p {...reveal('lede', 2)}>{slide.lede}</p>
        {slide.stats.length > 0 ? (
          <div {...reveal('bigstat', 3)}>
            {slide.stats.map(([value, label]) => (
              <div key={label}>
                <div className="v">{value}</div>
                <div className="l">{label}</div>
              </div>
            ))}
          </div>
        ) : null}
      </div>
      <div {...reveal('vis', 4)}>
        <div className="vt">{slide.visTitle}</div>
        {slide.vis}
      </div>
    </div>
  );
}
