# Workbench v2 (option B): mirror test report, 2026-12-07

Option B (category room with Genie built in) is built into `apps/workbench-appkit` and deployed to the mirror app `assortment-workbench-v2`. v1 is still reachable at `?v=1`.

- Screenshots are in `private/v2-shots/` (git-ignored).
- Every figure below is mirror synthetic data.

## Data build (mirror)

| Step | File | Result |
|---|---|---|
| Synthetic price data with bad rows | `sql/mirror/70_price_synthetic.sql`, then `scripts/comment_synthetic.py` | 17 statements; every synthetic_* table and column is commented SYNTHETIC |
| Pipeline changes | changed statements of `60_workbench.sql`, then the full `65_workbench_app.sql` | ok |
| Price, deals, lot plan, value, briefs | `sql/core/70_workbench_price.sql` | 16 statements |
| Assertions | `sql/core/69_workbench_assertions.sql` | 0 block rows, 0 warnings |
| Snapshots | `sql/core/68_workbench_snapshot.sql` (opens with the assertion gate) | 19 tables |

Bad rows planted and handled:

| Bad row | How it is handled |
|---|---|
| 213K zero-price non-merchandise lines and 260K BOGO free units | Excluded from price |
| 39K wholesale or licensed store lines | Excluded |
| 4K lines at 100x price | Dropped by the 3x median rule |
| 8K negative-price sale lines | Excluded |
| 7K single-can lines | No per-count basis |
| $0 list prices and mid-year list changes | List price taken as of the sale date |
| 38 killed or TEST events, 19 never-ending store events, 19 events that end before they start, 19 deal items missing from the master, 19 GNC-brand deals | Dropped before the app. Evidence mode shows the counts |

Assertion proofs (`scripts/prove_assertions.py`): each v1 bug is reintroduced in a scratch SELECT, and the matching predicate catches it.

| ID | Reintroduced bug | Rows caught |
|---|---|---|
| A11b | v1 lot rule (Transfer whenever another DC has less cover) | 128 |
| A12b | Markdown carrying a transfer target | 128 |
| A17 | Category price shown regardless of coverage | 2 |
| A18 | Deals read with no filters | 95 |
| A21 | Naive price over all sale lines | 1.68M |
| A05 | Form rule matching exact dev category names | 27 |
| A15 | As-of date taken as the latest line (a partial day) | 1 |
| A20 | A brief claim with an unknown Why? key | 1 |
| A22 | Missing value on a card | 1 |

Real bugs found and fixed during the build:
- **A05:** the form rule matched exact category names (Beverages), so mirror names fell through to Capsule.
- **A15:** the as-of date landed on a partial last day.
- **A24:** gaps included products that already have a swap. `wb_opportunity_products` holds every top other-brand seller, and the gap flag was ignored.
- **Price basis:** the basis was picked by total units, which hid our side. It is now picked to cover the most of the thinner side.

## Browser tests against the deployed mirror app
Run in headless Chrome over CDP with a workspace OAuth token.

| Check | Result |
|---|---|
| Load | Home ready in about 2 s cold and about 1.3 s warm. Evidence footer reports 2.4 to 2.7 s for all 16 snapshot tables |
| Console and network | No errors or warnings, and no HTTP status of 400 or above, across all runs |
| Screens at 1600x900 and 1280x800 | Home, zoomed chart, room (Beverages, Protein Powder), queues (swaps, lots), hand-off, Evidence. No overlaps after fixes |
| Present path, timed | Room open 1.5 s, Why? and Ask Genie why 2.9 s, Genie answer at 43.8 s, approve swap 48 s, lot decision 51 s, hand-off 53 s. The step bar drops the gap step when the top category has no gap |
| Live Genie from Why? | Answered in about 40 s with 3 Genie-suggested follow-ups and an Add to the hand-off action |
| Live Genie from a card | Answered in 33 to 50 s with an Approve this swap action. The follow-up chip was answered in 32 to 60 s |
| Decision save | Approve, shortlist and lot decisions write to Lakebase. The hand-off totals update |
| Reload persistence | After a reload the hand-off shows the same rows, with the saved user name |
| Undo | Undo last clears the decision and the tray. After a reload the undone row stays gone; the log keeps both rows |
| Empty states | An empty queue filter, empty sections in a room, and a category with nothing waiting |
| Fixture mode `?fixture=ugly` | Negative growth, a +15,926% outlier capped at "+100% or more", under 1% share, a thin price hidden with its reason, a very long name, a lot with no lot number, a lot with no other DC, a pair with no margin, a gap with no closest product |
| Test rows | All test decisions written after 18:39 UTC were deleted from Lakebase. The one earlier decision (12-02) is kept |

