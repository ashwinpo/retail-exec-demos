# Workbench resume note

## Status (2026-12-01, latest): v10 prototype done; AppKit build not started

Latest:
- `apps/workbench-prototype/flow-v10.html` committed (f95f790), v9 kept. Design is the reference for the port: growth vs our-share table on home, development opportunities (renamed from range gaps), closest-candidates section with per-candidate "Actually a fair match → move to swaps", cancel panel, no brand-flag card or steward path. Screenshots `v10-01` to `v10-04` in `apps/workbench-prototype/screenshots/`.
- The AppKit template reads are still blocked. The Bash read of `/tmp/app-templates` was denied by the auto-mode classifier, as were the earlier `gh repo clone` and `gh api` calls. The Edit and Read tools work on this file. Next step: a permission rule that allows reading `/tmp/app-templates` (or the `gh api` read) so `package.json`, `appkit.plugins.json`, `app.yaml` and `server/` can be read.

Next steps, in order (the brief's full scope, minus brand flags):
1. Read the AppKit templates and pin `@databricks/appkit` and `@databricks/appkit-ui` to the template versions. Check Node in Apps and npm access through the internal proxy (`reference_pypi_npm_registry.md`). Do not commit lockfiles with proxy URLs.
2. Move the FastAPI app to `apps/workbench-legacy/`. Build `apps/workbench` on AppKit: analytics plugin with `config/queries` for read views, Lakebase plugin for `review_pair`, `development_shortlist`, `proposed_action`, Genie plugin on space `01f1edaaea06120cb91270bf12ce3527`. Set `DISABLE_REMOTE_SERVING=true` in app.yaml.
3. Lakebase: choose Autoscaling or provisioned to match the AppKit Lakebase plugin, then create it in the mirror.
4. Pipeline SQL: opportunities (need x form x price-per-serving band), closest-candidate reasons, `cancel_reason_theme`, `subscription_cancel_facts`, `mv_subscription_cancels`, `top_n_third_party_per_division` = 12, synthetic names and creatine share. Parameterised with `{{catalog}}.{{schema}}`.
5. Scoped deploy (no `--force`), rerun pipeline and grants, endpoint tests, Genie wiring, playbook (Network prerequisites), export scan, no push.

Done (earlier):
- Mirror CLI re-authenticated for `gnc-exec-mirror` (the refresh token had expired; `databricks auth login` succeeded).
- Prototype `apps/workbench-prototype/flow-v9.html` committed (c1d4c83) with screenshots `v9-01-home.png`, `v9-02b-gaps-detail-decision.png`, `v9-03-swap-cancel-panel.png`, `v9-04-reject-to-gaps-toast.png`. No console errors.
- Progress note sent to the coordinator. Coordinator fixes to the cancel panel, home layout and swap margin are applied in v9.

Blocked:
- Fetching `databricks/app-templates` (`appkit-lakebase`, `appkit-genie`, `appkit-all-in-one`, `appkit-analytics`, `inventory-intelligence`) failed. The auto-mode classifier denied `gh repo clone` and then `gh api` reads of the same repo. Needed: a permission rule for read-only `gh api repos/databricks/app-templates/...` or a manual clone into /tmp. Nothing was worked around.

Not started (in order):
1. Read the AppKit templates (package.json, appkit.plugins.json, app.yaml, server, config/queries). Pin versions. Check npm access through the internal proxy (memory: reference_pypi_npm_registry.md). Do not commit lockfiles with proxy URLs.
2. Move the FastAPI app to `apps/workbench-legacy/`. Build `apps/workbench` on AppKit: analytics plugin with `config/queries`, Lakebase plugin for `review_pair`, `development_shortlist`, `steward_task`, `proposed_action`, Genie plugin on space 01f1edaaea06120cb91270bf12ce3527. Set `DISABLE_REMOTE_SERVING=true` in app.yaml. Check that Node is available in Apps.
3. Lakebase: the CLI offers both Autoscaling projects (`databricks postgres create-project`) and provisioned instances (`databricks database create-database-instance`). Pick the one the AppKit Lakebase plugin supports (check the template databricks.yml) before creating anything.
4. Pipeline SQL: opportunities, cancel classification (`cancel_reason_theme`, `subscription_cancel_facts`, `mv_subscription_cancels`), top_n_third_party_per_division = 12, and the synthetic changes (names, creatine owned share, subscriptions). Keep `{{catalog}}.{{schema}}` parameterised.
5. Deploy the scoped bundle (no --force), rerun the pipeline and grants, test endpoints, export scan, docs (Network prerequisites and the dev port sections in docs/GENIE_CODE_PLAYBOOK.md), commits.

## Earlier state (FastAPI version, before AppKit)


State (mirror, synthetic):
- Pipeline: sql/core/60_workbench.sql ran to completion (WB_EXIT 0 after reordering write-back tables and an insight cast fix). Tags 2,148 rows over 1,337 products; 388 equivalent pairs (same 120, close 117, none 151); 8 GNC-branded products without the private-label flag.
- Genie space: 01f1edaaea06120cb91270bf12ce3527 (Assortment & Science Workbench).
- Bundle: separate scoped bundle at bundles/workbench (app, pipeline job, Genie task). Built by scripts/build_workbench_bundle.sh into $TMPDIR, deployed from there. The main bundle is not deployed for this (it trips the remote-change check on the New Year dashboard). Do not use --force.
- App: assortment-workbench, service principal a00fabad-6d1a-4e95-a302-0125e58e23ae; grants via scripts/grant_workbench.py (done). Source deployed with `databricks apps deploy` from the bundle's workspace files path (done once, before the latest static build).
- Browser: deployed URL is behind Databricks SSO, so browser tests run against a local uvicorn on 8011 using the mirror profile.

Next:
1. v5 frontend (prototype index.html, v4 kept as index-v4.html), then scripts/build_app.sh.
2. Rebuild staging (scripts/build_workbench_bundle.sh), bundle deploy from staging (no --force), then redeploy app source.
3. Screenshots for home, See with verdicts, Decide, dismiss path, Done.
4. scripts/export_public.sh to a fresh directory and report the scan.
