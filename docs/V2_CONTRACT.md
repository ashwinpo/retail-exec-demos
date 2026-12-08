# Workbench v2 (option B): data contract

The app reads only snapshot tables in the workbench schema (`WB_SCHEMA`). `sql/core/68_workbench_snapshot.sql` builds them. `sql/core/69_workbench_assertions.sql` gates the build: any row with severity `block` stops it.

Columns carry their unit in the name (`_usd`, `_pct`, `_units`, `_per_wk`, `_per_month`, `_days`). Percentages run from 0 to 100.

## Build order

| Step | File | Mirror | Customer dev |
|---|---|---|---|
| 1 | `sql/adapters/mirror.sql` or the dev adapter | synthetic silver | `src_*` views over the dev tables (see GENIE_CODE_DEV_PORT.md) |
| 2 | `sql/mirror/70_price_synthetic.sql` | synthetic price, list-price history and deal tables, with deliberate bad rows | not run. Genie Code writes the five `src_price_*` adapter views over the dev tables named below |
| 3 | `sql/core/60_workbench.sql`, `65_workbench_app.sql`, `66_pair_reasons.sql` | unchanged pipeline | same |
| 4 | `sql/core/70_workbench_price.sql` | price, deals, lot plan, value, briefs | same file |
| 5 | `sql/core/69_workbench_assertions.sql` | must return 0 block rows | same |
| 6 | `sql/core/68_workbench_snapshot.sql` | snapshots | same |

## Source views that step 4 reads

| View | Columns | Mirror source | Dev source (from the 12-02 profile) |
|---|---|---|---|
| `src_price_line` | `business_date, store_id, product_id, quantity, net_sales, item_cost, transaction_type` | `src_sales_line` plus `synthetic_price_line_extra` | `dev.silver.sales_line`: `extended_selling_price` is net sales and `extended_item_cost` is cost. The store number is inside `transaction_id`, as in the sales adapter |
| `src_price_product` | `product_id, category_name, is_owned, size_qty, size_unit, product_name` | `src_product` plus `synthetic_product_extra` (non-merchandise SKUs and 1 CT cans) | `dev.silver.product_master` (`product_size_description`, `upc_code`) |
| `src_list_price` | `product_id, list_price_usd, start_date, end_date` (end NULL means current) | `synthetic_list_price` | `price_corp` in the store-pricing federated catalog: one row per price with start and end dates |
| `src_price_event` | `event_id, event_type ('C' chain, 'S' store), title, start_date, end_date` | `synthetic_price_event` | `price_event` in the store-pricing catalog |
| `src_price_deal` | `event_id, deal_id, deal_code, buy_qty, discount, sale_price_usd` | `synthetic_price_deal` | `price_deal` plus `price_deal_item` (deal grain) |
| `src_price_deal_item` | `deal_id, product_id` | `synthetic_price_deal_item` | `price_deal_item.ITEM_NBR` is the product_id |
| `src_price_event_center` | `event_id, store_id, is_deleted` | `synthetic_price_event_center` | `price_event_center` |
| `wb_nonmerch_product` (table) | `product_id, reason` | the synthetic NM-* ids | Genie Code lists the rewards membership, email opt-in, box insert and donation SKUs |

Store type comes from `src_store.store_type`. Price figures use Company and Franchise stores only (`price_store_types` in `workbench_config`). Mirror maps CENTER_TYPE as C Company, F Franchise, W Digital, K Licensed. In dev, W/W, K and J are excluded until a merchant confirms what they are.

## Snapshot tables the UI reads

### `wb_category_snap` (exists)
`category_name, division_name, net52, net_prior, growth_pct, our_share_pct, our_growth_pct, other_growth_pct, growth_ok, split_ok, opportunity, net_rank, growth_rank, chart_categories`, plus the ranking inputs `owned_net52_usd, owned_prior_usd, other_net52_usd, other_prior_usd, other_units52, other_units_prior, our_share_prior_pct, share_change_pts`. `opportunity` keeps the v1 fixed-threshold meaning for v1 only; v2 uses `wb_category_rank_snap`. Net figures are USD. `net52` and `net_prior` keep their v1 names, because Genie examples and v1 use them.
- **Home:** chart and tiles.
- **Room:** KPIs.