Static checks:
- `tsc -b` passes for client and server.
- `eslint` reports 0 errors and 7 warnings (array-index keys, fast-refresh exports).
- `vitest`: 14 tests pass, covering chart scale and zoom, formatting, the model from fixtures and tray totals.

## Not matching the prototype, and why

| Item | Why |
|---|---|
| Briefs are SQL templates, not a Genie brief job | There are no free-typed figures. A20 checks every claim |
| Swap attribute rows are form, size, need, price and margin | v1 snapshots carry no dose or sweetener attributes. Product attributes are a later addition (label facts) |
| Home Start here value is other-brand units at stake | It is not the estimated gain, because the ranking compares unlike units otherwise |
| Hand-off owners and due dates are labelled placeholders | These need confirming with Rachel's team |
| Prototype-only extras not built | Row actions inside Genie tables, and the scripted chart in answers. Genie's own visualisation is shown instead |
| Added beyond the prototype | Zoom to the shaded zone (the bubbles cluster in mirror data), a load-time and assertions footer in Evidence mode, and fixture mode |

## Known gaps
- Genie cannot answer pair-price questions by product name. `wb_pair_price` is keyed by ids; a view with names would fix it.
- Genie answers take 30 to 60 s and sometimes come back long. The space now has v2 tables, instructions and 2 more examples.
- In mirror data the top category (Beverages) has a thin category price, which the screen states plainly.
- `wb_assertion_summary` takes up to 3 minutes. It runs only at build time.
- The client bundle is 1.2 MB (appkit-ui and charts). It is not split.

## Round 2, 2026-12-08: ranking, chart labels, Genie answers

### What changed
- **Ranking.** One ranked list (`wb_category_rank_snap`) now drives the home brief, the chart highlights, the Start here tiles, the room order and Present mode. Categories rank by growth going to other brands in net sales USD (other-brand sales this year minus last year), with units shown alongside. A category where GNC share is already rising more than 2 points has its weight halved and its tile says so. A category below the prior-year base never ranks.
- **Zone.** The shaded zone is data-relative: growing, growth at or above the sales-weighted median and GNC share below the sales-weighted median (configurable back to fixed thresholds). It is context only. Picks are the top 3 by score wherever they sit, and a pick outside the zone is labelled. The first version picked zone categories first; the shape tests showed that a small category inside the zone could then outrank a much larger opportunity just outside it, so picks now follow the score alone.
- **Mirror result.** Satiety & GLP-1 Companions ranks first (other brands +$4.1M, growth +79%, GNC share 30% and flat), then Protein Powder (+$1.7M) and Pre Workout / Nitric Oxide (+$1.0M, outside the zone, labelled). Beverages & Electrolytes drops to sixth.
- **Chart.** Labels are measured with the page font instead of estimated. A pick that cannot be labelled beside its bubble gets a label stacked in a free column with a leader line. Each red bubble carries its pick number (1 to 3), matching its tile, and picks are drawn on top of grey bubbles. When no category is in the zone, the shading is not drawn and the copy says so.
- **Lead category price.** Satiety GNC powders get serving counts in the mirror synthetic product view, so the lead category shows "about the same per serving". Beverages & Electrolytes stays thin on purpose (29% of other-brand units have a serving count, under the 30% minimum) as the thin-cell ugly case.
- **Genie answers.** The space instructions now ask for two or three plain sentences (70 words at most), the takeaway first, no tables, lists or markdown, short product names after the first mention, no ids, judge scores or column names, rounded figures with the basis, fit and price as separate points (the judge scores fit, not price), and no price figure when the price check fails. Examples were added for pair price (`wb_pair_price_named`), category ranking and price versus share, with rounding in the SQL. The swap card question is now "Is <GNC product> a fair swap for <other product>? Compare the fit, the price paid and the margin."
- **Inline answers.** The room, home and card threads show the answer text only, with the SQL behind Show the SQL. Result tables and Genie charts are not rendered inline. Markdown tables, long hex ids, bold markers and spaced dashes are stripped from the text as a fallback (`client/src/workbench/genieText.ts`).

