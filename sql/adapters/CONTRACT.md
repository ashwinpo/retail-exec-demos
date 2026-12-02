# Adapter contract

The adapter is the only environment-specific layer. It must create these views in `{{catalog}}.{{schema}}`
(the demo schema) from whatever silver tables the environment has. Everything downstream (gold, metric views,
New Year tables, signals, activation, dashboards, Genie) reads only these views.

| View | Columns |
|---|---|
| `src_sales_line` | business_date DATE, store_id STRING (4-char), product_id STRING, transaction_id STRING, line_number INT, quantity DECIMAL, net_sales DECIMAL (returns negative), item_cost DECIMAL, list_sales DECIMAL (price before discounts, same sign as net_sales; NULL if the source has no list price), transaction_type STRING ('S' sale / 'R' return), channel STRING ('Store' / 'Web' / 'Marketplace'), customer_id STRING ('0' = anonymous), is_identified BOOLEAN, is_subscription BOOLEAN |
| `src_store` | store_id, store_type ('Company' / 'Franchise' / 'Digital' / 'Other'), region, district, state, is_open BOOLEAN |
| `src_store_operator` | store_id, operator_id, operator_name (franchise group, or company district group) |
| `src_product` | product_id, division_name, category_name, class_name (form, e.g. Powder / Capsule), subclass_name, brand_name, product_name (readable full description), item_description (item-master short name, e.g. `GPP Whey Protein Choc 5lb`), size_qty DECIMAL, size_unit (OZ / LB / GM / CT / SV / BR / EA), size_description (e.g. `5 LB`), upc_code STRING (about 85% filled), is_gnc_private_label BOOLEAN (TRUE or NULL, never FALSE), brand_owner ('GNC-owned' / 'Third-party'), is_weight_loss BOOLEAN |
| `src_inventory` | store_id, product_id, on_hand_qty |
| `src_loyalty` | loyalty_number, tier, status |
| `src_inventory_lot` | snapshot_date DATE, dc_id STRING, product_id, lot_number STRING (about 60% filled), on_hand_units INT, expiry_date DATE (about 80% filled). DC level only: there is no store-level expiry |

Rules for a customer adapter:
- Write only to the demo schema. Read silver/bronze/lookup tables read-only.
- Deduplicate source loads, normalise store ids to 4 characters, resolve readable category names.
- Keep it in the customer workspace (do not commit customer table names to a public repo).
- `sql/adapters/mirror.sql` is the reference implementation against the synthetic silver.
- Map the target product master onto `src_product`. Where the target uses different names, the adapter renames: for example `upc_code` from the item UPC, `size_description` from the product size description, and the hierarchy names from the division, category, class and subclass descriptions.
- `is_gnc_private_label` must be TRUE or NULL. Never write FALSE. The flag gap is a finding (see `data_quality_flags` in `sql/core/60_workbench.sql`), not something the adapter should fill in.
