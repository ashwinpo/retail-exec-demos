---
display_name: GLP-1 Companion
business_owner: Merchandising
description: Need state for products that support users of GLP-1 medication, such as satiety and companion products.
synonyms: GLP-1 support | satiety | Ozempic companion | GLP-1 companion | GLP-1 companion products
related_tables: mv_sales, mv_new_year_readiness, dim_product
related_genie: New Year Readiness
---
### Definition

GLP-1 companion is the need state for products that support users of GLP-1 medication. In the demo this means satiety and GLP-1 companion products (category Satiety & GLP-1 Companions). It is a merchandising grouping. It is not a clinical or medical claim.

### Calculation

Dimension **Need State** = 'GLP-1 companion' in `{{catalog}}.{{schema}}.mv_sales` and `mv_new_year_readiness`.

### Business owner

Merchandising.

### Known limitations and assumptions

- A08 (needs decision): the current rule is one category plus name rules. The product list or attribute that defines a GLP-1 companion is not yet agreed with Merchandising.

### Example questions

- How are GLP-1 companion sales pacing against last year, and in which regions is cover thin?
- What share of stores are at risk for GLP-1 companions?
