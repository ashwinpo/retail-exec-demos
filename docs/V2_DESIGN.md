# Workbench v2: design

Companion to `V2_GROUNDWORK.md`, which covers the v1 bugs, prevention rules, assertions and the screen audit. This doc covers what v2 is for, how it should feel, and how it is built. There are no customer figures here; examples use placeholders.

## 1. The problem in one line

v1 shows a merchant where GNC brands are losing, then asks them to read their way to a decision. It reads as a report because:
- the decision is at the bottom of the page;
- the value of a decision is never stated;
- Genie sits in a side drawer you have to think to open.

## 2. Who it is for, and what they need

| | Executive in the session (6 minutes) | Category manager or analyst (daily) |
|---|---|---|
| Arrives with | What is on my mind: comp sales, margin, GNC-brand share, write-offs | A category, and a list to clear |
| Needs to see | Where we are losing, what it is worth, what to do this week | The evidence, and enough of it to be accountable for the call |
| Success | "I could make three calls in two minutes and I know what happens next" | "I cleared my queue and can defend every decision" |
| Hates | Reading, charts that need explaining, numbers with no unit | Clicking through 70 items one by one, answers with no source |

Both care about the same objects:
- a **category**;
- a **swap**: a top other-brand product where one of ours could serve the shopper;
- a **gap**: a top seller with no fair GNC alternative;
- a **lot**: stock at risk of expiring unsold.

## 3. Design principles
1. **Every screen answers four questions, in this order:**
   - What should I do?
   - What is it worth?
   - How sure are we?
   - What happens after I say yes?
2. **Decide where you read.** The decision control is always in view, next to the thing it decides. It is never below the fold.
3. **Genie is the voice of the app, not a feature of it.** Every object opens with a short Genie brief. Every number can answer "why?". Every answer can become an action.
4. **Outcomes are the product.** Decisions collect into a visible tally of value. The session ends on a hand-off: who does what, by when, and what we will measure.
5. **Honest numbers.**
   - Units in every label.
   - A base behind every ratio.
   - Estimates are labelled as estimates, with their assumption shown.
   - Thin data is hidden, and the screen says why.
   - Dev data is directional, and says so.
6. **One path, two depths.** Present mode for the executive: large type, evidence hidden, the guided path. Evidence mode for the analyst: sources, SQL, judge scores, full mixes.

## 4. Three directions considered

**A. Genie-first (conversation with action cards).**
- A chat canvas is the home screen. Answers render as cards with action buttons.
- Strongest "AI" feel.
- But it depends on Genie latency, which is about 30 to 45 seconds per answer. It is hard to make a 6-minute path reliable, and it repeats what the Genie segment of the session already shows.

**B. Queue-first (v1, fixed).**
- Keep three queues and fix the layout, the price and the copy.
- Lowest risk.
- It still reads as a report, and Genie stays bolted on.

**C. Category room with an embedded Genie (recommended).**
- The category becomes the hub.
- Home ranks the three categories most worth acting on, by value.
- Opening one shows a single room: the Genie brief, growth and price ours vs others, and that category's swaps, gaps and lots as decision cards.
- Decisions go into a tray with a running value.
- The session ends on a hand-off summary.
- Genie appears in three places:
  - pre-answered briefs, which load instantly;
  - why? on any number;
  - live follow-ups in the room, whose answers carry action buttons.
- The queues stay available as the analyst's bulk view.

Why C:
- It keeps the session's flow: ask Genie, then act.
- It removes the dependence on live latency for the scripted path.
- It answers Anshuman's "still a report" point by making the room about decisions and value.

## 5. Concept C in detail

### 5.1 Information architecture
```
Home (Where to act)
 ├─ Category room  ×N        ← the demo path lives here
 │    ├─ Swap card → decide
 │    ├─ Gap card  → decide
 │    └─ Lot card  → decide
 ├─ Queues (Swaps | Gaps | Lots)   ← analyst bulk view, same cards
 └─ Decision tray → Hand-off
Genie: brief on every object · "why?" on every number · live thread per room
```

### 5.2 Home: Where to act
- **Genie brief** of 2 to 3 sentences, pre-answered and time-stamped ("Genie, 06:00 today"). It covers where growth is, where GNC brands are smallest, and the one thing to look at first. Each claim links to its number.
- **Start here**: three category tiles ranked by value at stake. Each tile shows:
  - category growth;
  - GNC share;
  - price per unit, ours vs others;
  - the count of decisions waiting;
  - one value line ("about N units a month go to other brands where we have a fair alternative").
- **The chart**: Most growing categories are where GNC brands are smallest.
  - A zoomed axis, true-area bubbles and inline labels.
  - Selecting a bubble selects its tile.
  - Price per unit is in the tooltip.
- **Queue strip**: three compact counts with value. No explainer cards; an info popover explains how decisions are recorded.

### 5.3 Category room
- **Header**: the category name, three KPIs (growth, our share, price index) and an "Ask about this category" field. That field is the live Genie thread, scoped to this room.
- **Genie brief**, pre-answered:
  - what is happening here;
  - what is driving it, for example other-brand growth or deals running;
  - what we suggest, for example "Two swaps are strong. One gap needs development".
  - Follow-up chips under it come from Genie's suggested questions.
