# Workbench AppKit: resume state

## Done
- SQL: sql/core/65_workbench_app.sql ran clean in the mirror (17 statements). wb_* views checked: no GNC-vs-GNC pairs, no same-name pairs, cancel mix sums to 100 per key.
- Server: server/ (analytics, genie, lakebase, server; decision tables in Lakebase schema app; routes for config, wb reads, decisions, activity). typecheck and lint pass.
- Client: client/src/ ported from flow-v11 (agent-built). typecheck, lint, build pass.
- Local run against the mirror: UI walk (home, swap approve, reject to opportunity, shortlist with note, lot propose, story 5 slides, Ask, activity). All POSTs return 200 and rows land in Lakebase. Screenshots in screenshots/.
- Genie: genie/workbench.json adds the wb_* views; deployed to space 01f1edaaea06120cb91270bf12ce3527 with --only workbench.
- Lakebase project workbench-decisions, branch production, database databricks-postgres, endpoint primary.

## Deploy state (mirror), 2026-12-01 22:20
- Running at https://<app-url>. Deploy: `databricks bundle deploy -t mirror` from this folder, then `databricks apps deploy assortment-workbench-v2 -p gnc-exec-mirror --source-code-path /Workspace/Users/<you>/.bundle/assortment-workbench-v2/mirror/files`. No --force.
- Lakebase: schemas app and appkit were first created by the developer user during local runs, so the app SP got permission denied. Fixed with GRANT USAGE, CREATE on both schemas and DML on app tables to the SP, and the cache table dropped so the SP recreated it. In dev, let the app create its schemas first (deploy before any local run), or apply the same grants.
- Test rows cleared. Decision tables empty.
- Endpoints verified with an OAuth token: config, all eight wb_* queries, decisions, activity; a POST writes with the caller email; an invalid action returns 400.

## Changes after the first build
- Home: All categories table removed (two charts, then queues). Dumbbell uses other_growth_pct (it was plotting total category growth), Level for gaps under 1 point, data-driven title, wider label gutter, 20-point ticks past +50%.
- Bubble: highlighted labels stack in a column inside the shaded zone with leader lines; other labels try right, left, above, below and are skipped if they collide, with a hover title on every bubble.
- Swap card quotes opportunity categories, not the two fastest overall.
- Match reasons: sql/core/66_pair_reasons.sql adds pair_reason (ai_query, incremental by input hash). Swaps and candidates show it, labelled as AI-written. It starts with Check: when product attributes contradict the verdict. In the mirror, most Check rows come from synthetic need tags and categories.

## Not done
- Code review pass, docs/GENIE_CODE_PLAYBOOK.md section, scripts/export_public.sh scan. Nothing pushed.
- Known rough edges: small-product share shows 0 percent; story slide 4 wording counts products as opportunities; price band copy says per serving but bands are by price per unit; creatine story, owned share is 55 percent, not low.

## Ask Genie drawer and chart fixes (2026-12-02)
- Inline AskPanel is gone. An Ask Genie button sits in the header; Ask about this sits on swap, opportunity and lot views and on a selected Home category. The drawer (GenieDrawer.tsx) slides in from the right, 440 to 520 px, closes with Esc or ×, and keeps its conversation while you move around the app. New conversation calls reset().
- Context: detail views call useGenieScope() with their real model fields (genieContext.tsx). The chip shows Swap, Category, Opportunity or Lot. genieQuestions.ts holds starters per context (4 each, names and ids from the screen, checked against the Genie space tables) and fallback follow-ups.
- Waiting state: the question shows at once, then the step (Reading the question, Writing SQL, Running the query, Summarising) with a counter. Send is disabled while streaming.
- Answers: text first, then Show the SQL, then the table or chart (GenieQueryVisualization, scrolls inside the drawer), then follow-ups. Follow-ups show Genie's suggestedQuestions under the latest answer, or two screen-based fallbacks when Genie returns none.
- Typed follow-ups carry the scope in the sent text ("Scope: ..."), so "those" and "this" resolve for Genie.
- Swap view: margin index shows n/a with a tooltip when either product margin is negative. wb_swaps query joins equivalent_pairs for own_product_id (read-only; the wb_swaps view itself is unchanged in the mirror).
- Charts: one chart set (top categories by sales, chart_categories) drives bubble, dumbbell and every "fastest" line of copy. Plotted growth is clamped to ±100%; labels and tooltips keep the true figure. Dumbbell axis spans min(0, lowest) to max(0, highest), ticks every 10, 20 or 50, a 0% line, gap text right-aligned outside the plot.