### `wb_category_price_snap` (new)
| Column | Meaning |
|---|---|
| `category_name` | key |
| `basis` | `per_count`, `per_serving` or `per_100g`: the basis covering the most units in the category |
| `basis_label` | per count, per serving, per 100 g |
| `gnc_median_usd_per_basis`, `other_median_usd_per_basis` | median price paid per basis, on clean paid lines |
| `gnc_units_on_basis`, `other_units_on_basis` | units behind each median |
| `gnc_units_total`, `other_units_total` | all clean paid units in the category |
| `gnc_basis_coverage_pct`, `other_basis_coverage_pct` | share of units with that basis |
| `price_index_gnc_vs_other` | GNC median divided by other median, times 100 |
| `gnc_below_list_pct`, `other_below_list_pct` | share of units sold under the list price on the day (lines with a list price above $0 only) |
| `gnc_list_units`, `other_list_units` | units behind the below-list shares |
| `price_ok`, `reason_if_not_ok` | false when either side is under `price_min_coverage_pct` or under `price_min_units` |

- **Home:** tiles.
- **Room:** price strip and KPI.
- **Why?** popover.

### `wb_pair_price_snap` (new)
| Column | Meaning |
|---|---|
| `pair_id, tp_product_id, own_product_id` | keys |
| `basis` | shared basis, or `per_item` when the two products have different bases |
| `tp_usd_per_basis, own_usd_per_basis` | median price paid |
| `tp_units, own_units` | clean paid units, 52 weeks |
| `tp_margin_pct, own_margin_pct, margin_pts` | margin on paid lines. NULL when either side has no cost |
| `price_ok` | both sides at or above `price_pair_min_units` |

Shown in the price and margin rows of the swap card.

### `wb_gap_deals_snap` (new)
| Column | Meaning |
|---|---|
| `category_name, product_id` | the other-brand product on deal |
| `event_id, deal_code, deal_kind_inferred` | the kind is labelled inferred in the UI |
| `scope ('chain' or 'store'), stores_n` | where the deal runs |
| `start_date, end_date` | NULL end means it has no end date |
| `depth_text` | the deal in words |
| `active_on_asof` | true when the deal runs on the as-of date |

Filtered out before the snapshot: killed and TEST events, items missing from the product master, bad dates, and GNC-brand items.
- **Room:** deals in the price strip.
- **Gap card:** deals.

### `wb_lot_plan_snap` (new; replaces `wb_lots` for v2)
| Column | Meaning |
|---|---|
| `lot_key, lot_number (nullable)` | key; a lot can have no number |
| `product_id, product_name, category_name, dc_name` | |
| `on_hand_units, units_per_wk, days_to_expiry, days_on_hand_here, units_unsold_at_expiry` | units_per_wk is the lot's share of DC pace, units per week |
| `suggested_action ('Transfer' or 'Mark down'), markdown_pct` | |
| `target_dc, target_units_per_wk, target_on_hand_units, target_days_to_clear` | set only for Transfer |
| `best_dc, best_days_to_clear` | fastest centre checked, even when it fails |
| `transit_days` | |
| `centres_json` | every centre checked, with pace, own stock, days to clear and ok |
| `reason_text` | |

Rule, defined once in `v_lot_plan`: Transfer only when the target's days to clear its own stock plus the lot are no more than days to expiry minus transit days. Otherwise Mark down.

Shown on the lot card and its Evidence.

### `wb_value_snap` (new)
| Column | Meaning |
|---|---|
| `item_key ('swap:<tp id>', 'gap:<tp id>', 'lot:<lot key>'), item_kind, category_name` | keys |
| `units_per_month` | other-brand units a month (swap, gap) |
| `capture_rate` | config `value_capture_rate`, 0.20 |
| `est_units_to_gnc_per_month` | swap only |
| `units_unsold_at_expiry` | lot only |
| `value_units` | the number each card shows and sorts by |

Used for card values, the tray and sort order.

### `wb_category_rank_snap` (new; replaced 2026-12-08)
One ranked list drives the home brief, the chart highlights, the Start here tiles, the room order and Present mode. Built by `wb_rank_scored`, which reads only `wb_rank_input` and `wb_rank_cfg` (so `scripts/test_rank.py` can run the same SQL on fixed data shapes).

