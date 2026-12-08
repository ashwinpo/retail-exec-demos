# Workbench v2 groundwork

The input for planning v2 of the Assortment Workbench. Part 1 lists what went wrong in v1 and the rules and checks that prevent it happening again. Part 2 is a UI audit of the v1 app, with a proposed v2 flow.

Sources: git history of this repo, the dev port guide, the resume notes (`apps/workbench-appkit/RESUME.md`), Genie Code's fixes from customer dev, and a local run against the mirror on 2 December (screens captured at 1600x900). Customer figures are deliberately left out of this file.

---

## Part 1. v1 bug retrospective

### 1.1 Bug log

Layer key: DATA (assumption about the source), SQL, UNIT, UI, COPY, DEPLOY, PERM (permissions), GENIE.

| # | Symptom | Root cause | Layer | How found | Rule that would have prevented it |
|---|---|---|---|---|---|
| B01 | Lot "days to sell here" was about 7x too low (one lot showed weeks where Genie said more than a year) | `pace` is units per week; the app divided by it as units per day | UNIT | Genie disagreed with the app in a drawer test | R1: every rate column carries its unit in the name (`units_per_wk`, `units_per_day`). Never a bare `pace` |
| B02 | The mirror and dev Genie configs contradicted each other on the pace unit | Instructions were written per target by hand | GENIE | Same test | R1 + R9: one source for column semantics (the UC column comment), with Genie text generated from it |
| B03 | A tiny category showed GNC growth of several thousand percent, which broke the "who is capturing it" chart | Growth over a near-zero prior-year base | SQL | Real dev data on first browser check | R2: a minimum base before any ratio (`split_min_prior`, `growth_ok`). Ratios over small bases are NULL, not huge |
| B04 | Negative own-brand growth drew bars over the category names | The dumbbell axis started at 0 | UI | Dev data (mirror growth was all positive) | R3: every chart is tested with negative, zero, NULL and extreme values before it ships |
| B05 | Headline read "+91% carb and fat blocker growth" | Copy picked the fastest category from all categories, not from the plotted set; there was no outlier guard | COPY/SQL | Dev check | R4: copy and charts read the same chart set (`net_rank <= chart_categories`) |
| B06 | Margin index went negative and made no sense | Negative unit margin in the source (returns, cost errors) | DATA | Dev check | R2: guard before indexing; show n/a with a reason |
| B07 | Many match reasons began with "Check:" (more than a third in dev at first) | Product form rule didn't know GNC size units (CP, TB, SG, PK, ML, FZ, EA) | DATA/SQL | Reviewing the reason text | R5: profile the real distinct values of every coded column (size_unit, flags) before writing CASE rules; ELSE 'Other' must be counted |
| B08 | Single cans, bars and snacks sold as 1 CT were classed as Capsule | The size-unit fallback ran before category defaults | SQL | Genie Code, in dev (05d6271) | R5 + an assertion: forms that contradict the category (Capsule in Beverages, Bars or Snacks) return 0 rows |
| B09 | The form rule had drifted between `wb_form` (65) and `67_cancel_mix_dev.sql` | The same CASE was copied into two files | SQL | Code review | R6: one definition per rule. A shared view or SQL function, never pasted twice |
| B10 | The swap screen's cancellation mix was empty for many products in dev | Subscription products often sell online only, so they were missing from the active-product views | DATA | Join-rate check | R7: measure join rates on every cross-domain join, and stop below a threshold |
| B11 | Cancel mix keys built from a handful of rows | No minimum count per key | SQL | Review | R2: `key_n >= 30` |
| B12 | The cancellation themes mixed a real change with a change in how reasons were recorded (May 2026) | Reason capture changed mid-series | DATA | Exploration | R8: look for structural breaks before trending; ledger entry |
| B13 | Some app views failed on non-merchandise rows | The category path split assumed every row had a full path | DATA/SQL | Genie Code, first dev run | R5: catch-all and non-merchandise rows are filtered or handled explicitly |
| B14 | `NOT IN` with a NULL in the subquery would return no rows | SQL NULL semantics | SQL | Review | R10: use `NOT EXISTS` only (lint rule) |
| B15 | The trend chart had gaps or shifted months | No month spine; months with no sales vanished | SQL | Review | R3: time series are built on a 12-month spine |
| B16 | The workbench took 20 to 95 s to load; the KPI query alone took up to 95 s | Eight live view queries over large fact tables on page load | SQL/DEPLOY | Users | R11: every query the app reads is a snapshot table; views exist only to build snapshots |
| B17 | The swap caption hard-coded the mirror judge threshold; dev uses a different one | A literal in copy | COPY | Dev check | R4: no data-dependent literals in UI copy; read from config |
| B18 | The header and footer said "Synthetic data" in dev | Label hard-coded | COPY/DEPLOY | Review | Done: `WB_DATA_LABEL`. Rule: target-specific values live in `app.yaml` env only |
| B19 | The app crashed with permission denied on the Lakebase schemas `app` and `appkit` | A local dev run created the schemas as the developer user before the app SP existed | PERM | Deploy logs | R12: deploy the app first and let its SP create its own schemas; never run locally against a fresh target first |
| B20 | `apps stop` then `start` left no active deployment | Restarting clears the deployment | DEPLOY | Mirror | R12: redeploy, don't stop and start |
| B21 | The dev app loaded with no data | App SP lacked `USE CATALOG` on dev; an admin was needed | PERM | Dev browser check | R12: the grant checklist (USE CATALOG, USE SCHEMA, SELECT, Genie space, warehouse CAN USE, Lakebase role) is verified with the SP's identity before the demo |
| B22 | The app could not build in dev | The dev workspace has no npm registry | DEPLOY | Genie Code npm check | Done: prebuilt standalone bundle. Rule: assume no package install in customer workspaces |
| B23 | Bundling broke: a native module (`@ast-grep`), OpenTelemetry init order, duplicate `__filename` | Single-file bundling of a framework | DEPLOY | Mirror test | Done: esbuild with alias stub and banner. Rule: the bundle is smoke-tested in the mirror with no `package.json` before every dev handoff |
| B24 | Genie Code hot-patched the minified built JS in dev to fix the chart | Rebuilding needs npm, so the only fast fix was editing `dist/` | DEPLOY | Its own report | R13: the dev folder is a build artifact. Fixes go to source here, then rebuild and pull. Genie Code edits SQL only |
| B25 | Dev edits sat uncommitted in the dev Git folder (no Git credential) | No credential for the workspace Git folder | DEPLOY | Diff request | R13: deploy from a copied folder; dev changes come back as pasted diffs on every round |
| B26 | CTAS with typed column comments failed | Syntax not supported in that form | SQL | Mirror run | R10: comment columns with `ALTER TABLE ... ALTER COLUMN ... COMMENT` after CTAS |
| B27 | Leader lines blocked bubble hover | The SVG lines sat above the circles | UI | Browser test | R3: interaction tests (hover and click every mark) in the browser check |
| B28 | A wrapping fragment broke the queue grid | An extra grid child | UI | Browser test | Covered by screen review |
| B29 | Transfer could be chosen with no target centre | The Zod schema allowed it | UI/SQL | Review | Done: refined schema. Rule: every action's required fields are enforced server-side |
| B30 | Lots marked "suggested: Transfer" while the same screen said no centre sells it before expiry (mirror, now) | `v_lot_action` suggests Transfer when another centre has lower cover; it doesn't check that the target sells the lot before expiry. The detail view uses the pace rule | SQL | This audit | R6: one rule, one place. Transfer only when target_days < days_to_expiry |
| B31 | Selling pace shows 0 and 1 units per day | Rounded to integers | UI/UNIT | This audit | R1: show small rates per week, or with one decimal |
| B32 | Lots with no lot number show "Lot ·" | Nullable `lot_number` | UI | This audit | R3: empty-value rendering for every field |
| B33 | "Our alternative 0%" share on swap cards for small products | Rounding to whole percent | UI | Resume notes, still open | R3: show "<1%" below 0.5 |
| B34 | Gap bands were labelled per serving but are per unit | Copy didn't match the SQL | COPY | Review, still open | R1 + R4 |
| B35 | Genie opens some answers with a clarifying question | Space instructions not followed for open questions | GENIE | Drawer tests | R9: example SQL for every starter question; benchmark the starters before each demo |
| B36 | Genie returned 387% for a 3.87% share once | A share stored 0 to 100 and multiplied again | UNIT/GENIE | Drawer test | R1: shares are stored 0 to 1 or named `_pct`, and the comment says which |
| B37 | Mirror DDL re-run (65, 68) still pending, so the mirror view holds the old lot days | The auto-mode classifier denied the DDL; not re-run | DEPLOY | Resume notes | R14: after a SQL change, the snapshot rebuild is part of the same change, and a check confirms it ran |
| B38 | Synthetic mirror hid most of the above: all-positive growth, clean flags, full lot ids | The synthetic generator was built to tell the story | DATA | Pattern across B03 to B13 | R15: the mirror gets a dev-shaped edge-case fixture (negative growth, tiny bases, NULL flags, odd units, missing lot ids, online-only products) |

