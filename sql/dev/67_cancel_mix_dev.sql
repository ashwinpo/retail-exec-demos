-- Customer dev only. Replaces the synthetic wb_cancel_mix (made in 65_workbench_app.sql) with the real
-- cancellation theme mix, so the swap screen shows why subscribers cancel in that product's category and form.
-- Run after 65_workbench_app.sql. Never run in the mirror.
--
-- BEFORE RUNNING (Genie Code):
-- 1. DESCRIBE {{catalog}}.{{schema}}.subscription_cancel_facts. This file expects the columns
--    product_id, theme, cancellations. If a name differs, change it here and say which one you changed.
-- 2. If the facts table has no product_id, stop and ask. Do not join on product names.
-- 3. Check the join rate: share of cancellations whose product_id is found in wb_product. Report it.
--    Below 80 percent, stop and ask.
--
-- Output contract (the app reads exactly these columns):
--   category_name, form, subclass_key ('<category_name> · <form>'), theme, sort_order, share_pct (0 to 100), source
-- Keys with fewer than 30 cancellations are dropped, so the panel never shows a mix built from a handful of rows.

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_cancel_mix AS
WITH joined AS (
  SELECT p.category_name, p.form, f.theme, sum(f.cancellations) AS n
  FROM {{catalog}}.{{schema}}.subscription_cancel_facts f
  JOIN {{catalog}}.{{schema}}.wb_product p ON p.product_id = f.product_id
  GROUP BY p.category_name, p.form, f.theme
),
keyed AS (
  SELECT j.*, sum(n) OVER (PARTITION BY category_name, form) AS key_n FROM joined j
),
theme_order AS (
  SELECT theme, row_number() OVER (ORDER BY sum(n) DESC) AS sort_order FROM joined GROUP BY theme
)
SELECT k.category_name, k.form, concat(k.category_name, ' · ', k.form) AS subclass_key, k.theme, o.sort_order,
  round(k.n / k.key_n * 100, 1) AS share_pct,
  'subscription_cancel_facts' AS source
FROM keyed k
JOIN theme_order o ON o.theme = k.theme
WHERE k.key_n >= 30;
