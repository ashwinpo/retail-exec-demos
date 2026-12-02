# Dev port: Assortment Workbench app and Growth Genie space

For Genie Code working in the customer dev workspace. This guide is the only plan. Follow the steps in order, run the
check at the end of each step, and report before you move on. If a check fails or something here does not match what
you see, stop and ask. Do not improvise a workaround.

## What you are building
1. **Assortment Workbench**: a Databricks App (AppKit: Node and React) over the `wb_*` views. Analysts review product
   swaps, development opportunities and expiring lots. Decisions are saved to Lakebase.
2. **Growth: Why subscribers cancel**: a Genie space on the cancellation metric view.

Both read one demo schema. In this guide that is `dev.dbx_exec_demo`; use the catalog and schema Ashwin gives you.

## Standing rules
- Read-only everywhere except the demo schema. Every write in this guide targets the demo schema, except the four
  STOP points below.
- Aggregates only. Never return customer identifiers, names, emails or free-text reasons in any output.
- Show the SQL before any write outside a file in this repo. Running a repo file with the runner notebook is allowed.
- Never change existing objects outside the demo schema. Never use `--force`.
- STOP and ask before: (a) creating the Lakebase project, (b) creating the app, (c) granting anything to anyone,
  (d) any change to a file in this repo other than `apps/workbench-appkit-standalone/app.yaml`.
- Keep a run log in your reply: step, what you ran, the check result.

## How to run a SQL file
Use the notebook `src/run_workbench.py` from this Git folder. Widgets: `catalog`, `schema`, `file`.
It substitutes `{{catalog}}` and `{{schema}}`, runs each statement, and refuses any write outside `catalog.schema`.
`file` must be a path like `sql/core/65_workbench_app.sql` or `sql/dev/67_cancel_mix_dev.sql`.
Never run anything under `sql/mirror/` in the customer workspace.

---

## Step 1. Get the code
A person creates a Git folder from the private repository with a read-only token. You then:
- open `README.md`, this file, and `apps/workbench-appkit/RESUME.md`;
- confirm the Git folder path and the latest commit id. Report both.

## Step 2. Check the inputs the app SQL needs
`sql/core/65_workbench_app.sql` reads these objects in the demo schema. For each one, check that it exists and has the
columns listed. Report a table: object, exists (yes or no), missing columns.

| Object | Columns used | Built in dev already? |
|---|---|---|
| `need_state_label` | label_id, label | Yes, by Genie Code |
| `need_state_tags` | product_id, label_id, confidence, band | Yes, by Genie Code |
| `equivalent_pairs` | pair_id, tp_product_id, owned_product_id, judge_score, judge_confidence, similarity | Yes, by Genie Code |
| `v_active_product` | product_id, division_name, category_name, product_name, brand_name, is_owned, size_qty, size_unit, size_description | Dev has `v_active_product_v2`; check its column names |
| `workbench_config` | key, value, note | Probably not |
| `tp_top` | product_id, division_name, units_52, rn | Probably not |
| `product_day_sales` | product_id, business_date, units, net_sales, item_cost | Probably not |
| `v_asof` | asof | Probably not |
| `v_dc` | dc_id, dc_name | Probably not |
| `dc_pace` | dc_id, product_id, wk_units | Probably not |
| `v_lot_action` | lot_id, lot_number, product_id, product, category, size_description, dc_id, dc, days, on_hand, pace, remaining, risk, tier, bucket, transfer_to, suggested_action | Probably not |

For each missing object:
1. Find its definition in `sql/core/60_workbench.sql` (search for the object name). That file is the reference shape.
2. Write a view in the demo schema with exactly the columns above, reading the dev sources. Use the same source
   tables Genie Code used to build `need_state_tags` and `equivalent_pairs`.
3. For `v_active_product`, a thin view over `v_active_product_v2` that renames columns is enough.
4. For `workbench_config`, create the table and insert the rows from the top of `60_workbench.sql`
   (`judge_same_threshold` 1.5, `judge_close_threshold` 0.75, and the rest).
5. Put every view you write in one new file, `sql/dev/62_dev_inputs.sql`, in your reply only (do not commit it),
   so Ashwin can review and add it to the repo.

**Check:** every object exists, `v_asof.asof` is the last full sales day, `product_day_sales` has no duplicate
product_id and business_date pairs, `v_lot_action` has rows only for DC lots that expire within 90 days.

## Step 3. Build the app views
Run `sql/core/65_workbench_app.sql` with the runner.

**Check, and report each number:**
- `SELECT * FROM wb_kpi` returns one row with non-zero active_products, swap_candidates and lot counts.
- `wb_swaps` has no row where the other-brand product is GNC-owned, and no row where both names are identical.
- `wb_category` has one row per category, and `opportunity` is true for at least one category.
- `wb_cancel_mix` is synthetic at this point (source = 'synthetic'). Step 5 replaces it.

## Step 4. AI match reasons
Run `sql/core/66_pair_reasons.sql` with the runner. It calls `ai_query` once per judged pair. Later runs only
re-explain pairs whose inputs changed.

**Check:**
- `SELECT count(*), count(reason) FROM pair_reason` and the count of reasons starting with `Check:`.
- Read 10 random reasons, 5 with `Check:` and 5 without. For each, say whether the reason matches the product
  attributes. Report any reason that invents a fact.
- If more than 30 percent start with `Check:`, stop and report the top three causes. Do not edit the prompt yourself.

## Step 5. Real cancellation mix for the swap screen
Follow the header of `sql/dev/67_cancel_mix_dev.sql` first. It needs an adapter view `v_all_product` over the full
product master (every product, active or not), because many subscription products sell online only. Then run it.