- **Price strip**: median price per unit, ours vs others; how far below list each side sells; active other-brand deals (count, deepest deal, end date). This is where the truth lands: we are not more expensive, so this is a visibility and assortment problem.
- **Decision cards**: swaps, then gaps, then lots, sorted by value. Each card:
  - the question in plain words: "Can GNC Product X serve shoppers buying Brand Y?";
  - the AI reason in one sentence, and what to check;
  - a value chip: "about N units a month at stake · est. margin uplift M points";
  - price per unit, ours vs theirs;
  - **Approve, Reject (with a reason) and Why?** on the card itself;
  - Expand reveals the evidence: attributes side by side, trend, cancel themes (top 3), judge score (Evidence mode only).
- **Live thread**: answers render inline in the room, not in a drawer. A table answer gets row actions: Add to review, Shortlist as gap, Open product. Asking becomes acting.

### 5.4 Why? on any number
Click a number to open a popover with:
- one plain sentence on how it is computed;
- the base behind it ("from N paid sale lines, 52 weeks to the as-of date");
- the source table;
- in Evidence mode, the SQL;
- "Ask Genie about this", which opens the room thread pre-filled.

The common numbers are answered from precomputed copy, so the popover is instant. Live Genie is used only when asked.

### 5.5 Decision tray and hand-off
- A slim tray along the bottom edge appears after the first decision: "3 decisions · est. +N units a month to GNC brands · N units saved from expiry". Undo works there for the last action.
- **Hand-off** replaces Activity. It is grouped by owner:
  - space planning gets the approved swaps for planogram;
  - Growth gets audiences for approved swaps in Bloomreach;
  - product development gets the shortlisted gaps;
  - the DC team gets transfers and markdowns.
- Each group shows what is sent, who owns it, the date, and the measure we will track with its baseline (for example, GNC share of the category, weekly, baseline N%).
- This is where outcomes become clear. It is also the final screen of the demo.

### 5.6 Present mode and Evidence mode
- **Present:**
  - type 10% larger;
  - evidence chips hidden;
  - the scripted category pinned first;
  - a small step hint ("next: approve the first swap");
  - Genie briefs only, so there are no live waits on the critical path.
- **Evidence:** source chips, SQL, judge scores, full cancel mix, assumptions panel.

### 5.7 Value model (must stay honest)
- **Swap value:** other-brand units per month × an assumed capture rate (config, default 20%), plus the margin index difference.
  - Shown as "est." with the capture rate visible in the assumptions popover.
  - Not shown when the base is below the minimum.
- **Gap value:** other-brand units per month in the space with no fair alternative.
- **Lot value:** units projected unsold before expiry, plus cost at risk where unit cost exists.
- **No dollar revenue claims on dev data.** Units and margin points only, unless Ram approves a dollar view.

### 5.8 Genie, technically
- **Pre-answered briefs.** A notebook job asks the Genie space each brief question (home, and one per chart category) through the Genie conversation API. It stores the answer text, the SQL, a small result and the suggested questions in a table.
  - The table is `genie_brief` in the app schema.
  - The job runs after the snapshot build, so briefs and numbers come from the same data.
  - It runs as the deploying user, so the API rate limit is fine for about 15 questions.
- **Live thread.** The AppKit genie plugin, already in use, sends messages, fetches conversations, query results and visualizations, and returns suggested questions. Answers render with our own components. Table answers that contain product ids get row actions.
- **Waiting is designed for.** Show the steps Genie reports, plus an expected wait. The page stays usable while Genie works.

### 5.9 Build constraints (customer dev has no npm registry)
- The app is built here and shipped as a prebuilt bundle: the `apps/workbench-appkit-standalone` folder, made by `scripts/build_standalone.sh`, with esbuild and a vendored server.
- Any library can be used if it bundles. No runtime CDN: the CSP is `script-src 'self'`, so fonts and icons are bundled too.
- Genie Code only copies the folder and redeploys. It never edits built files. All fixes come back through the source repo.
- Keep the bundle lean: no charting library unless it earns its weight, because the current hand-built SVG charts are fine. Animation through CSS, not a motion library.

## 6. What changes in data
New snapshots (detail in `V2_GROUNDWORK.md` 2.5):
- `wb_category_price_snap`
- `wb_pair_price_snap`
- `wb_gap_deals_snap`
- `wb_value_snap`, the value model per object
- `genie_brief`

There is one shared view of paid merchandise lines. Assertions A01 to A20 gate the snapshot build.

## 7. Risks
- **Genie briefs read too confident on dev data.** Mitigation: the brief prompt asks for direction, not precision. Every brief ends with its as-of date and the "dev data" label.
- **The value model is challenged.** Mitigation: the assumption is visible and editable in Evidence mode. Units, not dollars.
- **Scope.** The category room is new UI. The queues reuse the same card component, so the total UI surface does not grow.

## 8. Next steps
1. A clickable HTML prototype of Home, Category room, a decision, the tray and the hand-off, on mirror-shaped numbers. Review before building.
2. Data phases 0 to 2 (assertions, mirror price data with bad rows, price snapshots) in parallel. They do not depend on the UI.
3. Build into the app, then the edge-case pass, the port guide and the dev deploy.
