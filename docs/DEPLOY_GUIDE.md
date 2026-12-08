# Assortment Workbench: deployment guide (dev, stage, prod)

This guide is for promoting the workbench through CI/CD. It lists every component and dependency, the order to set them up, the settings per environment, and a recommended Databricks Asset Bundle layout.

Placeholders are written in angle brackets, for example `<catalog>`. This guide contains no hostnames, ids or customer figures.

## 1. What the workbench is made of

| Layer | What | Where it lives |
|---|---|---|
| Source data | Silver sales lines, product master, stores, DC lots, list-price history, promotions, subscription cancellations (customer dev only) | Existing catalogs. Read only |
| Adapter views | `src_*` views that map the source tables to the canonical columns | Workbench schema `<catalog>.<wb_schema>` |
| Pipeline tables and views | Pairs, need tags, embeddings, lot risk, app views (`wb_*`), price, deals, lot plan, value, briefs | Workbench schema |
| Assertions | `wb_assertions`, `wb_assertion_summary` (block or warn) | Workbench schema |
| Snapshots | `wb_*_snap` tables, the only objects the app reads | Workbench schema |
| App | Databricks App `assortment-workbench` (Node, AppKit). Source in `apps/workbench-appkit`, or the prebuilt `apps/workbench-appkit-standalone` | Workspace |
| Decisions store | Lakebase Autoscaling project, Postgres schema `app` | Lakebase |
| Genie space | Assortment and Science Workbench space over the workbench tables | Workspace |
| AI functions | `ai_classify`, `ai_decide`, `ai_query` on Foundation Model serving endpoints | Workspace serving |

## 2. Source tables (read only)

The adapter is the only layer that names environment tables. `sql/adapters/CONTRACT.md` and `docs/V2_CONTRACT.md` list the columns.

| Canonical view | Purpose | Typical source (rename per environment) |
|---|---|---|
| `src_sales_line` | Sales and returns by line | Silver sales line table |
| `src_store` | Store type and region | Store master or fulfilment-centre table |
| `src_product` | Product hierarchy, brand, size, private-label flag | Product master |
| `src_inventory_lot` | DC lots with expiry | Inventory lot snapshot |
| `src_inventory`, `src_loyalty`, `src_store_operator` | Store stock, loyalty, operators | Optional. Only used by the wider demo |
| `src_price_line`, `src_price_product` | Price inputs (sales lines and product sizes) | Same sources as above |
| `src_list_price` | List-price history with start and end dates | Store-pricing price table |
| `src_price_event`, `src_price_deal`, `src_price_deal_item`, `src_price_event_center` | Promotions | Store-pricing promotion tables |
| `subscription_cancel_facts` (customer dev and later) | Cancellation themes by product | Built by the cancellation pipeline (`sql/dev/67_cancel_mix_dev.sql`) |

Rules:
- The adapter writes only to the workbench schema.
- Each environment keeps its own adapter file outside the public repo.
- `sql/mirror/*` is mirror only (synthetic data). Never run it in dev, stage or prod.

## 3. SQL build order

Every file is parameterised with `{{catalog}}` and `{{schema}}`. Run them with `scripts/run_sql.py`, or with the notebook runner `src/run_workbench.py`, which allowlists statement types and targets.

| Order | File | Writes | Re-run when |
|---|---|---|---|
| 1 | Environment adapter (`sql/adapters/<env>.sql`) | `src_*` views | Source tables change shape |
| 2 | `sql/core/60_workbench.sql` | Config, need tags (ai_classify), embeddings (ai_query), candidates, judge (ai_decide), lot risk | Weekly refresh. AI steps are incremental by content hash |
| 3 | `sql/core/65_workbench_app.sql` | `wb_*` app views, form rule, lot view | Each refresh |
| 4 | `sql/core/66_pair_reasons.sql` | `pair_reason` (ai_query, incremental by input hash) | Each refresh |
| 5 | `sql/dev/67_cancel_mix_dev.sql` (not in the mirror) | Real `wb_cancel_mix` | Each refresh |
| 6 | `sql/core/70_workbench_price.sql` | Paid lines, price, deals, lot plan, value, ranking, briefs | Each refresh |
| 7 | `sql/core/69_workbench_assertions.sql` | Assertion views | Each refresh |
| 8 | `sql/core/68_workbench_snapshot.sql` | Gate, then the `*_snap` tables | Each refresh |

The gate:
- Step 8 starts with `wb_build_gate`, which fails when any assertion with severity `block` returns rows.
- When the gate fails, the snapshots keep their last good version. The app keeps working on yesterday's data.
- To see the reasons, run `SELECT * FROM wb_assertion_summary`.

## 4. Refresh job

Use one Lakeflow job per environment with one task per file, in the order above. The job's `run_as` is a service principal.

