# Workbench v2: port plan for customer dev

For Genie Code in the customer dev workspace, driven one sub-goal at a time. It extends `GENIE_CODE_DEV_PORT.md` (the v1 port, which stays the reference for the runner, the standing rules and the STOP points) and `DEPLOY_GUIDE.md` (components, grants, settings).

- **Schemas.** App views, snapshots and v2 adapters go in the app schema (in this plan `dev.dbx_exec_app`). The AI outputs from v1 (need tags, pairs, judge scores, reasons) stay in the demo schema (`dev.dbx_exec_demo`) and are read through the existing adapter views. Use the names Ashwin gives you.
- **Writes.** Only the app schema, through `src/run_workbench.py`, plus the Genie space update and the app redeploy (both STOP points).
- **Data.** Aggregates only. No customer identifiers, names or free text in any output. Dev data is historical and not certified; the app header says so.

## What changes against the v1 deployment
| Area | v1 in dev today | v2 |
|---|---|---|
| Screens | Home, swaps, opportunities, lots, activity, Ask Genie drawer | Home with the ranked list, category room with decide-in-place cards, Why? on numbers, inline Genie, tray and hand-off with undo, Present and Evidence modes. v1 stays at `?v=1` |
| SQL files | 60, 65, 66, 67 (dev), 68 | 60 (changed statements), 65 (changed), 66, 67, new 70 (price, deals, lot plan, value, ranking, briefs), new 69 (assertions gate), 68 (more snapshots) |
| New source views | none | `src_price_line`, `src_price_product`, `src_list_price`, `src_price_event`, `src_price_deal`, `src_price_deal_item`, `src_price_event_center`, and the table `wb_nonmerch_product` (contract in `V2_CONTRACT.md`) |
| Ranking | fixed thresholds (growth 10% or more, share under 25%) | growth going to other brands in net sales USD, data-relative zone, share-gain down-weight (`wb_category_rank`) |
| Gate | none | `69` must return 0 block rows; `68` refuses to build otherwise and the app keeps its last good snapshot |
| Lakebase | decision tables `review_pair`, `development_shortlist`, `proposed_action` | same tables (undo rows are appended), plus `app.handoff_note`, created by the app on start |
| Genie space | workbench space over the v1 `wb_*` views | adds the v2 tables and `wb_pair_price_named`, new answer-style instructions and examples (`genie/workbench_dev.json`) |
| App bundle | standalone folder built 12-02 | standalone folder rebuilt with v2 (`apps/workbench-appkit-standalone/`) |

## Dev source mapping for price and deals
Write each adapter as a view in the app schema. Show the SQL and a 10-row sample (aggregates or ids only) before moving on.

| Adapter | Dev source | Rules |
|---|---|---|
| `src_price_line` | `dev.silver.sales_line` | `business_date`, `store_id` (the store number inside `transaction_id`, as in the v1 sales adapter), `product_id`, `quantity`, `net_sales` = `extended_selling_price`, `item_cost` = `extended_item_cost`, `transaction_type`. Pass every line through: `70` applies the paid-lines rule itself (`transaction_type = 'S'`, quantity above 0, net sales above 0, configured store types, not non-merchandise, 52 weeks to the as-of date) |
| `src_store.store_type` | store type from the store master (CENTER_TYPE or LOC_TYPE) | map the company store code to `Company` and the franchise code to `Franchise`. Leave wholesale (W), licensed or other (K, J) and unknown codes as their own labels so `price_store_types = Company,Franchise` excludes them. Report the code to label mapping and line counts per label |
| `src_price_product` | `dev.silver.product_master` | `product_id`, `category_name`, `is_owned` (GNC private-label flag), `size_qty`, `size_unit` (parsed from `product_size_description` as in the v1 product adapter), `product_name`, `brand_name` |
| `wb_nonmerch_product` (table) | product master | insert the rewards membership, email opt-in, box insert and donation SKUs with a reason. Report how many and the share of $0 units they explain |
| `src_list_price` | `price_corp` in the store-pricing federated catalog | `product_id`, `list_price_usd`, `start_date`, `end_date` (NULL or open-ended means current). One row per price; list price on a day is the row whose start is on or before the day and whose end is empty or on or after it |
| `src_price_event` | `price_event` | `event_id`, `event_type` (C chain-wide, S store-specific), `title`, `start_date`, `end_date`. Keep killed and TEST events in the view: `70` drops them and counts them in `wb_deal_dropped` |
| `src_price_deal` | `price_deal` (with `price_deal_item` where the deal rule lives there) | `event_id`, `deal_id`, `deal_code`, `buy_qty`, `discount`, `sale_price_usd` (used by the fixed-price code only) |
| `src_price_deal_item` | `price_deal_item` | `deal_id`, `product_id` = `ITEM_NBR`. Items missing from the product master stay in the view; `70` drops and counts them |
| `src_price_event_center` | `price_event_center` | `event_id`, `store_id`, `is_deleted`. An event with non-deleted store rows is store-scoped, otherwise chain-wide |

Deal codes have no lookup table. `70` infers the kind (fixed price, buy one get one at a percent, percent-off coupon, spend threshold or bundle, multi-buy, store-specific) and every screen labels it as inferred. A merchant confirms the codes before anyone quotes them.

## Order of runs and gates
Run each file with the runner (widgets `catalog`, `schema`, `file`). Stop at the first failure and report it.