### Test results (local, mirror Genie space, real calls, round 3)
| Question (sent text, short) | Seconds | Genie follow-ups | Correct |
|---|---|---|---|
| Category: GNC vs other growth, share (starter) | 34 | yes | yes |
| Category: total sales and growth (Genie chip) | 27 | yes | yes |
| Category: which of those has highest margin index (typed, scoped) | 34 | yes | yes |
| Swap: 52-week units, share, margin, fair swap (starter) | 75 | yes | yes |
| Swap: units, share, margin (Genie chip) | 44 | yes | yes |
| Opportunity: products with no fair GNC alternative (starter) | 34 | no (2 screen fallbacks) | yes |
| Lot L75790: on hand, days to expiry, days to sell (starter) | 35 | yes | yes (469 days, after the pace fix; the earlier 67 was wrong) |

Earlier rounds on the same session: round 1 (r7) and round 2 (r8) all got follow-ups; r8 gave one wrong share figure (387.42% for 3.87%) and one lot answer of 469 days.

Open issues
- Genie often opens an answer with a clarifying question ("Would you prefer...") before answering. Not controllable from the app.
- Deployed app is behind Azure SSO. The browser check was run locally only.

### Round 4: lot pace fix, Genie space, chips and cache (2026-12-02)
- Lot pace is units PER WEEK (v_lot_action.pace = lot_wk_units, 60_workbench.sql). The earlier app showed 67 days for L75790 by treating it as per day. Correct: 149 / (2.22 / 7) = 469 days. Fixed in the app: normalize.ts computes pace_day and here_days from weekly pace; LotDetail bar uses pace_day (units per day).
- sql/core/65_workbench_app.sql now adds pace_day and divides by pace / 7 for here_days. NOT yet applied to the mirror: the auto-mode classifier denied the DDL. Run 65 then 68 in the mirror (scripts/run_sql.py) to make wb_lots.here_days correct there.
- Genie space (genie/workbench.json and workbench_dev.json): pace is units per week; days to sell = on_hand / (pace / 7). Answer-style rules added. Three verified examples added: swap comparison (with equivalent_pairs join for the GNC id), opportunity candidates, lot days to sell. Mirror space redeployed with --only workbench.
- Chips: every starter and follow-up has a short label and sends the full question (title attribute holds the question). Genie suggestions keep Genie's text, clamped to two lines.
- Results under 5 rows show as a plain table, not a chart.
- Session cache: starter and chip answers are kept in sessionStorage per question text (genieCache.ts). A repeat click shows the earlier answer at once with an Answered earlier badge and Refresh. Typed questions are not cached.
- Round 4 test (r10): 7 live questions, 28 to 43 s each, follow-ups returned on 6 of 7 (opportunity used screen fallbacks). Lot answer correct (469 days). Cache repeat 0.02 s. Swap answers now lead with a verdict. The opportunity answer still opens with a clarifying question, so the space instruction is not fully followed.

## v2, option B (category room), 2026-12-07
- Live in the mirror at the same app (assortment-workbench-v2). v2 is the default; `?v=1` shows v1; `?fixture=ugly` runs the UI on an ugly-case fixture with no server writes.
- Client: `client/src/v2/` (App2, Home, Room, Cards, Queues, Handoff, Thread, useThread, decisions, data, fixtures, why). Its own stylesheet (`v2.css`, `genie-answer.css`); v1 `index.css` loads only for `?v=1`.
- Server: undo values on the decision schemas; `app.handoff_note` plus `/api/handoff-notes` (GET, POST, POST :id/undo); activity includes notes.
- Data: `docs/V2_CONTRACT.md`. Mirror build order: 60 (changed statements), 65, `sql/mirror/70_price_synthetic.sql`, `scripts/comment_synthetic.py`, `sql/core/70_workbench_price.sql`, 69, 68. Gate: 0 block assertions.
- Genie space updated with the v2 tables, instructions and 2 examples (`--only workbench`).
- Tests: `docs/V2_TEST_REPORT.md`; screenshots in `private/v2-shots/`. `npm test` runs `client/src/v2/v2.test.ts`.
- Promotion: `docs/DEPLOY_GUIDE.md`. Standalone bundle rebuilt with v2.
- Test decisions were deleted from Lakebase after the run; one decision from 12-02 remains.

## v2 round 2 (2026-12-08): ranking, chart, Genie answers
- Ranking: `wb_category_rank` from `wb_rank_scored` (70): growth going to other brands in USD, share-gain down-weight, data-relative zone as context, top 3 picks by score. Assertions A25 to A28. `scripts/test_rank.py <profile> <warehouse>` runs the same SQL on eight data shapes and writes `client/src/v2/shapes.gen.json` (`?fixture=shape-<name>`, lazy chunk).
- Chart: measured labels, pick numbers in red bubbles, picks drawn on top, no shading when the zone is empty.
- Genie: answer-style instructions and rounded examples in `genie/workbench*.json`; `wb_pair_price_named` view; inline answers are text plus Show the SQL (`Turn compact`, `genieText.ts`).
- Mirror: Satiety GNC powders get synthetic serving counts in `src_price_product`; Beverages stays the thin-price case.
- Test report round 2 in `docs/V2_TEST_REPORT.md`; dev port plan in `docs/DEV_PORT_PLAN.md`. Test rows removed from Lakebase; the 12-02 decision is kept.
