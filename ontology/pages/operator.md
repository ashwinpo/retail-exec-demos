---
display_name: Operator
business_owner: Store Operations
description: Franchise group for a franchise store, or company district group for a company store.
synonyms: franchise group | operator group | franchisee group | district group
related_tables: mv_sales, mv_store_traffic, mv_new_year_readiness, dim_store
related_genie: Stores & Franchise Performance
---
### Definition

Operator is the franchise group for a franchise store. For a company store it is the company district group. Use operator for franchise and district views. Do not use it as a legal entity name.

### Calculation

Dimension **Operator** (operator_name) in `{{catalog}}.{{schema}}.mv_sales`, `mv_store_traffic` and `mv_new_year_readiness`. **Operator ID** holds the same grouping as a key.

### Business owner

Store Operations.

### Known limitations and assumptions

- A11 (assumed): franchise stores roll up to their franchise group, and company stores roll up to their district. The franchisee mapping comes from the store master.
- A11 (open): confirm the franchisee mapping covers every franchise store, and agree which operator names can be shown.
- A11 lists Franchise Operations as the resolver and business owner. The glossary lists Store Operations. Confirm the owner.

### Example questions

- Which operators have the most stores at risk for the New Year season?
