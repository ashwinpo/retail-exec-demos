---
display_name: New Year Lift
business_owner: Growth
description: Average ratio of New Year season sales or units to baseline weeks, across past seasons. 1.78 means 78 percent above baseline.
synonyms: NY lift | seasonal lift | New Year uplift | season lift
related_tables: ny_need_state_lift
related_genie: New Year Readiness
---
### Definition

New Year lift is the average ratio of weekly units (or weekly net sales) in the New Year season to the baseline weeks, averaged across past seasons. A value of 1.78 means the season runs 78 percent above baseline.

### Calculation

Table `{{catalog}}.{{schema}}.ny_need_state_lift`:

- **unit_lift** = average across seasons of (average weekly season units / average weekly baseline units), rounded to 3 decimals.
- **sales_lift** = the same calculation on net sales.
- **seasons_measured** = number of past seasons used.

Season and baseline windows are defined under New Year Season.

### Business owner

Growth.

### Known limitations and assumptions

- A09 (assumed): season and baseline windows are as described under New Year Season, including the open baseline question.
- A07 (needs decision): lift is measured on the derived need-state taxonomy.
- The lift is based on past seasons only. It does not include a forecast for the current season.

### Example questions

- Which need state has the strongest New Year lift?
- What does New Year Lift mean and how is it calculated?
