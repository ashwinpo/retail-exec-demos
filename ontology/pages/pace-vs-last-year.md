---
display_name: Pace vs Last Year
business_owner: Growth
description: Net sales in the 4 weeks ending in a given week, compared with the same 4 weeks a year earlier.
synonyms: pacing | vs LY | 4-week pace | sales pace | year over year pace
related_tables: ny_weekly_signal, mv_sales
related_genie: New Year Readiness
---
### Definition

Pace vs last year is net sales in the 4 weeks ending in a given week, compared with the same 4 weeks a year earlier. A value of +10% means 10% above last year.

### Calculation

Table `{{catalog}}.{{schema}}.ny_weekly_signal`, column **pace_vs_ly** = 4-week net sales / 4-week net sales for the same weeks a year earlier, minus 1. Latest-week alerts use this column.

### Business owner

Growth.

### Known limitations and assumptions

- A15 (not implemented): pace uses all stores, not comparable stores. Store openings and closures affect the result.
- A03 (needs decision): based on net sales.

### Example questions

- Which need states are pacing ahead of last year over the last 4 weeks?
- Which need states in a region are pacing below last year with thin cover?