### 1.2 Prevention rules

1. **R1 Units in names.** Every rate, share and price column names its unit (`units_per_wk`, `share_pct` meaning 0 to 100, `price_per_unit`). The UC comment repeats it. UI labels show the unit.
2. **R2 Minimum bases.** No ratio, growth, index or mix without a minimum denominator from `workbench_config`. Below the base the value is NULL, and the UI says why.
3. **R3 Edge-value rendering.** Every chart and field is checked with negative, zero, NULL, tiny (<1%), extreme (>100%) and missing-id values. Time series use a spine.
4. **R4 One chart set, no literals.** Copy, headline and charts read the same filtered set and the same config values. No numbers typed into copy.
5. **R5 Profile before you code.** Before any CASE rule over a coded column, list its distinct values with counts in the target. Count the ELSE bucket, and alert if it grows.
6. **R6 One rule, one place.** Form, need, price band, lot action: each defined once (a view or SQL UDF) and read everywhere, including Genie example SQL.
7. **R7 Join rates.** Every cross-domain join reports its match rate. Below the agreed threshold, stop and ask.
8. **R8 Structural breaks.** Check for reloads, capture changes and test rows before trending. Each one gets a ledger entry.
9. **R9 Genie is tested like code.** Space instructions come from column comments. Every starter has example SQL and a benchmark answer, re-run before each demo.
10. **R10 SQL hygiene.** `NOT EXISTS` instead of `NOT IN`. Comments added after CTAS. No `SELECT *` in snapshots.
11. **R11 Snapshot only.** The app reads only `*_snap` tables. A snapshot build runs after every SQL change.
12. **R12 Identity first.** Deploy the app before any local run on a new target. Verify grants as the app SP. Redeploy, never stop and start.
13. **R13 Source of truth.** Customer dev holds a copied build folder. Code fixes happen in source here. Genie Code changes SQL only, and returns diffs each round.
14. **R14 Done means rebuilt.** A SQL change is done only when the snapshots are rebuilt and the assertions below pass in that target.
15. **R15 Edge-case fixture.** The mirror carries a small, deliberate set of ugly rows that look like dev.

