#!/usr/bin/env python3
"""Run the real category-ranking SQL (wb_rank_scored in sql/core/70_workbench_price.sql) against fixed data shapes.

The view reads only wb_rank_input and wb_rank_cfg, so this script swaps both for inline VALUES and runs the same SQL
text on a warehouse. Nothing is written to any table. Each shape is checked, printed, and saved as a UI fixture
(client/src/v2/shapes.gen.json, loaded by ?fixture=shape-<name>) so the screens can be checked on the same results.

usage: python3 scripts/test_rank.py <profile> <warehouse_id> [shape ...]
"""
import json
import os
import re
import sys

from databricks.sdk import WorkspaceClient
from databricks.sdk.service.sql import StatementState

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SQL = open(os.path.join(ROOT, 'sql/core/70_workbench_price.sql')).read()
BODY = re.search(r'CREATE OR REPLACE VIEW \{\{catalog\}\}\.\{\{schema\}\}\.wb_rank_scored AS\n(.*?);\n', SQL, re.S).group(1)

CFG = dict(zone_mode='relative', top_n=3, share_gain_pts=2.0, share_gain_weight=0.5, min_prior_usd=50000.0,
           fixed_growth_min_pct=10.0, fixed_share_max_pct=25.0, chart_categories=10)


def cat(name, prior, growth, share, share_prior=None, price=30.0):
    """One category: prior-year net sales, growth %, GNC share % this year and last year."""
    sp = share if share_prior is None else share_prior
    net = prior * (1 + growth / 100)
    own, ownp = net * share / 100, prior * sp / 100
    oth, othp = net - own, prior - ownp
    return dict(category_name=name, net52=net, net_prior=prior, growth_pct=growth, our_share_pct=share,
                share_change_pts=share - sp, other_net52_usd=oth, other_prior_usd=othp,
                other_units52=oth / price, other_units_prior=othp / price,
                growth_ok=prior > 0, split_ok=ownp >= 50000 and othp >= 50000)


MIRRORISH = [
    cat('Protein Powder', 14.8e6, 14.0, 18.0, 17.8), cat('Pre Workout / Nitric Oxide', 13.4e6, 10.8, 27.2, 27.1),
    cat('Satiety & GLP-1 Companions', 7.4e6, 79.0, 30.5, 30.5), cat('Creatine', 8.1e6, 13.7, 55.2, 54.6),
    cat('Multivitamins', 7.3e6, 9.3, 88.4, 88.6), cat('Gainer Powder', 7.1e6, 9.1, 64.6, 64.6),
    cat('Mens Health', 6.8e6, 10.7, 22.1, 22.6), cat('Beverages & Electrolytes', 5.9e6, 17.8, 17.5, 18.1),
    cat('Protein Bars & Shakes', 5.7e6, 19.2, 17.5, 18.8), cat('Fibre & Digestive', 4.8e6, 35.8, 46.2, 46.9),
]
SHAPES = {
    'mirror': MIRRORISH,
    # Dev-like: a tiny category with a huge growth rate (below the prior-year base), real growth mostly single digits.
    'dev-outlier': [
        cat('Protein Powder', 52e6, 4.1, 38.0, 38.5), cat('Multivitamins', 31e6, 1.2, 61.0, 60.2),
        cat('Beverages & Electrolytes', 18e6, 12.5, 11.0, 12.0), cat('Creatine', 16e6, 21.7, 17.9, 17.1),
        cat('Omegas', 9e6, -2.1, 72.0, 71.0), cat('Bars', 8e6, 7.9, 14.8, 15.6),
        cat('Fat / Calorie Burners', 7e6, -6.5, 33.0, 34.0), cat('Beauty Supplements', 4e6, 15.3, 9.4, 9.0),
        cat('Accessories', 3e6, 6.0, 31.0, 31.0), cat('Carb and Fat Blocker', 20000, 15926.0, 5.0, 5.0),
    ],
    'all-shrinking': [cat(f'Category {c}', p, g, s) for c, p, g, s in
                      [('A', 9e6, -4, 20), ('B', 8e6, -9, 35), ('C', 6e6, -1, 15), ('D', 5e6, -12, 60), ('E', 4e6, -3, 28)]],
    'two-categories': [cat('Protein Powder', 10e6, 12, 20), cat('Multivitamins', 6e6, 4, 70)],
    # Fixed thresholds wide open: every category is in the zone.
    'everything-in-zone': [cat(f'Category {c}', p, g, s) for c, p, g, s in
                           [('A', 9e6, 14, 20), ('B', 7e6, 22, 12), ('C', 6e6, 18, 9), ('D', 5e6, 30, 15), ('E', 3e6, 12, 21)]],
    # Fast growth only where GNC share is high: nothing is growing faster than typical with a below-typical share.
    'nothing-in-zone': [cat(f'Category {c}', p, g, s) for c, p, g, s in
                        [('A', 9e6, 30, 70), ('B', 8e6, 25, 65), ('C', 7e6, 2, 15), ('D', 6e6, 1, 10), ('E', 5e6, 3, 20)]],
    # Two categories with the same other-brand gain, one sitting exactly on the median growth.
    'near-tie': [cat('Alpha Category', 5e6, 20, 20), cat('Beta Category', 5e6, 20, 20), cat('Gamma Category', 8e6, 10, 30),
                 cat('Delta Category', 6e6, 15, 25), cat('Epsilon Category', 4e6, 5, 50)],
    # The biggest other-brand gain, but GNC is already gaining share fast there.
    'gaining-share': [cat('Fast Gainer', 10e6, 40, 30, 22), cat('Steady One', 9e6, 20, 15, 15), cat('Small Gap', 4e6, 25, 10, 10),
                      cat('High Share', 8e6, 5, 70, 70), cat('Mid One', 6e6, 12, 35, 35)],
}
CFG_BY_SHAPE = {'everything-in-zone': dict(zone_mode='fixed', fixed_growth_min_pct=0.0, fixed_share_max_pct=100.0)}