### Shape tests (`scripts/test_rank.py`, real ranking SQL on fixed data, nothing written)
| Shape | Result | Picks |
|---|---|---|
| Mirror-like (10 categories) | PASS | Satiety (outside zone at this cut), Protein Powder, Pre Workout |
| Dev-like with a +15,926% tiny category below base | PASS: the tiny category is not eligible | Creatine, Beverages & Electrolytes, Protein Powder |
| All categories shrinking | PASS: zone empty, no picks, honest copy | none |
| Only two categories | PASS | both, labelled outside the zone |
| Everything in zone (fixed 0% and 100%) | PASS | top 3 by score |
| Nothing in zone (fast growth only where GNC share is high) | PASS: zone empty, picks by score, labelled | A, B, E |
| Near tie (equal scores) | PASS: broken by name, deterministic | Alpha, Beta, Delta |
| Biggest gain already gaining share (+8 pts) | PASS: down-weighted, labelled | Steady One, Fast Gainer, Small Gap |

Each shape is also saved as a UI fixture (`?fixture=shape-<name>`, loaded on demand) and screenshotted in `private/v2-shots/r2/shape-*.png`.

### Gates and checks
- Assertions A01 to A28: 0 block rows and 0 warnings in the mirror. A25 (brief names pick 1), A26 (picks eligible and on chart), A27 (no ties or gaps), A28 (nothing below base ranked) are new.
- `tsc -b` passes for server and client. `eslint`: 0 errors. `vitest`: 17 tests pass (3 new: compact answer stripping, money and share-change formats, zoom with ranking flags).
- Load: home ready in about 2.5 to 4.8 s from a cold tab; no console errors or HTTP status of 400 or above in any run.
- Screens checked at 1600x900 and 1280x800: home, zoomed chart, Satiety room, Why? popover, Genie answers, Present mode, hand-off, Evidence mode.