**Check:** `SELECT source, count(*) FROM wb_cancel_mix GROUP BY 1` shows only `subscription_cancel_facts`;
shares sum to about 100 for each subclass_key.

## Step 5b. Snapshot the app tables
Run `sql/core/68_workbench_snapshot.sql` with the runner. The app reads only the eight `*_snap` tables, so page loads
take about two seconds instead of recomputing every view. Re-run it after any re-run of 65, 66 or 67, or after the
source data refreshes. **Check:** eight `*_snap` tables exist and `SELECT * FROM wb_kpi_snap` returns one row.

## Step 6. Genie spaces
Use the notebook `src/deploy_genie_spaces.py`. Always set the `only` widget. Without it the notebook creates every
space in `genie/`, and most of them are for the mirror only.
- `only = growth_cancellations` creates or updates **Growth: Why subscribers cancel**. If you already built this space
  by hand with the same title, the notebook updates it in place. Re-add any verified example SQL afterwards.
- `only = workbench_dev` creates **Assortment & Science Workbench** over the `wb_*` views. Note its space id.

**Check:** ask the Growth space the brief and the questions G1 to G7 in the appendix. For each, compare with your
own SQL and report question, expected, Genie answer, match. Fix instructions or add example SQL until they match.

## Step 7. Lakebase (STOP: ask first)
The app saves decisions to Lakebase Autoscaling. Ask Ashwin before creating anything. Then create one project with
one database, smallest size, and report: project, branch, database and endpoint resource names.
Do not create the `app` or `appkit` schemas yourself. The app creates them on first start, so its service principal
owns them. If a person connects first and creates them, the app fails with `permission denied for schema app`.

## Step 8. Which app folder to deploy
Dev cannot reach an npm registry, so deploy the prebuilt folder `apps/workbench-appkit-standalone`. It has no
`package.json`, so Databricks Apps skips the install step and runs `node server.mjs`. The build log should say
`No dependencies file found. Skipping installation.` Do not deploy `apps/workbench-appkit` here; it needs npm.

## Step 9. Configure and create the app (STOP: ask first)
1. Edit `apps/workbench-appkit-standalone/app.yaml` in the Git folder. Change only these two values:
   - `WB_SCHEMA` to `<catalog>.<schema>`, for example `dev.dbx_exec_demo`
   - `WB_DATA_LABEL` to `GNC dev data`
2. Create the app `assortment-workbench` with three resources. The resource keys must be exactly these, because
   `app.yaml` refers to them:
   - `sql-warehouse`: the demo SQL warehouse, CAN_USE
   - `genie-space`: the Assortment & Science Workbench space from step 6, CAN_RUN
   - `postgres`: the Lakebase database from step 7, CAN_CONNECT_AND_CREATE
3. Deploy from the Git folder path `.../apps/workbench-appkit-standalone`.
4. Grant the app's service principal USE CATALOG, USE SCHEMA and SELECT on the demo schema only (STOP: ask first).
5. Share the app with Ashwin, Ram and Harshida only.

**Check:** the app status is RUNNING, and the logs show `Server running` with no `permission denied` lines.

## Step 10. Verify in the browser
- The home page shows two charts and three queue cards. Hovering a bubble shows its numbers. Clicking one shows the
  selection bar, and Review swaps opens the queue filtered to that category.
- Approve one swap, then open Activity. The row shows your email. Then delete that test row in Lakebase:
  `DELETE FROM app.review_pair WHERE who = '<your email>'`.
- The header label reads GNC dev data.

## Small tweaks (allowed without asking, then redeploy the same path)
| Change | Where |
|---|---|
| Score thresholds for Same and Close | `workbench_config` rows `judge_same_threshold`, `judge_close_threshold`; then re-run step 3 |
| Opportunity rule (growth and share) | `workbench_config` rows `opp_growth_min`, `opp_share_max`; then re-run step 3 |
| Header label | `WB_DATA_LABEL` in `apps/workbench-appkit-standalone/app.yaml` |

Copy, chart and screen changes are code changes in `apps/workbench-appkit`. They need a rebuild with
`scripts/build_standalone.sh` on a machine with npm, so ask Ashwin; do not edit `server.mjs` or `client/dist`.

## Known failures and fixes
| Symptom | Cause | Fix |
|---|---|---|
| App crashes, `permission denied for schema app` | A person created the Lakebase schemas before the app did | Ask Ashwin. Grant the SP USAGE and CREATE on schemas `app` and `appkit`, and DML on `app` tables |
| `/api/wb/<name>` returns 404 Unknown view | The query file is missing under `config/queries/` | Check the file name. Keys look like `wb_swaps` |
| A chart is empty | A `wb_*` view returned no rows | Run that view's SQL and report |
| Build fails on npm | The wrong folder was deployed | Deploy `apps/workbench-appkit-standalone` (step 8) |

## Report at the end
Git folder path and commit, the step 2 object table, the step 3 to 5 checks, the Genie scorecard, the app URL and
status, and every file you changed or wrote.

## Appendix: Growth test questions
| # | Question |
|---|---|
| Brief | Give me this week's subscription brief: cancellations by theme and what changed versus last year |
| G1 | Why are people cancelling protein subscriptions, and is it changing? |
| G2 | Which subclasses lose the most subscriptions to out of stock? Answer by share and by count |
| G3 | Compare cancellation reasons for GNC-owned and third-party products |
| G4 | How long do subscribers stay before they cancel, by reason? |
| G5 | What share of cancellations had no reason recorded, by year? |
| G6 | Does delivery interval or quantity drive too much product cancellations for protein? |
| G7 | Do discounted subscribers cancel over price more often? |