| Column | Meaning |
|---|---|
| `category_name` | key |
| `eligible` | growth and split checks pass and prior-year net sales are at least `split_min_prior`. A category that is not eligible never ranks |
| `other_gain_usd`, `other_gain_units` | other-brand net sales (USD) and units, last 52 weeks minus the 52 weeks before. Same sales basis as the chart (`wb_category`) |
| `share_change_pts` | GNC share this year minus last year, points |
| `gaining_share` | `share_change_pts` above `rank_share_gain_pts` |
| `score_usd` | `other_gain_usd`, times `rank_share_gain_weight` when `gaining_share`. NULL when not eligible or no gain |
| `rank_value` | rank by `score_usd` (ties broken by name). NULL when `score_usd` is NULL |
| `pick_rank`, `focus` | the top `rank_top_n` by score; `focus` is true for a pick |
| `in_zone` | growing (above 0%), growth at or above `zone_growth_min_pct` and GNC share below `zone_share_max_pct` |
| `pick_outside_zone` | a pick that is not in the zone (labelled on the tile) |
| `on_chart` | drawn on the chart: top `chart_categories` by sales that pass the checks, plus every pick |
| `zone_mode`, `zone_growth_min_pct`, `zone_share_max_pct` | relative: sales-weighted medians of eligible categories. fixed: `opp_growth_min`, `opp_share_max` |
| `n_eligible`, `n_growing`, `n_zone`, `top_n` | counts for the copy |
| `other_units_per_month_at_stake, swaps_n, gaps_n, lots_n` | decisions waiting |

The zone is context only. Picks are ordered by score wherever they sit, because the zone edge moves with the data and zone-first ordering let a small category inside it outrank a much larger growth opportunity just outside it.

Assertions: A25 (the home brief names pick 1), A26 (picks are eligible and on the chart), A27 (no ties or gaps in rank and pick numbers), A28 (nothing below base is ranked).

### `wb_pair_price_named_snap` (new, for Genie)
The pair price with product names, fit and the comparison already rounded: `category_name, other_brand_product, other_brand, gnc_product, fit, price_basis, other_brand_usd_per_basis, gnc_usd_per_basis, gnc_price_vs_other_pct, other_brand_margin_pct, gnc_margin_pct, gnc_margin_vs_other_pts, other_brand_paid_units_52wk, gnc_paid_units_52wk, enough_units_for_price`. No ids or judge scores. The Genie space reads the view `wb_pair_price_named`.

### `wb_brief_snap` (new)
| Column | Meaning |
|---|---|
| `scope_key` | `home` or the category name |
| `do_first_text` | |
| `segments_json` | array of `{t:'text', v}` and `{t:'claim', why, v}` |
| `suggested_json` | suggested questions |
| `built_at, asof_date` | |

Every number in a brief comes from a column above. The brief has no free-typed figures. Assertion A20 checks every claim resolves and names a category in the snapshot.

### `wb_swaps_snap`, `wb_opportunity_products_snap`, `wb_opportunity_candidates_snap`, `wb_cancel_mix_snap` (exist)
Unchanged. The swap card's attribute rows are form, size, need and price band from `wb_swaps_snap`, plus the price and margin rows from `wb_pair_price_snap`.

### `wb_kpi_snap` (exists)
Unchanged. `asof` drives the "Sales: 52 weeks to" line.

## Lakebase decisions (schema `app`)
- Unchanged tables: `review_pair`, `development_shortlist` (gap decisions use `opp_key = 'prod:<tp id>'`) and `proposed_action`.
- Decisions are append-only. Undo writes a new row with decision `undo`, and the latest row per key wins, so the log keeps both.
- New table `app.handoff_note`, for actions taken from a Genie answer: `note_id, scope_key, owner_team, text, source ('genie'), who, created_at, undone_at`.
- Hand-off owner teams are fixed in the app: Space planning, Product development, DC operations. Due dates are labelled placeholders until Rachel's team confirms them.

## Config keys (`workbench_config`, add-only)
| Key | Default | Meaning |
|---|---|---|
| `price_min_coverage_pct` | 30 | minimum basis coverage on each side |
| `price_min_units` | 1000 | minimum units on basis on each side |
| `price_pair_min_units` | 50 | minimum units on each side of a pair |
| `price_outlier_x` | 3 | a line is dropped when its price per unit is more than this multiple, or less than its inverse, of the product's median |
| `price_store_types` | Company,Franchise | store types counted in price figures |
| `value_capture_rate` | 0.20 | share of shoppers assumed to switch |
| `lot_transit_days` | 5 | days a transfer spends in transit |
| `rank_zone_mode` | relative | relative (sales-weighted medians) or fixed (`opp_growth_min`, `opp_share_max`) |
| `rank_top_n` | 3 | picks highlighted and shown as tiles |
| `rank_share_gain_pts` | 2 | GNC share rising more than this many points marks a category as already gaining |
| `rank_share_gain_weight` | 0.5 | rank weight for a category already gaining share |
