# Executive Genie benchmarks

Workspace: gnc-exec-mirror (synthetic data, as-of 2026-11-22). Last complete month: October 2026.
Each question was asked in a fresh Genie conversation through the conversation API (`databricks genie start-conversation`). Expected values come from my own SQL on the metric views and tables, not from the Genie SQL.

## Spaces and dashboard

| Asset | Id | Link |
|---|---|---|
| Merchandising: Brands & Inventory | 01f1ec517a4812ea8f835c8175e1c305 | /genie/rooms/01f1ec517a4812ea8f835c8175e1c305 |
| Growth: Channels & Customers | 01f1ec517b311907afed06c3435498bd | /genie/rooms/01f1ec517b311907afed06c3435498bd |
| Finance: Net Sales Bridge | 01f1ec517c041022abfe7a8bc8f61753 | /genie/rooms/01f1ec517c041022abfe7a8bc8f61753 |
| GNC Executive Self-Service (dashboard) | 01f1ec51eaa01cd38bb3f5ae7bc8dbc6 | /dashboardsv3/01f1ec51eaa01cd38bb3f5ae7bc8dbc6/published |

Host: https://<workspace-host>

## Results (final pass, final configs)

Correct = the answer's numbers and answer match the expected values below. Format slips are listed separately.

### Merchandising (8 of 8 correct)

| # | Question | Expected | Genie answer (summary) | Correct | Fix made |
|---|---|---|---|---|---|
| M1 | Which GNC-owned products are gaining the most sales momentum versus last year? | Top 4 are GLP-1 companion products: Total Lean Satiety Shake 90 ct +84%, Total Lean Muscle Preserve 30 ct +80%, Pro Performance Lean Hydration Mix 60 ct +79%, Total Lean Protein + Fiber 60 ct +74%. 5th: Psyllium Husk 30 ct +25%. Products with at least $100K last-13-week sales. | Same top products and percentages. | Y | Ranking rule (at least $100K) in instructions and examples |
| M2 | Which need states are growing fastest over the last 13 weeks? | GLP-1 companion +81% ($3.6M vs $2.0M), Digestive & fibre +27%, Hydration +19%, Protein +16%, Performance +13% | Same values in the final pass. The pass before the targeted rerun said Hydration +20%. | Y | Round-from-value rule and a rule to check each rounded figure |
| M3 | Where is cover running low for GLP-1 companion products? | Current cover (merch_store_cover): Southwest 50.3% (89 of 177 pairs under 3 weeks), California 34.0% (162 of 477), every other region 4.5% or lower | Southwest and California, with the pair counts. | Y | Run 1 answered with the New Year readiness measure. Added cover rule: current cover = merch_store_cover; New Year at-risk = mv_new_year_readiness. |
| M4 | Which stores need replenishment for GNC Total Lean Muscle Preserve 30 ct? | 46 store-product pairs under 3 weeks cover, 24 at zero cover; California 16, Southwest 9 | 46 entries, 24 at zero cover, Company and Franchise both listed. | Y | Run 1 said Southwest 8 (miscounted by eye). Added count-by-region example and rule to count in SQL. |
| M5 | Are GNC-owned products growing faster than third-party products? | Product level: GNC-owned +20%, third-party +24% (220 vs 167 products) | No; third-party faster at product level. | Y | None needed. Note in Caveats. |
| M6 | Which regions have GLP-1 companion stores at risk for the New Year season? | Southwest 66.7% of pairs (12 of 18), California 44.7% (21 of 47), other 10 regions 0% | Same. | Y | Run 1 called pairs "stores" and asked an unneeded clarifying question about exact vs partial match. Fixed with pairs wording and exact need-state values. |
| M7 | What share of sales is GNC-owned in each category this year? | Multivitamins 88.5%, Single Vitamins & Minerals 75.6%, Creatine 60.1%, Protein Powder 18.6%, Healthy Snacks 9.9% (lowest) | Same. | Y | None needed |
| M8 | How do you know the momentum numbers are right? | Momentum definition in one line, then A03 (net sales) and the need-state assumptions A06, A07, A08 (all Needs decision) | Definition first, then the assumptions and owners. | Y | Run 1 gave no momentum definition. Added definition-first rule. |

### Growth (8 of 8 correct)