def lit(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(float(v))
    return "'" + str(v).replace("'", "''") + "'"


def query_for(rows, cfg):
    rows = sorted(rows, key=lambda r: -r['net52'])
    for i, r in enumerate(rows, 1):
        r.update(net_rank=i, other_units_per_month_at_stake=0, swaps_n=1, gaps_n=1, lots_n=1)
    cols = list(rows[0].keys())
    vals = ',\n'.join('(' + ', '.join(lit(r[c]) for c in cols) + ')' for r in rows)
    inp = f'(SELECT * FROM VALUES {vals} AS t({", ".join(cols)}))'
    c = {**CFG, **cfg}
    cfg_sql = '(SELECT ' + ', '.join(f'{lit(v)} AS {k}' if k not in ('top_n', 'chart_categories') else f'{int(v)} AS {k}'
                                     for k, v in c.items()) + ')'
    body = BODY.replace('{{catalog}}.{{schema}}.wb_rank_input', inp).replace('{{catalog}}.{{schema}}.wb_rank_cfg', cfg_sql)
    return body + '\nORDER BY rank_value NULLS LAST, category_name', rows


def run(w, wh, sql):
    r = w.statement_execution.execute_statement(statement=sql, warehouse_id=wh, wait_timeout='50s')
    while r.status.state in (StatementState.PENDING, StatementState.RUNNING):
        r = w.statement_execution.get_statement(r.statement_id)
    if r.status.state != StatementState.SUCCEEDED:
        raise SystemExit(r.status.error.message if r.status.error else str(r.status))
    cols = [c.name for c in r.manifest.schema.columns]
    return [dict(zip(cols, row)) for row in (r.result.data_array or [])]


def b(v):
    return v in (True, 'true')


def check(name, out):
    """The rules every shape must satisfy. Returns a list of failures."""
    bad = []
    picks = sorted((r for r in out if r['pick_rank'] is not None), key=lambda r: int(r['pick_rank']))
    if [int(r['pick_rank']) for r in picks] != list(range(1, len(picks) + 1)):
        bad.append('picks are not 1..n')
    ranks = [int(r['rank_value']) for r in out if r['rank_value'] is not None]
    if len(ranks) != len(set(ranks)):
        bad.append('rank ties')
    for r in out:
        if r['rank_value'] is not None and not b(r['eligible']):
            bad.append(f"{r['category_name']} ranked below base")
        if b(r['focus']) and not b(r['on_chart']):
            bad.append(f"{r['category_name']} picked but not on chart")
    if name == 'dev-outlier' and any(r['category_name'] == 'Carb and Fat Blocker' and r['rank_value'] is not None for r in out):
        bad.append('tiny outlier ranked')
    if name == 'all-shrinking' and any(b(r['in_zone']) for r in out):
        bad.append('a shrinking category is in the zone')
    if name == 'everything-in-zone' and not all(b(r['in_zone']) for r in out if b(r['eligible'])):
        bad.append('not every category in the zone')
    if name == 'nothing-in-zone' and any(b(r['in_zone']) for r in out):
        bad.append('zone not empty')
    if name == 'near-tie' and picks and picks[0]['category_name'] != 'Alpha Category':
        bad.append('tie not broken by name')
    if name == 'gaining-share' and picks and picks[0]['category_name'] == 'Fast Gainer':
        bad.append('share gainer not down-weighted')
    return bad


def ui_fixture(rows, out):
    """Rows in the snapshot shapes the app reads (wb_category, wb_category_rank, a home brief built the same way)."""
    by = {r['category_name']: r for r in out}
    cats = [dict(category_name=r['category_name'], net52=r['net52'], net_prior=r['net_prior'], growth_pct=r['growth_pct'],
                 our_share_pct=r['our_share_pct'], our_growth_pct=r['growth_pct'], other_growth_pct=r['growth_pct'],
                 growth_ok=r['growth_ok'], split_ok=r['split_ok'], opportunity=b(by[r['category_name']]['in_zone']),
                 net_rank=r['net_rank'], share_change_pts=r['share_change_pts']) for r in rows]
    rank = [{k: (float(v) if isinstance(v, str) and re.fullmatch(r'-?[\d.]+(E-?\d+)?', v) else
                 (v == 'true' if v in ('true', 'false') else v)) for k, v in r.items()} for r in out]
    top = next((r for r in out if r['pick_rank'] == '1'), None)
    if top:
        g = float(by[top['category_name']]['other_gain_usd'])
        gtxt = f'${g / 1e6:.1f}M' if abs(g) >= 1e6 else f'${round(g / 1e3)}K'
        segs = [{'t': 'text', 'why': '', 'v': 'Fixture brief. The most growth going to other brands is in '},
                {'t': 'go', 'why': top['category_name'], 'v': top['category_name']},
                {'t': 'text', 'why': '', 'v': ': other brands added '},
                {'t': 'claim', 'why': f"gain@{top['category_name']}", 'v': f'{gtxt} in sales'},
                {'t': 'text', 'why': '', 'v': '.'}]
        brief = [{'scope_key': 'home', 'do_first_text': f"Start with {top['category_name']}.", 'segments_json': json.dumps(segs),
                  'suggested_json': '[]'}]
    else:
        brief = [{'scope_key': 'home', 'do_first_text': 'Nothing to rank: no category added sales for other brands this year.',
                  'segments_json': json.dumps([{'t': 'text', 'why': '', 'v': 'Other-brand sales did not grow in any category with enough history. '}]),
                  'suggested_json': '[]'}]
    return dict(wb_category=cats, wb_category_rank=rank, wb_brief=brief)


def main():
    profile, wh, *names = sys.argv[1:]
    w = WorkspaceClient(profile=profile)
    fixtures, failed = {}, 0
    for name in names or SHAPES:
        sql, rows = query_for([dict(r) for r in SHAPES[name]], CFG_BY_SHAPE.get(name, {}))
        out = run(w, wh, sql)
        bad = check(name, out)
        failed += bool(bad)
        print(f'\n== {name}: {"PASS" if not bad else "FAIL " + "; ".join(bad)}')
        print(f"   zone: {out[0]['zone_mode']} growth > {float(out[0]['zone_growth_min_pct'] or 0):.1f}%, share < {float(out[0]['zone_share_max_pct'] or 0):.1f}%, "
              f"{out[0]['n_zone']} in zone of {out[0]['n_eligible']} eligible")
        for r in out:
            gain = r['other_gain_usd']
            print(f"   {r['category_name'][:28]:28} rank {r['rank_value'] or '-':>3} pick {r['pick_rank'] or '-':>2} "
                  f"zone {'Y' if b(r['in_zone']) else '.'} elig {'Y' if b(r['eligible']) else '.'} gain {float(gain) / 1e6 if gain else 0:7.2f}M "
                  f"share {float(r['share_change_pts'] or 0):+.1f}{' GAINING' if b(r['gaining_share']) else ''}{' OUTSIDE' if b(r['pick_outside_zone']) else ''}")
        fixtures[name] = ui_fixture(rows, out)
    path = os.path.join(ROOT, 'apps/workbench-appkit/client/src/v2/shapes.gen.json')
    json.dump(fixtures, open(path, 'w'), indent=1)
    print(f'\nwrote {path}; {failed} shape(s) failed')
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main()