### 1.3 Pre-deploy checklist (each target)

1. `git status` clean in source. The commit hash is written into `app.yaml` env as `WB_BUILD`.
2. Profile pass (R5) on any new or changed coded column. Results go into the ledger.
3. Run 65, then 66 (incremental), then 67 (dev only), then 68.
4. Run the assertions (1.4). All must return 0 rows. If any don't, stop.
5. Rebuild the standalone bundle and smoke-test it in the mirror with no `package.json`.
6. Copy the bundle to the deploy folder (not the Git folder) and run `apps deploy`. No `--force`.
7. Grants verified as the SP: catalog, schema, snapshot SELECT, warehouse, Genie space, Lakebase schemas.
8. Browser check at 1600x900:
   - every screen;
   - hover and click every chart mark;
   - one decision saved, then visible in Activity, then deleted;
   - one Genie starter per context, timed.
9. Genie benchmarks: every starter answered without a clarifying question, figures match the app.
10. Data label, as-of date and build hash are correct in the header.

### 1.4 Data-quality assertions (each must return 0 rows before the snapshot build)

Written against the `wb_*` views. Thresholds come from `workbench_config`.

| ID | Assertion (rows returned are failures) |
|---|---|
| A01 | Categories in the chart set with `growth_ok = false` or `split_ok = false` that still have a non-NULL plotted growth |
| A02 | Any plotted growth or share outside -100 to +1000 percent, or any share outside 0 to 100 |
| A03 | Swap pairs where both sides are GNC-owned, or where the two product ids are the same, or where the names are identical |
| A04 | Swap pairs where the forms differ but the verdict is Strong (strong needs the same form) |
| A05 | Products whose form contradicts the category default: Capsule or Tablet in Beverages, Bars or Snacks; Liquid with a weight unit |
| A06 | The `form = 'Other'` share of active products above the configured ceiling (one row when breached) |
| A07 | Distinct `size_unit` values in active products that the form rule doesn't name (an unseen code) |
| A08 | Cancel mix keys whose shares don't sum to 100 ± 0.5, or with fewer than the minimum cancellations |
| A09 | Cancel mix join rate below the threshold (one row when breached) |
| A10 | Lots with `here_days` or `target_days` computed from a NULL or zero pace that are still shown with a day count |
| A11 | Lots suggested for Transfer where `target_days >= days_to_expiry` (the rule contradicts itself) |
| A12 | Lots with Transfer suggested and no target centre |
| A13 | Swap or gap rows with a margin index where either unit margin is negative or NULL |
| A14 | Duplicate keys in any snapshot (product_id in product-level tables, pair key in swaps, lot_id in lots) |
| A15 | Sales rows after the configured as-of date included in any 52-week window (test loads) |
| A16 | `pair_reason` rows whose input hash no longer matches the pair (stale reasons) |
| A17 | Price per unit computed over fewer than the minimum units, or a GNC vs other price index outside a sane band (for example 0.2 to 5) |
| A18 | Active deals whose end date is before their start date, or that overlap for the same product and type |
| A19 | Monthly trend rows missing from the 12-month spine for any product shown |
| A20 | Chart-set copy check: the fastest category quoted in copy is not in the chart set |

