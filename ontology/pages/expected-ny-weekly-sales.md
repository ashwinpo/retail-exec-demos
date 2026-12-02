---
display_name: Expected NY Weekly Sales
business_owner: Growth
description: Expected weekly net sales in the New Year season, used as a relative index. Not a forecast.
synonyms: expected New Year sales | NY sales index | expected NY sales | expected season sales
related_tables: mv_new_year_readiness, ny_store_readiness, ny_need_state_lift
related_genie: New Year Readiness
---
### Definition

Expected New Year weekly sales is the average weekly net sales over the last 8 weeks, multiplied by the need-state sales lift for New Year. Use it as a relative index to compare stores, regions or need states. It is not a forecast.

### Calculation

Metric view `{{catalog}}.{{schema}}.mv_new_year_readiness`, measure **Expected NY Weekly Sales** = SUM(expected_ny_weekly_sales). At store x need-state level, the value is the 8-week baseline weekly net sales times `sales_lift` from `ny_need_state_lift`.

### Business owner

Growth.

### Known limitations and assumptions

- A09 (assumed): the lift comes from past New Year seasons. The season window is described under New Year Season.
- A03 (needs decision): based on net sales, so the gross-to-net open items apply.
- A10 (assumed): the 8-week baseline uses the data as-of date.

### Example questions

- Which regions have the largest expected New Year sales base for protein?
- Which need states have the largest expected New Year sales base?