| # | Question | Expected | Genie answer (summary) | Correct | Fix made |
|---|---|---|---|---|---|
| G1 | Which channels contributed most to sales growth over the last 13 weeks? | Web +$3.38M (+64%, 57% of growth); Store +$2.17M (+9%, 36%); Marketplace +$0.43M (+38%, 7%). Total +$5.98M (+20%). | Same. | Y | None needed |
| G2 | How much of that growth came from new versus returning customers? | Identified customers, Sep to Nov 2026 vs 2025: returning about $2.3M (73%), new about $0.86M (27%) | Same, with the all-channel split. | Y | Run 1 gave per-channel splits (also correct) |
| G3 | Which customer groups drove web growth? | Web: returning +$2.0M (77%), new +$0.6M (23%), reactivated +$10K | Same. | Y | Run 1 returned zero growth in every group (mixed both years into one total). Added two-window growth example and rule. |
| G4 | How many new customers did web bring each month in 2026 compared with 2025? | Jan 3,694 vs 1,438; Feb 4,534 vs 1,239; Mar 4,396 vs 1,187; Oct 4,450 vs 1,073; Nov 4,302 vs 1,096 (November to 22 Nov) | Same. | Y | None needed |
| G5 | How many new web customers in September to November 2026, compared with last year? | 12,532 vs 3,265, about 3.8x. (The brief expected about 3.5x. The data gives 3.8x.) | 12,532 vs 3,265, 3.8x. | Y | Run 3 read the range as Sep 2025 to Nov 2026 and returned 4,411 vs 44,762 (wrong). Added named-period rule (explicit month lists) and a two-period example. Two reruns correct; final pass correct. |
| G6 | Do stores grow mainly from new or returning customers over the last 13 weeks? | Identified store customers: new +$213K (71% of growth), returning +$85K (28%), reactivated +$0.6K. This contradicts the brief's expectation that stores grow mostly from returning customers. | New-led, with the same figures. | Y | Run 1 answered with shares of sales, not growth. Fixed by the growth-by-status rule and two-window example. |
| G7 | How many New Year 2026 newcomers have not come back, and how many are in the holdout? | 5,259 members, 568 in holdout (10.8%), 3,945 reachable (consented, not in holdout) | 5,259 and 568, holdout about 11%. | Y | None needed |
| G8 | How do you know the new customer numbers are right? | Definition in one line (first purchase ever, counted once), owner Growth, A12 (Synthetic in demo), A13 | Definition first, then A12 with owner and open item. | Y | Run 1 cited A12 without the definition. Added definition-first rule. |

### Finance (8 of 8 correct; one format slip)

| # | Question | Expected | Genie answer (summary) | Correct | Fix made |
|---|---|---|---|---|---|
| F1 | What explains the change in net sales from September to October 2026? | Sep to Oct, in $K: gross 13,328 to 14,081 (+753); discounts 1,178 to 1,476 (+298); returns 229 to 256 (+27 on rounded levels, exact +26.5); net 11,921 to 12,349 (+428). Discount rate 8.8% to 10.5%, return rate 1.9% to 2.0%. | Same bridge; each change adds to the net change (753 - 298 - 27 = 428). | Y | Run 1 showed returns +$26K, so the bridge did not add up. Added displayed-levels convention (levels rounded, changes are differences of the rounded levels). |
| F2 | Which channel had the largest change in net sales? | Store +$410K (exact +$409,614.49); Marketplace +$24K; Web -$5K | Store, $410K. A parenthesis also shows the exact $409,614.49. | Y (format slip) | Run 1 showed cents. Added number-format rules and examples; the parenthesis still appears in the final pass. |
| F3 | What was the web discount rate in September and in October 2026? | 10.0% to 17.0% (exact 9.99% to 16.98%) | Same, +7.0 points. | Y | Run 1 ended with an unrequested offer. Added no-offer rule. |
| F4 | Which web categories drove the increase in discounts? | Protein Powder +$34K, Pre Workout / Nitric Oxide +$29K, Satiety & GLP-1 Companions +$28K, Creatine +$18K. All 19 categories rose. | Same. | Y | None needed |
| F5 | How did returns change by channel? | Marketplace $20.9K to $39.2K (+$18K; rate 3.9% to 6.8%); Store $133.5K to $143.1K (+$10K); Web $75.0K to $73.7K (-$1K) | Same. | Y | None needed |
| F6 | How do company and franchise stores compare on net sales change? | Franchise +$228K ($4.95M to $5.17M); Company +$178K ($3.37M to $3.55M); Other store type +$4K (unexplained in data) | Franchise +$228K, Company +$178K, franchise about $50K more. | Y | None needed |
| F7 | Show discount rate by channel for October 2026. | Web 17.0%, Store 8.3%, Marketplace 8.2% | Same. | Y | None needed |
| F8 | How do you know the net sales bridge adds up? | Gross 680.1M less discounts 59.1M less returns 11.0M equals net 609.9M; bridge gap 0.00; A03 Needs decision | Same, gap $0, A03 owner and open items. | Y | Run 1 and 2 showed cents; format rule added. |