---

## Part 2. UI audit (v1, mirror, 2 December)

Screens reviewed:
- home;
- home with a category selected;
- swaps queue and detail;
- development opportunities;
- expiring lots;
- activity;
- the Genie drawer;
- dev screenshots from the earlier browser check.

### 2.1 What works
- Clear three-part home (where growth is, who is capturing it, what needs a person).
- Swap detail asks a real question ("Is X a fair alternative to Y?") and shows the evidence beside it.
- Keyboard shortcuts on decisions, and a drawer that keeps context.
- Every number names its source. That is good for the CTO and too much for the exec.

### 2.2 Where it still reads as a report
- The first screen is two charts and three counts. Nothing tells Rachel what to do first, or what it is worth.
- Every queue page opens with a large explainer card and a "decision records / who acts / what we track" card. Together they take the top 40% of the screen before the first item.
- The decision bar on swaps sits at the bottom of a long detail pane, below the fold on a laptop. The page feels like reading, not deciding.
- No sense of value. Units per month appear, but there is no money, no margin dollars and no price. Ram asked for price beside growth.

### 2.3 Prioritised fixes

**P0, must fix before the session**
1. **The decision bar is always visible.** Make it sticky at the bottom of the detail pane on swaps, gaps and lots. Today it sits below the fold, about 1,200 px down on swaps.
2. **The lot suggestion contradicts the evidence** (B30). Transfer is only suggested when the target sells before expiry. Otherwise suggest Mark down or Promote. Pace is shown per week, with one decimal (B31).
3. **Retitle the growth vs share chart** in the deck's words: Most growing categories are where GNC brands are smallest. Add a one-line reading guide.
4. **Fix the bubble cluster.** The highlighted bubbles overlap almost completely.
   - Zoom the y-axis to the data range rather than 0 to 100%.
   - Use smaller, area-true radii.
   - Label inline, without the leader-line fan.
   - If the fastest-growing category sits outside the shaded zone, say so in the headline, or the headline is false.
5. **Collapse the explainer cards.** Fold "your decision records / who acts / what we track" into one info popover. The queue headline becomes one line plus three KPIs, and the list starts above the fold.
6. **Remove internal names from exec-facing copy**: `review_pair`, `approved_swaps`, `development_shortlist`, `ai_decide · score 1.76`, `mv_sales · SQL`. Move them to an "evidence" toggle (CTO mode) that is off by default.
7. **Correct the small copy bugs**, which an exec reads as carelessness:
   - "1 other-brand products";
   - "Gainer Powder powder";
   - "1 pts ahead";
   - "Mens Health";
   - "per serving" bands that are per unit;
   - "Our alternative 0%" (show <1%);
   - "Lot ·" with no number;
   - lowercase category in KPI labels.

