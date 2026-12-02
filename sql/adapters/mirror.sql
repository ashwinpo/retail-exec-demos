-- Adapter: mirror workspace (synthetic silver, already single-batch). Produces the canonical src_* views.
-- Product hierarchy names and item-master fields come straight from product_master (as in the real product master).
CREATE SCHEMA IF NOT EXISTS {{catalog}}.{{schema}};

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_sales_line AS
SELECT business_date,
  substr(transaction_id, 8, 4) AS store_id,
  product_id, transaction_id, line_number,
  quantity, extended_selling_price AS net_sales, extended_item_cost AS item_cost,
  extended_list_price AS list_sales,
  transaction_type,
  CASE source_channel WHEN 'website' THEN 'Web' WHEN 'marketplace' THEN 'Marketplace' ELSE 'Store' END AS channel,
  customer_id, customer_id <> '0' AS is_identified, is_subscription
FROM {{catalog}}.silver.sales_line;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_store AS
SELECT f.center_id AS store_id,
  CASE b.CENTER_TYPE WHEN 'C' THEN 'Company' WHEN 'F' THEN 'Franchise' WHEN 'W' THEN 'Digital' WHEN 'K' THEN 'Licensed' ELSE 'Other' END AS store_type,
  coalesce(rn.region_name, f.region) AS region, concat('D', b.DISTRICT) AS district, f.state,
  f.operating_status = 'OPEN' AS is_open
FROM {{catalog}}.silver.inventory_fulfillment_center f
LEFT JOIN {{catalog}}.bronze.store_master_raw b ON b.CENTER_ID = f.center_id
LEFT JOIN (VALUES ('R01','Northeast'),('R02','Mid-Atlantic'),('R03','Southeast'),('R04','Florida'),('R05','Great Lakes'),('R06','Midwest'),
                  ('R07','Texas'),('R08','South Central'),('R09','Mountain'),('R10','Pacific Northwest'),('R11','California'),('R12','Southwest'),('R00','Digital'))
  AS rn(region_code, region_name) ON rn.region_code = f.region;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_product AS
SELECT p.product_id,
  trim(p.division_name) AS division_name,
  trim(p.category_name) AS category_name,
  trim(p.class_name) AS class_name,
  trim(p.subclass_name) AS subclass_name,
  p.brand_name,
  p.product_description AS product_name,
  p.item_description,
  p.size_qty, p.size_unit, p.size_description,
  p.upc_code,
  p.is_gnc_private_label,
  CASE WHEN p.is_gnc_private_label THEN 'GNC-owned' ELSE 'Third-party' END AS brand_owner,
  coalesce(p.is_weight_loss_product, false) AS is_weight_loss
FROM {{catalog}}.silver.product_master p;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_inventory_lot AS
SELECT snapshot_date, dc_id, product_id, lot_number, on_hand_units, expiry_date
FROM {{catalog}}.silver.inventory_lot;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_inventory AS
SELECT centre_id AS store_id, product_id, on_hand_qty FROM {{catalog}}.silver.inventory_position_store;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_loyalty AS
SELECT loyalty_number, tier, status FROM {{catalog}}.silver.loyalty_account;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.src_store_operator AS
SELECT CENTER_ID AS store_id, OPERATOR_ID AS operator_id, OPERATOR_NAME AS operator_name FROM {{catalog}}.bronze.store_operator;