## Run history

| Run | What changed | Result |
|---|---|---|
| 1 | Initial configs, instructions as drafted | 3 wrong answers (G3, G6 answered with zero or share-of-sales growth; F1 bridge did not add up). About 8 partial: M3 measure choice, M4 Southwest count (8, actual 9), M6 pairs called stores plus an unneeded question, M8 and G8 no definition, F2 and F8 cents, F3 offer |
| 2 | Fixes: cover measure rule, pairs wording, exact need-state values, growth two-window rule and example, definition-first rule, bridge convention, no-cents rule, no-offer rule | G3 and G6 correct. G5 regressed: Genie read the range as Sep 2025 to Nov 2026. 6 answers had offer-style text blocks |
| 3 | No-offer rule for all spaces; cross-year rule and two-period example | G5 still wrong (returned 4,411 vs 44,762 and 10.1x). 2 offer-style blocks |
| 3b | Named-period rule (explicit month lists) | G5 correct in 2 of 2 reruns (12,532 vs 3,265) |
| 4 | Full pass on those configs | Failures: M2 Hydration said +20% (correct +19%), M8 gave no momentum definition. F2 and F8 showed cents |
| 4b | Count-by-region example, round-from-value rule, momentum definition-first, number-format examples (targeted rerun of M2, M8, F2, F8) | All four correct; F8 now shows $680.1M, not cents |
| Final | Full pass on final configs | 24 of 24 correct on content. One format slip (F2 has the exact $409,614.49 in a parenthesis). 4 answers carry a separate offer-style text block (F5, G4, M1, M2) |

Run-to-run variation is real: a few answers changed wording between runs, and the offer-style blocks come and go.

## Caveats and data findings

- **Customer growth is month-grain.** `mv_customer_growth` has no day dimension, so "last 13 weeks" for customers is September to November, with November month-to-date through 22 Nov. The brief's 3.5x web multiple is 3.8x on this window (12,532 vs 3,265). Year-to-date it is about 3.2x (44,762 vs 13,800 for January to November).
- **Store growth is not returning-led in identified data.** Identified store customer sales grew about $0.30M, of which about $0.21M was new customers. Total store net sales grew about $2.17M, so most store growth is outside identified (loyalty-linked) customers. This contradicts the brief's expectation.
- **Owned-brand momentum is not GLP-1 specific.** GNC-owned GLP-1 companion momentum is +81%, but third-party GLP-1 companion momentum is +82%. At product level (products sold in at least 20 stores), GNC-owned products grow +20% and third-party +24%.
- **Low cover is concentrated in Southwest and California only for GLP-1 companions.** Across all other need states, about 58 to 62% of store-product pairs are under 3 weeks of cover, with average cover about 3.3 weeks. Cover pressure is broad outside GLP-1 companions, which the executive story should not omit.
- **Readiness and current cover give different totals.** `mv_new_year_readiness` (expected New Year units) gives Southwest 66.7% and California 44.7% at risk for GLP-1 companions. `merch_store_cover` (current 8-week sales) gives Southwest 50.3% and California 34.0% under 3 weeks. Same pattern, different measure. The Genie now names which one it used.
- **Store Type includes "Other".** The Store channel has an "Other" store type (about $0.25M a month) that the data does not explain. The Genie says so when asked.
- **Definition conflict for the New Year season.** The glossary says the season runs to about 7 March; assumption A09 says the week starting 1 March. Not changed (sql/ files are out of scope). Needs a decision.
- **Two return rates.** mv_sales Return Rate = returns / gross sales. mv_gross_to_net Return Rate = returns / sales after discounts. The Finance space states which one it uses.
- **Audience holdout** is 10.8% for the newcomers segment, close to the designed 10%.

## Build notes

- Genie spaces: `genie/exec_merchandising.json`, `genie/exec_growth.json`, `genie/exec_finance.json`, deployed with `scripts/deploy_genie.py --only <name>` so the three existing spaces were not touched.
- Dashboard: `dashboards/exec_self_service.lvdash.json` (16 datasets, 4 pages, 35 widgets), created with `scripts/deploy_dashboard.py --source ... --display-name "GNC Executive Self-Service" --apply`. The existing New Year Readiness dashboard was not modified. All 16 dataset queries were run and succeed.
- The render and deploy scripts take a `--source` option (default unchanged).
- Not done: visual check of the dashboard in a browser (the browser MCP servers did not connect). Widget specs were accepted by the API, but layout and rendering are unverified.
- Dashboards cannot attach a Genie space through the Lakeview JSON used here. Each exec page links to its Genie space from the header text instead.