**P1, makes the demo land**
8. **Price beside growth.** Add a price index to the home chart, as the bubble tooltip or a third column on the dumbbell: GNC per unit vs other brands per unit, and how far below list GNC sells. On the swap card, show per-unit price ours vs theirs in place of the bare "Premium vs Mid" band.
9. **Lead with value.** Each queue card and each item shows what is at stake, in a unit the exec cares about (units per month, margin points, units at risk). Sort queues by that value, not by an arbitrary order (the lots list is currently unsorted by risk or days).
10. **Selection carries through.** Selecting a category on home filters the queue cards to that category ("4 swaps in Protein Powder"). The selected bubble gets a clear ring and the others dim. The dumbbell row is already highlighted; match it.
11. **Shorter cancel mix.** Show the top 4 themes plus "other", not 12 bars. Put the takeaway line first and explain the highlight colour, or drop it.
12. **Activity is a ledger, not a log.** Show who, what, when, with a link back to the item and an undo for the last action. Group by queue, show the count against the queue total, and say where each decision goes next.
13. **Genie drawer waits.** Show the expected wait ("usually 30 to 45 s") and the steps. Dim the page behind the drawer on narrow widths. Keep the starter chips to three per context.

**P2, polish**
14. One accent colour per queue is good. Keep red for "our brands" only, so red doesn't also mean warning (today red marks both "ours" and "out of stock").
15. Monthly units chart: label both lines at the right end with values, and use a shared y-axis floor of 0 with readable ticks.
16. Empty, loading and error states for each panel. Use skeletons, not "Loading the workbench…" for the whole page. If one query fails, the other panels still render.
17. Typography scale: the queue headline, detail question and section labels currently compete. Use one display size per screen.
18. A "Present" mode that hides evidence chips, enlarges type 10%, and pins the six-minute path.

### 2.4 Proposed v2 screen flow (six-minute path)

1. **Home: Where to act.**
   - Headline: Most growing categories are where GNC brands are smallest.
   - The bubble chart, zoomed and labelled, with a price index in the tooltip.
   - Beside it, one ranked "start here" list of three categories with growth, our share and GNC price per unit vs others.
   - The queue cards below are filtered by the selection.
   - Click a category.
2. **Category focus.** This is a drawer or panel on home, not a new page. It shows:
   - growth, ours vs others;
   - price per unit, ours vs others;
   - how far below list each side sells;
   - the count of swaps and gaps.
   - Two actions: Review swaps and See gaps.
3. **One swap.** Show the question, the side-by-side attributes, the AI reason, the per-unit price ours vs theirs, and the margin index, all above the fold. Cancellation themes are collapsed to the top 3. The sticky decision bar has Approve, Reject with a reason, and Ask Genie. Approve.
4. **One gap.**
   - The opportunity with its demand and growth.
   - Active deals from the other brands in that space: count, depth and dates.
   - The closest GNC candidates and why they don't fit.
   - Label facts where a product label exists.
   - Shortlist with a note.
5. **Decision recorded.** A toast with the record and its destination, plus Undo.
6. **Activity.** The two decisions with names, times and next owners, which proves it is a governed write-back. End there, or open Ask Genie for the analyst deep dive.

Analyst deep dive: the same screens with Evidence on. That turns on the source chips, SQL links, judge scores, full cancel mix and the Genie drawer with follow-ups.

### 2.5 Data the v2 flow needs (new snapshots)
- `wb_category_price_snap`: per category in the chart set, GNC and other price per unit (most common size unit), the index, the share sold below list, and the units behind each figure (for A17).
- `wb_pair_price_snap`: per swap pair, price per unit ours and theirs, and the units behind each.
- `wb_gap_deals_snap`: per opportunity, active and recent deals on its other-brand products (count, depth, dates).
- Optional `wb_label_facts_snap`: parsed label facts (serving size, servings, key doses) for products that have a label file, keyed by product id and checked against UPC.