| Setting | Recommendation |
|---|---|
| Schedule | Daily, after the silver loads finish. AI steps cost little after the first run, because they only process changed text |
| Compute | Serverless SQL warehouse (`<warehouse_id>`), or a serverless notebook task running `src/run_workbench.py` |
| Failure | Alert the data team. The app stays on the last snapshot |
| Parameters | `catalog`, `schema` |

## 5. AI functions and serving endpoints

| Function | Endpoint | Used for | Volume |
|---|---|---|---|
| `ai_classify` | Built-in | Need-state tags; cancellation themes (dev) | One call per distinct product text or reason text |
| `ai_query` | `databricks-gte-large-en` | Product embeddings for matching | One call per changed product |
| `ai_decide` | Built-in | Judge score for each candidate pair | One call per new pair |
| `ai_query` | `databricks-claude-haiku-4-5` (or the approved chat model) | Match reason text | One call per changed pair |

For each environment:
- AI functions must be enabled in the workspace.
- The job's service principal needs `CAN_QUERY` on the endpoints.
- If the approved model differs, change the endpoint name in `66_pair_reasons.sql` and `60_workbench.sql`.

## 6. Lakebase (decisions)

| Item | Value |
|---|---|
| Project | `<lakebase_project>`, one per environment. Do not share one across environments |
| Branch, database, endpoint | `production`, `databricks-postgres`, `primary` (or the environment's names) |
| Size | 0.5 to 1 CU is enough. Decisions are small |
| Schema | `app`, created by the app at start: `review_pair`, `development_shortlist`, `proposed_action`, `handoff_note`. Rows are append-only, and an undo is a new row (`handoff_note` sets `undone_at`) |
| App access | The app resource `postgres` with `CAN_CONNECT_AND_CREATE` |

Deploy the app before anyone runs it locally against that project, so the app's service principal creates and owns the `app` schema. If a person created it first, grant the SP `USAGE, CREATE` on schemas `app` and `appkit`, plus DML on the `app` tables.

## 7. Genie space

- The config is `genie/workbench.json`: tables, instructions, sample questions, examples and benchmarks. Deploy it with:
  `scripts/deploy_genie.py --catalog <catalog> --schema <wb_schema> --warehouse-id <warehouse_id> --only workbench`
- Spaces are matched by title, so re-running updates the space in place.
- The app calls Genie on behalf of the user (`user_api_scopes: dashboards.genie`). Each user needs `CAN_RUN` on the space and `SELECT` on its tables.
- The app resource `genie-space` grants the app `CAN_RUN`.
- Promote the space config with the bundle. Do not edit it in the UI in stage or prod, or the next deploy overwrites the edits.

## 8. Permissions per principal

| Principal | Needs |
|---|---|
| Refresh job service principal | `USE CATALOG` and `SELECT` on source catalogs and schemas. `USE SCHEMA`, `CREATE TABLE` and `MODIFY` on `<catalog>.<wb_schema>`. `CAN_USE` on the warehouse. `CAN_QUERY` on the serving endpoints |
| App service principal (created with the app) | `USE CATALOG` on `<catalog>`. `USE SCHEMA` and `SELECT` on `<catalog>.<wb_schema>` (`scripts/grant_workbench.py`). `CAN_USE` on the warehouse. `CAN_RUN` on the Genie space. `CAN_CONNECT_AND_CREATE` on the Lakebase database |
| App users (merchants, analysts) | `CAN_USE` on the app. `CAN_RUN` on the Genie space. `SELECT` on the Genie space tables (Genie runs as them). Use a group, for example `<wb_users_group>` |
| CI/CD deployer service principal | Bundle deploy rights in the workspace. `CAN_MANAGE` on the app, the job and the Genie space |

## 9. App settings per environment

`app.yaml` env and bundle variables:

| Name | dev | stage | prod | Notes |
|---|---|---|---|---|
| `WB_SCHEMA` | `<dev_catalog>.<wb_schema>` | `<stage_catalog>.<wb_schema>` | `<prod_catalog>.<wb_schema>` | Server-side only. The browser never sends a schema |
| `WB_DATA_LABEL` | `Dev data, directional` | `Stage data` | `Certified data` (when the gold layer is certified) | Shown in the header |
| `DATABRICKS_WAREHOUSE_ID` | from resource `sql-warehouse` | same | same | |
| `DATABRICKS_GENIE_SPACE_ID` | from resource `genie-space` | same | same | |
| `LAKEBASE_ENDPOINT` | from resource `postgres` | same | same | |
| `DISABLE_REMOTE_SERVING` | `true` | `true` | `true` | Keeps the AppKit dev tunnel off on deployed apps |

Config values in `workbench_config` are set per environment by SQL, and are add-only by default:
- `price_min_coverage_pct`
- `price_min_units`
- `price_store_types`
- `value_capture_rate`
- `lot_transit_days`
- `opp_growth_min`
- `opp_share_max`
- `chart_categories`

## 10. Build and package

Two ways to package the app:
- **The workspace can reach an npm registry:** deploy `apps/workbench-appkit`. The platform runs `npm install` and `npm run start`.
- **No npm registry:** run `scripts/build_standalone.sh` in CI and deploy `apps/workbench-appkit-standalone`. It has no `package.json`; the command is `node server.mjs`.

CI checks for every merge:
- `npm run typecheck`
- `npm run lint`
- `npm test`
- `scripts/build_standalone.sh`
- In a test schema, run the SQL in order and require 0 block assertions.

## 11. Recommended bundle layout

```
bundle/
  databricks.yml                 # bundle name, includes, targets dev / stage / prod
  resources/
    app.yml                      # the app, its resources (warehouse, genie space, postgres) and user_api_scopes
    refresh_job.yml              # tasks for steps 1 to 8, run_as the job service principal
    genie_deploy_job.yml         # one task that runs scripts/deploy_genie.py
  sql/                           # sql/core, plus the env adapter passed by path
  apps/workbench-appkit-standalone/
```

`databricks.yml` targets, sketched:

```yaml
bundle:
  name: assortment-workbench
include:
  - resources/*.yml
variables:
  catalog: {}
  wb_schema: {default: dbx_exec_app}
  warehouse_id: {}
  genie_space_id: {}
  postgres_branch: {}
  postgres_database: {}
  job_sp: {}
  users_group: {}
  data_label: {}
targets:
  dev:
    mode: development
    workspace: {host: <dev-workspace-url>}
    variables: {catalog: <dev_catalog>, data_label: "Dev data, directional"}
  stage:
    mode: production
    workspace: {host: <stage-workspace-url>}
    run_as: {service_principal_name: ${var.job_sp}}
    variables: {catalog: <stage_catalog>, data_label: "Stage data"}
  prod:
    mode: production
    workspace: {host: <prod-workspace-url>}
    run_as: {service_principal_name: ${var.job_sp}}
    variables: {catalog: <prod_catalog>, data_label: "Certified data"}
```

Notes:
- Write `WB_SCHEMA` and `WB_DATA_LABEL` into the app's env from bundle variables, so `app.yaml` is the same in every environment.
- Never use `--force` on bundle deploy where assets are edited in the UI. Pull them first.
- Promote by tag: merge to main deploys dev, a release tag deploys stage, and an approved release deploys prod.

## 12. Setup order for a new environment

1. Create the workbench schema and grant the job SP (section 8).
2. Create the Lakebase project for the environment.
3. Write and review the environment adapter (section 2). Check join rates; the build stops below the thresholds.
4. Run the refresh job once (section 3). Check `wb_assertion_summary` returns no block rows.
5. Deploy the bundle: the app, then the job, then the Genie space.
6. Run `scripts/grant_workbench.py` for the app SP. Add the users group to the app and the Genie space.
7. Smoke test:
   - Home loads in about 2 s.
   - One decision saves, then undo it.
   - Ask Genie why returns an answer.
   - Evidence mode shows "Assertions: all passing".
8. Schedule the refresh job.

## 13. What changes between environments

| Item | dev | stage and prod |
|---|---|---|
| Data label | Dev data, directional | Stage data, or certified once the gold layer is signed off |
| Adapter | Over dev silver | Over the gold layer when available |
| Cancellation mix | `67_cancel_mix_dev.sql` | Same file over the governed cancellation table |
| Thresholds | Defaults | Agreed with the merchandising owners and recorded in `workbench_config` |
| Hand-off owners and due dates | Placeholders | Confirmed with the owning teams |

## 14. Changes on 2026-12-08 (ranking and Genie answers)
- `wb_category` adds ranking input columns (other-brand and GNC net sales each year, other-brand units, share change). Re-run `65_workbench_app.sql` before `70`.
- `70_workbench_price.sql` adds `wb_rank_cfg`, `wb_rank_input`, `wb_rank_scored`, a new `wb_category_rank` and the view `wb_pair_price_named`. Four config keys are added: `rank_zone_mode`, `rank_top_n`, `rank_share_gain_pts`, `rank_share_gain_weight`.
- `69_workbench_assertions.sql` adds A25 to A28. `68_workbench_snapshot.sql` adds `wb_pair_price_named_snap`.
- The Genie space adds `wb_category_rank` and `wb_pair_price_named`, new answer-style instructions (two or three plain sentences, no tables, no ids or judge scores, rounded figures, fit and price as separate points) and three examples. Redeploy it with `deploy_genie.py --only <space>`.
- The app shows Genie answers as text with the SQL behind a disclosure. Result tables and charts are not shown inline.
- No new grants: the app service principal already reads every `wb_*_snap` table in the schema.
