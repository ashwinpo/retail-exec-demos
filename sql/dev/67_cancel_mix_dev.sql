-- Customer dev only. Replaces the synthetic wb_cancel_mix (made in 65_workbench_app.sql) with the real
-- cancellation theme mix, so the swap screen shows why subscribers cancel in that product's category and form.
-- Run after 65_workbench_app.sql. Never run in the mirror.
--
-- Joins through v_all_product, not wb_product: many subscription products sell online only, so they have no store
-- sales and are missing from the active-product views. Form uses the same rule as wb_form in 65 (keep them in step).
--
-- BEFORE RUNNING (Genie Code):
-- 1. Create the adapter view {{catalog}}.{{schema}}.v_all_product over the full product master (every product, active
--    or not) with: product_id, category_name, product_name, size_unit. Exclude nothing.
-- 2. DESCRIBE {{catalog}}.{{schema}}.subscription_cancel_facts. This file expects product_id, theme, cancellations.
--    If a name differs, change it here and say which one you changed. No product_id: stop and ask.
-- 3. Check the join rate: share of cancellations whose product_id is in v_all_product. Below 80 percent, stop and ask.
--
-- Output contract (the app reads exactly these columns):
--   category_name, form, subclass_key ('<category_name> · <form>'), theme, sort_order, share_pct (0 to 100), source
-- Keys with fewer than 30 cancellations are dropped, so the panel never shows a mix built from a handful of rows.

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.wb_cancel_mix AS
WITH prod AS (
  SELECT p.product_id, p.category_name,
    CASE
      WHEN lower(p.product_name) RLIKE '\\b(gumm(y|ies)|chews?)\\b' THEN 'Gummy'
      WHEN lower(p.product_name) RLIKE '\\b(tablets?|caplets?)\\b' OR p.size_unit IN ('TB', 'CP') THEN 'Tablet'
      WHEN lower(p.product_name) RLIKE '\\b(softgels?|capsules?|caps|vcaps)\\b' OR p.size_unit = 'SG' THEN 'Capsule'
      WHEN lower(p.product_name) RLIKE '\\b(powder|greens)\\b' THEN 'Powder'
      WHEN lower(p.product_name) RLIKE '\\b(ready to drink|rtd|drink|shot|cans)\\b' OR p.size_unit IN ('ML', 'FZ') THEN 'Liquid'
      WHEN lower(p.product_name) RLIKE '\\b(sticks?|packets?)\\b' OR p.size_unit = 'PK' THEN 'Stick pack'
      -- Category defaults before the size-unit fallbacks: single cans, bars and snacks are sold as 1 CT and must not read as Capsule.
    -- Matched by pattern, not exact name: dev says Beverages, Bars, Snacks; the mirror says Beverages & Electrolytes,
    -- Protein Bars & Shakes, Healthy Snacks. A05 in 69_workbench_assertions.sql fails the build if this drifts.
      WHEN lower(p.category_name) RLIKE '^beverage' THEN CASE WHEN p.size_unit IN ('LB', 'SV', 'GM') OR lower(p.product_name) RLIKE '\\b(mix|powder)\\b' THEN 'Powder' ELSE 'Liquid' END
      WHEN lower(p.category_name) RLIKE '\\bbars?\\b' THEN CASE WHEN lower(p.product_name) RLIKE '\\bbars?\\b' THEN 'Bar'
        WHEN lower(p.product_name) RLIKE '\\b(cookies?|ckie|cke|bites?|cups?|chips?)\\b' THEN 'Snack' ELSE 'Bar' END
      WHEN lower(p.category_name) RLIKE 'snack' THEN 'Snack'
      WHEN lower(p.product_name) RLIKE '\\bbars?\\b' OR p.size_unit = 'BR' THEN 'Bar'
      WHEN lower(p.product_name) RLIKE '\\b(chips?|snacks?)\\b' THEN 'Snack'
      WHEN p.size_unit IN ('LB', 'OZ', 'SV', 'GM') THEN 'Powder'
      WHEN p.size_unit = 'CT' THEN 'Capsule'
      ELSE 'Other' END AS form
  FROM {{catalog}}.{{schema}}.v_all_product p
),
joined AS (
  SELECT p.category_name, p.form, f.theme, sum(f.cancellations) AS n
  FROM {{catalog}}.{{schema}}.subscription_cancel_facts f
  JOIN prod p ON p.product_id = f.product_id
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
