---
display_name: GNC-Owned Brand Share
business_owner: Merchandising
description: GNC-owned (private label) net sales divided by total net sales.
synonyms: private label | own brand | exclusive brand | owned brand share | private label share
related_tables: mv_owned_brand, mv_sales, ny_owned_brand_opportunity
related_genie: Owned Brands & Margin
---
### Definition

GNC-owned brand share is GNC-owned (private label) net sales divided by total net sales. Owned brand means a product flagged as private label. Anything else is third-party.

### Calculation

Metric views `{{catalog}}.{{schema}}.mv_owned_brand` and `{{catalog}}.{{schema}}.mv_sales`, measure **GNC Owned Brand Share** = SUM(net_sales where brand_owner is GNC-owned) / SUM(net_sales). Both views use the same definition.

### Business owner

Merchandising.

### Known limitations and assumptions

- A06 (needs decision): a product is GNC-owned when flagged private label. Treatment of exclusive and licensed brands is not confirmed. The flag must be filled for every product.

### Example questions

- What share of protein sales is GNC-owned, and how has it moved over the last 4 weeks?
- Which need states have the highest GNC-owned brand share?
