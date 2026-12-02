---
display_name: New Year Season
business_owner: Growth
description: The weeks starting 1 January to early March, used as the New Year season for lift measures.
synonyms: New Year season | January season | NY season | New Year window
related_tables: ny_need_state_lift
related_genie: New Year Readiness
---
### Definition

The New Year season is the set of weeks starting 1 January to early March, about 10 weeks. Baseline weeks are the weeks before the season, from October to mid-November. The season is used to measure New Year lift.

### Calculation

Table `{{catalog}}.{{schema}}.ny_need_state_lift`, built from weekly net sales and units by need state.

- Season weeks: weeks starting in January, in February, or on 1 to 7 March of each year.
- Baseline weeks: weeks starting in October, and weeks starting 1 to 20 November, in the season year before.

### Business owner

Growth.

### Known limitations and assumptions

- A09 (assumed): the assumption register gives the season as 1 January to 8 March. The build uses week starts up to 7 March. Align to the fiscal calendar and confirm.
- A09 (assumed): the build header describes the baseline as the 8 weeks before Thanksgiving week. The SQL uses all October weeks and weeks starting up to 20 November. Confirm which definition applies.
- A07 (needs decision): need states used for the season are derived by rules.

### Example questions

- What is the typical New Year season lift for each need state?
