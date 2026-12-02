---
display_name: Owned Margin Gap
business_owner: Merchandising
description: GNC-owned gross margin percentage minus third-party gross margin percentage, in percentage points.
synonyms: owned margin premium | private label margin gap | own brand margin advantage | margin gap
related_tables: mv_owned_brand
related_genie: Owned Brands & Margin
---
### Definition

Owned margin gap is GNC-owned gross margin percentage minus third-party gross margin percentage, in percentage points. A positive value means owned products earn more margin per dollar of net sales.

### Calculation

Metric view `{{catalog}}.{{schema}}.mv_owned_brand`, measure **Owned Margin Gap Pts**. It uses the GNC-owned gross margin % and the third-party gross margin % (each = net sales less item cost, divided by net sales) and multiplies the difference by 100.

### Business owner

Merchandising.

### Known limitations and assumptions

- A06 (needs decision): the owned flag and its treatment of exclusive and licensed brands. See GNC-Owned Brand Share.
- A04 (needs decision): the cost basis and vendor funding treatment. See Gross Margin %.

### Example questions

- In which categories is the owned-brand margin advantage largest?
- What is the owned margin gap for the protein need state?