### Live Genie questions in the deployed app (as rendered)
| Asked from | Question | Answer as shown | Time |
|---|---|---|---|
| Home chip | Which categories added the most sales for other brands this year? | The biggest other-brand sales gains this year came from Satiety & GLP-1 Companions at $4.1M, followed by Protein Powder at $1.7M and Pre Workout / Nitric Oxide at $1.0M. The top five also include Protein Bars & Shakes at $977K and Fibre & Digestive at $955K, and Satiety & GLP-1 Companions stands out as the clear leader by a wide margin. | 28 s |
| Room, Why? on price, Ask Genie why | In Satiety & GLP-1 Companions, how does the median price paid per serving for GNC brands compare with other brands, and is price why other brands are winning? | Price does not look like the reason other brands are winning in Satiety & GLP-1 Companions. The median price paid per serving is $1.58 for GNC brands versus $1.61 for other brands, so GNC brands are about 2% lower priced, while GNC share is 30% and share change is flat at 0.0 points in a category growing 79%. (after the rounding example; the first run said 30.49%) | 25 s |
| Swap card | Is GNC Pro Performance Lean Hydration Mix Berry 30 SV a fair swap for PureForm Protein + Fiber Support Fruit Punch 30 SV? Compare the fit, the price paid and the margin. | GNC Pro Performance Lean Hydration Mix Berry 30 SV is a close alternative to PureForm Protein + Fiber Support Fruit Punch 30 SV. The GNC product is priced at $1.41 per serving versus $1.61 per serving for PureForm Protein + Fiber Support Fruit Punch 30 SV, which is 12% lower, and the GNC product has a 58% margin versus 46% for PureForm Protein + Fiber Support Fruit Punch 30 SV, a 11-point advantage. | 42 s |
| Gap card | How fast is Vital Peak Muscle Preserve Vanilla 14 SV growing, which GNC products in Satiety & GLP-1 Companions come closest, and what other-brand deals ran on it? | Vital Peak Muscle Preserve Vanilla 14 SV is growing fast, up 76% versus the prior period, with 16,220 units versus 9,191 before. The closest GNC products shown are GNC Pro Performance Protein + Fiber Support Unflavoured 14 SV and GNC Total Lean Lean Hydration Mix Chocolate 14 SV, but both were judged no good match. The other-brand deal shown on Vital Peak was an inferred Multi-buy, 2 for $58.22, running chainwide from 2026-11-16 to 2026-12-26 and active as of the snapshot. | 72 s |
| Lot card | For GNC Total Lean Satiety Shake Berry 1 LB, compare the weekly selling pace and stock at each DC, and say whether any DC can sell lot with no lot number at DC-West before it expires. | DC-West is selling GNC Total Lean Satiety Shake Berry 1 LB at about 26.9 units a week with 946 units on hand. For the no-lot-number inventory at DC-West, it cannot sell through before expiry, and no other DC can clear it in time either. The current pace implies roughly 704 units would still be left at expiry, so markdown is the suggested next step. | 41 s |
| Genie follow-up chip | What is the fit and price comparison for swaps involving GNC Pro Performance Lean Hydration Mix Berry 30 SV with other similar products? | GNC Pro Performance Lean Hydration Mix Berry 30 SV is a close alternative to both similar products shown. Versus PureForm Protein + Fiber Support Fruit Punch 30 SV, GNC is $1.41 per serving versus $1.61, so about 12% lower; versus Vital Peak Protein + Fiber Support Vanilla 30 SV, GNC is $1.41 versus $0.77, so about 83% higher. In both swaps, GNC carries a higher margin at 58% versus 46%, a gap of 11 points. | 41 s |

No answer rendered a table (0 tables, SQL disclosure present in each). Direct API probes of the same space: the thin Beverages price question now says the price check failed and points to pair prices instead of quoting a figure; the pasted pair-price question is now answered in plain text with fit and price kept apart.

### Present path and decisions
- Present path, timed in the deployed app: home 3.3 s, room open 4.0 s, Why? and Ask Genie why (answer from this session's cache) 4.5 s, approve swap, shortlist gap and mark down a lot by 9 s, hand-off at 11.5 s. With a live Genie answer the path adds 25 to 45 s.
- Hand-off grouped the three decisions under Space planning, Product development and DC operations with totals; Undo on each cleared them, and after a reload only the earlier 12-02 decision remains.
- Test rows: the six rows this run wrote (three decisions and three undo rows, 17:28 to 17:31 UTC) were deleted from Lakebase. The 12-02 decision is kept.

### Known gaps after round 2
- Genie still sometimes repeats full product names, writes one decimal (12.3 units a week) or opens with a clarifying question. The instructions and examples reduce it; they do not guarantee it. Answer time is 25 to 72 s.
- Answers cached in a browser session before the instruction change show the old wording until the session ends (sessionStorage cache).
- The relative zone moves with the data: a category sitting at the median growth or share can fall in or out between refreshes. Picks do not depend on it.
- The ranking uses net sales on the sales pipeline basis (`wb_category`), not paid lines: paid lines cover 52 weeks only and have no prior year. The Evidence line states the price-mix caveat.
- Satiety serving counts in the mirror are synthetic (about 30 g a serving).
- The Present step bar resets when the page is reloaded mid-path.
