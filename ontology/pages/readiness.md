---
display_name: Readiness
business_owner: Growth
description: Per store and need state, whether there is enough stock on hand for the New Year season. At risk, Watch or Ready.
synonyms: store readiness | NY readiness | at risk stores | readiness status
related_tables: mv_new_year_readiness, ny_store_readiness
related_genie: New Year Readiness
---
### Definition

Readiness is a status per store and need state, based on weeks of cover:

- At risk: under 3 weeks of cover.
- Watch: 3 to 5 weeks of cover.
- Ready: over 5 weeks of cover.

The status is a snapshot at the data as-of date.

### Calculation

Metric view `{{catalog}}.{{schema}}.mv_new_year_readiness`.

- Dimension **Readiness** = the status above.
- Measure **Share At Risk** = store x need-state pairs rated At risk, divided by all store x need-state pairs in the filter. With one need state selected, this is the share of stores at risk for that need state.

Weeks of cover is on hand units (negatives floored at zero) divided by expected New Year weekly units. See Weeks of Cover.

### Business owner

Growth.

### Known limitations and assumptions

- A10 (assumed): the thresholds (3 and 5 weeks) are set by the demo team. Store Operations is to confirm them.
- A10 (assumed): on-hand is a current inventory snapshot. Available units may be used instead of on-hand.
- A10 (assumed): expected weekly units use an 8-week baseline and the New Year lift. Both depend on A09 and A07.

### Example questions

- What share of stores are at risk for GLP-1 companions, by region?
- Which operators have the most stores at risk for the New Year season?
