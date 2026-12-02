---
display_name: Margin per 3 Pts Owned Share
business_owner: Merchandising
description: Gross margin dollars gained if 3 points of net sales moved from third-party to GNC-owned at the same margins. Directional, not a forecast.
synonyms: 3-point shift margin | owned share margin opportunity | margin from 3 points of owned share
related_tables: mv_owned_brand, ny_owned_brand_opportunity
related_genie: Owned Brands & Margin
---
### Definition

Margin per 3 pts owned share is the gross margin dollars gained if 3 points of net sales moved from third-party products to GNC-owned products at the same margins, within the slice selected. It is directional. It is not a forecast and does not model demand change.

### Calculation

Metric view `{{catalog}}.{{schema}}.mv_owned_brand`, measure **Margin Gained Per 3 Pts Owned Share** = SUM(net_sales) x 0.03 x (GNC-owned gross margin % minus third-party gross margin %).

### Business owner

Merchandising.

### Known limitations and assumptions

- The calculation assumes the same margins for the moved sales and no change in demand. Treat it as an order-of-magnitude view.
- A06 (needs decision): owned flag. See GNC-Owned Brand Share.
- A04 (needs decision): cost basis. See Gross Margin %.

### Example questions

- Where would moving 3 points of share to owned brands add the most margin?
