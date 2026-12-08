import { describe, expect, it } from 'vitest';
import { nearZone, scaleFor, GROWTH_CLAMP } from './BubbleChart';
import { buildModel } from './data';
import { fixtureRaw } from './fixtures';
import { lotLabel, pct, priceWord, sgn } from './format';
import { totals } from './Handoff';
import type { LotItem, SwapItem } from './types';

const T = { growthMin: 10, shareMax: 25 };

describe('chart scale', () => {
  it('extends left of zero for negative growth and keeps zero on a tick', () => {
    const sc = scaleFor(
      [
        { growth: -21, share: 64 },
        { growth: 18, share: 1 },
      ],
      T
    );
    expect(sc.xMin).toBeLessThan(-21);
    expect(sc.xTicks).toContain(0);
    expect(sc.X(-21)).toBeGreaterThan(sc.X(sc.xMin) - 1e-9);
  });
  it('clamps a +15,926% outlier so other categories stay readable', () => {
    const sc = scaleFor(
      [
        { growth: 15926, share: 3 },
        { growth: 12, share: 20 },
      ],
      T
    );
    expect(sc.xMax).toBe(GROWTH_CLAMP);
    expect(sc.X(15926)).toBe(sc.X(GROWTH_CLAMP));
    expect(sc.xTicks[sc.xTicks.length - 1]).toBe(GROWTH_CLAMP);
    expect(sc.X(12)).toBeGreaterThan(sc.X(0));
  });
  it('zooms the share axis to the data but never past 100%', () => {
    expect(scaleFor([{ growth: 5, share: 12 }], T).yMax).toBeLessThan(100);
    expect(scaleFor([{ growth: 5, share: 99 }], T).yMax).toBe(100);
  });
});

describe('chart zoom', () => {
  it('starts the axis below the slowest category shown, so close ones separate', () => {
    const near = [
      { growth: 10.5, share: 22 },
      { growth: 17.5, share: 17 },
      { growth: 18.9, share: 17.5 },
      { growth: 13.8, share: 18 },
    ];
    const z = scaleFor(near, T, true);
    const full = scaleFor([...near, { growth: 78, share: 30 }, { growth: 9, share: 88 }], T);
    expect(z.xMin).toBeGreaterThan(0);
    expect(z.X(17.5) - z.X(13.8)).toBeGreaterThan(2 * (full.X(17.5) - full.X(13.8)));
  });
  it('keeps neighbours inside the padded zone box and drops far categories', () => {
    const cats = [
      { growth: 10.5, share: 22 },
      { growth: 18.9, share: 17.5 },
      { growth: 10.5, share: 25.5 },
      { growth: 78, share: 30 },
    ];
    const z = nearZone(cats, T);
    expect(z).toContainEqual({ growth: 10.5, share: 25.5 });
    expect(z).not.toContainEqual({ growth: 78, share: 30 });
  });
});

describe('formatting', () => {
  it('never shows 0% for a small positive share', () => {
    expect(pct(0.6)).toBe('<1%');
    expect(pct(0)).toBe('0%');
  });
  it('uses a real minus sign', () => {
    expect(sgn(-21.4)).toBe('−21%');
    expect(sgn(17.5)).toBe('+18%');
  });
  it('words price against others from the index', () => {
    expect(priceWord({ index: 91 } as never)).toBe('9% lower');
    expect(priceWord({ index: 101 } as never)).toBe('about the same');
    expect(priceWord({ index: 131 } as never)).toBe('31% higher');
    expect(priceWord({ index: null } as never)).toBe('not enough data');
  });
});

describe('model from the ugly fixture', () => {
  const m = buildModel(fixtureRaw());
  it('keeps a lot with no lot number and labels its transfer', () => {
    const lot = m.items.find((i) => i.key === 'lot:fx-l1') as LotItem;
    expect(lot.lotNumber).toBeNull();
    expect(lotLabel(lot)).toBe('Transfer to DC-East');
  });
  it('never offers a transfer for a lot with no target', () => {
    const lot = m.items.find((i) => i.key === 'lot:fx-l2') as LotItem;
    expect(lot.action).toBe('Mark down');
    expect(lotLabel(lot)).toBe('Mark down 30%');
    expect(lot.daysHere).toBeNull();
  });
  it('hides a thin category price and keeps the reason', () => {
    const c = m.categories.find((x) => x.name === 'Beverages and Electrolytes');
    expect(c?.price?.ok).toBe(false);
    expect(c?.price?.reason).toMatch(/under the 30% minimum/);
  });
  it('keeps a pair with no margin as null, not zero', () => {
    const sw = m.items.find((i) => i.key === 'swap:fx-tp1') as SwapItem;
    expect(sw.marginPts).toBeNull();
    expect(sw.pairPrice?.own).toBeCloseTo(0.43);
  });
  it('drops a leading brand from the product name', () => {
    const sw = m.items.find((i) => i.key === 'swap:fx-tp2') as SwapItem;
    expect(sw.tpName.startsWith('PureForm')).toBe(false);
  });
  it('counts tray totals only for actions, not for Not now or Keep as is', () => {
    const t = totals(m.items, {
      'swap:fx-tp2': { value: 'approve', who: 'x', at: '' },
      'gap:fx-tp3': { value: 'pass', who: 'x', at: '' },
      'lot:fx-l2': { value: 'Mark down', who: 'x', at: '' },
    });
    expect(t).toEqual({ gain: 160, saved: 640, dev: 0, n: 2 });
  });
});

describe('compact Genie answers', () => {
  it('removes markdown tables, ids, bold and dashes', async () => {
    const { stripTables } = await import('../workbench/genieText');
    const text = [
      'Verdict: **Yes**, pair ID 178ccca092637134c4b3625cb6564a12 is a fair swap — on fit.',
      '',
      '| Product | Units |',
      '|---|---:|',
      '| TrueFuel | 39,499 |',
      '',
      'The GNC sticks cost more per 100 g.',
    ].join('\n');
    const out = stripTables(text);
    expect(out).not.toMatch(/\|/);
    expect(out).not.toMatch(/178ccca/);
    expect(out).not.toMatch(/\*\*/);
    expect(out).toContain('The GNC sticks cost more per 100 g.');
  });
});

describe('ranking fields', () => {
  it('formats money and share change', async () => {
    const { money, sharePts } = await import('./format');
    expect(money(4_084_351)).toBe('$4.1M');
    expect(money(860_400)).toBe('$860K');
    expect(sharePts(0.2)).toBe('share flat');
    expect(sharePts(2.34)).toBe('share +2.3 pts');
  });
  it('zooms to flagged zone and picks when the ranking provides them', () => {
    const cats = [
      { growth: 79, share: 30, inZone: false, focus: true },
      { growth: 14, share: 18, inZone: true, focus: true },
      { growth: 9, share: 88, inZone: false, focus: false },
    ];
    const near = nearZone(cats, T);
    expect(near).toContain(cats[0]);
    expect(near).toContain(cats[1]);
  });
});
