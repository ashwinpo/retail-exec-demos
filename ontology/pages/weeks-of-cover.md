---
display_name: Weeks of Cover
business_owner: Store Operations
description: Units on hand divided by expected New Year weekly units.
synonyms: cover | weeks cover | WOC | stock cover | inventory cover
related_tables: mv_new_year_readiness, ny_store_readiness
related_genie: New Year Readiness
---
### Definition

Weeks of cover is units on hand divided by expected New Year weekly units. It says how many weeks of expected season demand the current stock covers.

### Calculation

Metric view `{{catalog}}.{{schema}}.mv_new_year_readiness`:

- **Weeks Of Cover** (weighted) = SUM(on_hand_units) / SUM(expected_ny_weekly_units). Use this for groups of stores and need states.
- **Avg Weeks Of Cover** = AVG of the store x need-state ratios. Each pair counts equally.

The two measures can differ. State which one is used when quoting a number.

### Business owner

Store Operations.

### Known limitations and assumptions

- A10 (assumed): on-hand units are a current inventory snapshot, negatives floored at zero. Store Operations is to confirm whether on-hand or available is the right basis.
- A09 and A07: expected weekly units depend on the New Year lift and the need-state taxonomy.

### Example questions

- Which districts have the least cover for fibre?
- Which regions have the lowest weighted weeks of cover for GLP-1 companions?