1. Pull the Git folder to the latest commit. Report the commit id.
2. Write and check the adapters above (sub-goals 2 to 4).
3. `sql/core/60_workbench.sql`: only if Ashwin says the v1 pipeline needs the changed statements; otherwise skip.
4. `sql/core/65_workbench_app.sql` (adds the ranking inputs to `wb_category`).
5. `sql/core/66_pair_reasons.sql` (incremental; only new or changed pairs call the model).
6. `sql/dev/67_cancel_mix_dev.sql`.
7. `sql/core/70_workbench_price.sql`.
8. `sql/core/69_workbench_assertions.sql`, then `SELECT * FROM <app schema>.wb_assertion_summary ORDER BY id`. **Gate: no `block` rows.** If any appear, report the check, its examples and stop. Do not edit the assertion file to make it pass.
9. `sql/core/68_workbench_snapshot.sql`. Its first statement fails the build when the gate fails.
10. Ranking check: `SELECT category_name, round(other_gain_usd) AS other_gain_usd, round(share_change_pts, 1) AS share_change_pts, gaining_share, in_zone, rank_value, pick_rank, on_chart FROM <app schema>.wb_category_rank_snap ORDER BY rank_value NULLS LAST`. Report it. Expect three picks, none below the prior-year base, and the home brief (`wb_brief_snap`, scope `home`) naming pick 1.

## Genie space update (STOP: ask first)
- Run `scripts/deploy_genie.py --only workbench_dev` with the app schema and warehouse. It updates the existing space by title; it never creates a second one.
- Then ask the space three questions and paste the answers: a swap fit and price question, a category price versus share question, and a thin-price question. Answers must be two or three plain sentences with no table, no ids or judge scores, rounded figures, and fit kept apart from price.

## Bundle and redeploy (STOP: ask first)
- Copy `apps/workbench-appkit-standalone/` to a deploy folder outside the Git folder (for example `/Workspace/Users/<you>/deploy/assortment-workbench-v2/`). Never deploy from the Git folder itself: a later pull would change a running app.
- In the copy, set `app.yaml`: `WB_SCHEMA` to the app schema and `WB_DATA_LABEL` to the dev label (for example GNC dev data).
- Redeploy the existing app from the copied folder. Do not stop and start the app instead; that clears the deployment.

## Grants check (STOP before any grant)
As the app service principal, check: USE CATALOG and USE SCHEMA on the app schema, SELECT on every `wb_*_snap` table (new: `wb_category_rank_snap`, `wb_pair_price_named_snap`), CAN USE on the warehouse, and USAGE and CREATE on the Lakebase `app` and `appkit` schemas. Report what is missing. Ashwin or an admin grants it.

## Browser validation checklist
- Home loads in a few seconds with no error banner; the header shows the dev data label and the as-of date.
- The brief names the same category as tile 1 and red bubble 1. Picks outside the zone are labelled.
- No chart labels overlap at 1600 and 1280 wide; Zoom to the shaded zone works.
- Open tile 1: room KPIs, price strip (or the reason it is hidden), deals labelled inferred, swap, gap and lot cards.
- Why? on a number opens at once; Ask Genie why answers inline as plain text with Show the SQL and no table.
- Approve a swap, then Undo from the hand-off; reload and confirm it is gone. Report the test rows written so Ashwin can remove them.
- Evidence mode shows sources, the ranking note and the assertion status. Present mode shows the step bar.
- `?v=1` still loads v1.

## Rollback
- App: redeploy the previous deploy folder (keep the 12-02 copy until v2 is accepted).
- Data: the v1 snapshot tables are untouched by v2; new tables can stay. If `68` fails, the previous snapshots remain in place.
- Genie space: `genie/workbench_dev.json` at the previous commit, redeployed with `--only workbench_dev`.

## Sub-goals to hand Genie Code, one at a time
0. Discard the uncommitted edits left in the Git folder from the 12-02 session (Dumbbell.tsx, 65_workbench_app.sql, 67_cancel_mix_dev.sql, the minified bundle file and app.yaml). The SQL fixes are already merged upstream and the bundle edit is replaced by the rebuilt standalone folder. Show `git status` before and after; it must be clean before the pull. Do not commit or push anything.
1. Pull the Git folder to commit `<id>`. Read this file, `V2_CONTRACT.md` and `GENIE_CODE_DEV_PORT.md`. Report the commit and any object in the mapping table you cannot find.
2. Profile store types: list CENTER_TYPE or LOC_TYPE values with sales line counts for the last 52 weeks. Propose the code to label mapping. Do not write yet.
3. Write `src_store` changes (if needed), `src_price_line` and `src_price_product`. Report row counts, the 52-week date range and the share of lines with a usable size.
4. Write `src_list_price`, `src_price_event`, `src_price_deal`, `src_price_deal_item`, `src_price_event_center`, and fill `wb_nonmerch_product`. Report counts per view, the killed or TEST event count and items missing from the master.
5. Run 65, 66, 67 and 70 in order. Report each statement count and any failure.
6. Run 69 and report `wb_assertion_summary`. Stop on any block row.
7. Run 68 and the ranking check. Report the table and the home brief text.
8. (STOP) Update the Genie space and run the three test questions.
9. (STOP) Copy the standalone folder, set `app.yaml`, redeploy, and report the deployment status.
10. Walk the browser checklist and report each item with a screenshot.
