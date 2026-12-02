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
