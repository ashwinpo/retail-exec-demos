---
display_name: Missed Sales
business_owner: Store Operations
description: Estimated sales lost on store and product pairs that sold steadily, went silent, and show zero on hand. Estimate only.
synonyms: missed sales estimate | lost sales | stock-out sales | est missed sales
related_tables: fact_missed_sales
related_genie: Stores & Franchise Performance
---
### Definition

Missed sales identifies store x product pairs that:

- sold on 12 or more days in the prior 90 days,
- sold nothing in the last 21 days of data, and
- show zero units on hand.

The estimate is prior daily sales multiplied by 21. This is an estimate and is directional.

### Calculation

Table `{{catalog}}.{{schema}}.fact_missed_sales`, column **est_missed_sales** = (net sales in the 90 days ending 22 days before the as-of date / 90) x 21. Store-level totals are in the morning brief table `brief_store_week` and in the Store Operations metric views.

### Business owner

Store Operations.

### Known limitations and assumptions

- A14 (assumed): the calculation is to be agreed with Store Operations before any value is shown outside the demo.
- A01 (assumed): store key as described under Net Sales.

### Example questions

- Which stores have the most estimated missed sales right now?
- Which product categories have the most estimated missed sales in the latest 3 weeks?
