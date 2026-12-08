-- Assortment & Science Workbench: pipeline and write-back tables.
-- Identical in every environment. Reads only the canonical src_* views in {{catalog}}.{{schema}} and writes only to {{catalog}}.{{schema}}.
-- Sections: 1 config and labels, 2 sales base and active products, 3 need tags (ai_classify, incremental),
-- 4 business rule, 5 embeddings and equivalent pairs (gte-large candidates, ai_decide judge, incremental),
-- 6 aggregates for the cards, 7 expiry risk, 8 insight headlines, 9 data quality, 10 write-back tables and activity.
-- AI steps only run for new or changed rows. SQL steps are recomputed every run.

-- ============ 1. config and governed labels ============
CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.workbench_config (key STRING, value STRING, note STRING);
INSERT INTO {{catalog}}.{{schema}}.workbench_config (key, value, note)
SELECT s.key, s.value, s.note FROM (SELECT * FROM VALUES
  ('top_n_third_party_per_division', '10', 'Third-party products by 52-week units per division that get candidates'),
  ('candidates_per_product', '5', 'Owned candidates kept per third-party product'),
  ('size_ratio_min', '0.5', 'Owned size must be at least this multiple of the third-party size (same size family)'),
  ('size_ratio_max', '2.0', 'Owned size must be at most this multiple of the third-party size'),
  ('judge_same_threshold', '1.5', 'ai_decide score (0 to 2) at or above which a pair is Same use and format, if the form also matches'),
  ('judge_close_threshold', '0.75', 'ai_decide score at or above which a pair is a Close alternative'),
  ('tag_high_band', '0.9', 'Tag confidence at or above which a tag is High'),
  ('tag_medium_band', '0.7', 'Tag confidence at or above which a tag is Medium. Below this is Low and held for a steward'),
  ('brand_story_category', 'Creatine', 'Category used for the owned-brand story card'),
  ('lot_high_risk', '60', 'Risk of not selling at or above which a lot is High'),
  ('lot_medium_risk', '30', 'Risk of not selling at or above which a lot is Medium'),
  ('pace_weeks', '8', 'Weeks of recent selling used for pace'),
  ('min_tagged_for_growth', '20', 'Tagged products below this are shown as directional only')
) AS s(key, value, note)
LEFT ANTI JOIN {{catalog}}.{{schema}}.workbench_config t ON t.key = s.key;

CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.need_state_label (
  label_id STRING, label STRING, description STRING, owner STRING, version STRING, status STRING, updated_ts TIMESTAMP
) COMMENT 'Governed need-state labels for ai_classify. Owned by Merchandising. Change a label by bumping version and status.';
INSERT INTO {{catalog}}.{{schema}}.need_state_label (label_id, label, description, owner, version, status)
SELECT s.label_id, s.label, s.description, s.owner, s.version, s.status FROM (SELECT * FROM VALUES
  ('muscle', 'Muscle building & recovery', 'Protein, amino acids and recovery products for building or repairing muscle after training.', 'Merchandising', 'v1', 'Active'),
  ('preworkout', 'Pre-workout & energy', 'Products taken before training for energy, focus or performance.', 'Merchandising', 'v1', 'Active'),
  ('weight', 'Weight management', 'Products that support calorie control, appetite or body composition goals.', 'Merchandising', 'v1', 'Active'),
  ('hydration', 'Hydration & electrolytes', 'Electrolyte mixes, hydration powders and sticks that replace fluid and minerals.', 'Merchandising', 'v1', 'Active'),
  ('daily', 'Daily multivitamin', 'Everyday multivitamins and multi-nutrient formulas for general health.', 'Merchandising', 'v1', 'Active'),
  ('immune', 'Immune', 'Products for immune support such as vitamin C, zinc and elderberry.', 'Merchandising', 'v1', 'Active'),
  ('digestive', 'Digestive & fibre', 'Fibre, probiotics and digestive enzymes for gut regularity and digestion.', 'Merchandising', 'v1', 'Active'),
  ('heart', 'Heart health', 'Omega-3, cholesterol and cardiovascular support products.', 'Merchandising', 'v1', 'Active'),
  ('brain', 'Brain & focus', 'Cognitive support, memory and mental clarity products.', 'Merchandising', 'v1', 'Active'),
  ('sleep', 'Sleep & stress', 'Products for sleep, relaxation and stress support.', 'Merchandising', 'v1', 'Active'),
  ('joint', 'Joint & mobility', 'Glucosamine, collagen and turmeric products for joints and mobility.', 'Merchandising', 'v1', 'Active'),
  ('hair', 'Hair, skin & nails', 'Biotin, collagen beauty and skin, hair and nail products.', 'Merchandising', 'v1', 'Active'),
  ('women', 'Women''s health', 'Prenatal and women''s multivitamins and women-specific health products.', 'Merchandising', 'v1', 'Active'),
  ('men', 'Men''s health', 'Men''s multivitamins and men-specific health products.', 'Merchandising', 'v1', 'Active'),
  ('aging', 'Healthy aging', 'Products for healthy ageing such as vitamin D and CoQ10.', 'Merchandising', 'v1', 'Active'),
  ('meal', 'Meals & snacks', 'Protein bars, shakes, meal replacements and snack foods.', 'Merchandising', 'v1', 'Active'),
  ('other', 'Other wellness', 'Products that do not fit another need, such as general wellness or herbal products.', 'Merchandising', 'v1', 'Active')
) AS s(label_id, label, description, owner, version, status)
LEFT ANTI JOIN {{catalog}}.{{schema}}.need_state_label t ON t.label_id = s.label_id;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_need_label_json AS
SELECT to_json(map_from_arrays(collect_list(label), collect_list(description))) AS labels_json
FROM {{catalog}}.{{schema}}.need_state_label WHERE status = 'Active';

-- As-of date: the last full trading day, not simply the latest sales line. Stray test loads can sit months after the
-- last full day, and a 52-week window ending on one of them compares a near-empty year with a full one.
-- A day is full when both the products sold and the lines that day reach asof_min_day_ratio of the 90th-percentile day
-- in the last 400 days (a partial last day can still show many products; A15 checks lines).
-- workbench_config key asof_override (YYYY-MM-DD) wins when set. Every window below ends on v_asof (<= asof).
INSERT INTO {{catalog}}.{{schema}}.workbench_config (key, value, note)
SELECT s.key, s.value, s.note FROM (SELECT * FROM VALUES
  ('asof_min_day_ratio', '0.5', 'A day counts toward the as-of date only if its product count is at least this share of the 90th-percentile day'),
  ('asof_override', '', 'Fixed as-of date (YYYY-MM-DD). Empty means derive it from the sales lines')
) AS s(key, value, note)
LEFT ANTI JOIN {{catalog}}.{{schema}}.workbench_config t ON t.key = s.key;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.sales_day_volume AS
SELECT business_date, count(DISTINCT product_id) AS products, count(*) AS lines
FROM {{catalog}}.{{schema}}.src_sales_line
WHERE business_date > (SELECT max(business_date) FROM {{catalog}}.{{schema}}.src_sales_line) - 1100
GROUP BY business_date;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_asof AS
WITH d AS (
  SELECT * FROM {{catalog}}.{{schema}}.sales_day_volume
  WHERE business_date > (SELECT max(business_date) FROM {{catalog}}.{{schema}}.sales_day_volume) - 400
),
p AS (SELECT percentile_approx(products, 0.9) AS p90, percentile_approx(lines, 0.9) AS l90 FROM d),
r AS (SELECT coalesce(max(CASE WHEN key = 'asof_min_day_ratio' THEN CAST(value AS DOUBLE) END), 0.5) AS ratio,
        max(CASE WHEN key = 'asof_override' AND value <> '' THEN CAST(value AS DATE) END) AS override_date
      FROM {{catalog}}.{{schema}}.workbench_config)
SELECT coalesce(r.override_date, (SELECT max(d.business_date) FROM d CROSS JOIN p WHERE d.products >= p.p90 * r.ratio AND d.lines >= p.l90 * r.ratio)) AS asof
FROM r;

-- product x day, last two years up to the as-of date. Every aggregate below reads this small table, not the line-level source.
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.product_day_sales AS
SELECT s.product_id, s.business_date,
  sum(s.quantity) AS units, sum(s.net_sales) AS net_sales, sum(s.item_cost) AS item_cost
FROM {{catalog}}.{{schema}}.src_sales_line s CROSS JOIN {{catalog}}.{{schema}}.v_asof a
WHERE s.business_date > a.asof - 730 AND s.business_date <= a.asof
GROUP BY s.product_id, s.business_date;

-- store to distribution centre. Synthetic assumption for the demo: stores are served by the DC for their region.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_store_dc AS
SELECT store_id, region,
  CASE WHEN region IN ('Northeast', 'Mid-Atlantic', 'Southeast', 'Florida') THEN 'DC02'
       WHEN region IN ('Mountain', 'Pacific Northwest', 'California', 'Southwest') THEN 'DC03'
       ELSE 'DC01' END AS dc_id
FROM {{catalog}}.{{schema}}.src_store;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_dc AS
SELECT * FROM VALUES ('DC01', 'DC-Central'), ('DC02', 'DC-East'), ('DC03', 'DC-West') AS t(dc_id, dc_name);

-- selling pace by DC: store sales served by each DC over the pace window, per week
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.dc_pace AS
SELECT d.dc_id, s.product_id,
  sum(s.quantity) / CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'pace_weeks') AS DOUBLE) AS wk_units
FROM {{catalog}}.{{schema}}.src_sales_line s
JOIN {{catalog}}.{{schema}}.v_store_dc d ON d.store_id = s.store_id
CROSS JOIN {{catalog}}.{{schema}}.v_asof a
WHERE s.transaction_type = 'S'
  AND s.business_date > a.asof - CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'pace_weeks') AS INT) * 7
  AND s.business_date <= a.asof
GROUP BY d.dc_id, s.product_id;

-- Active products: sold in the last 12 months, merchandise only. Non-merchandise by category and name, gear by category.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_active_product AS
WITH sold AS (
  SELECT d.product_id,
    sum(CASE WHEN d.business_date > a.asof - 364 THEN d.units END) AS units_12m,
    sum(CASE WHEN d.business_date > a.asof - 364 THEN d.net_sales END) AS net_12m
  FROM {{catalog}}.{{schema}}.product_day_sales d CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  GROUP BY d.product_id
  HAVING sum(CASE WHEN d.business_date > a.asof - 364 THEN d.units END) > 0
)
SELECT p.product_id, p.division_name, p.category_name, p.class_name, p.subclass_name,
  concat(p.division_name, ' > ', p.category_name) AS category_path,
  p.brand_name, p.brand_owner, (p.brand_owner = 'GNC-owned') AS is_owned, p.is_gnc_private_label,
  p.product_name, p.item_description, p.size_qty, p.size_unit, p.size_description, p.upc_code,
  s.units_12m, s.net_12m
FROM {{catalog}}.{{schema}}.src_product p
JOIN sold s ON s.product_id = p.product_id
WHERE p.category_name NOT IN ('Gift Cards & Fees', 'Bottle Deposits & Inserts', 'Shakers, Straps & Bags')
  AND NOT regexp_like(lower(p.product_name), '(gift card|bottle deposit|box insert|shipping|shipping fee|\\bfee\\b)');

-- ============ 3. need tags: ai_classify v2.1, multi-label, at most two per product ============
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_tag_input AS
SELECT p.product_id,
  md5(concat_ws('|', p.product_name, coalesce(p.item_description, ''), p.category_path)) AS content_hash,
  concat_ws('. ', p.product_name, coalesce(p.item_description, ''), concat('Category: ', p.category_path)) AS content
FROM {{catalog}}.{{schema}}.v_active_product p;

CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.need_state_tag_run (
  product_id STRING, content_hash STRING, run_ts TIMESTAMP, tags_kept INT
) COMMENT 'One row per product per content version that has been tagged. Only new or changed products are sent to ai_classify.';

CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.need_state_tags (
  product_id STRING, label_id STRING, label STRING, confidence DOUBLE, band STRING, rank INT,
  model STRING, model_version STRING, run_ts TIMESTAMP, content_hash STRING
) COMMENT 'Up to two need tags per product from ai_classify v2.1. band: High >= 0.90, Medium 0.70 to 0.90, Low < 0.70.';

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_tag_todo AS
SELECT i.product_id, i.content_hash, i.content
FROM {{catalog}}.{{schema}}.v_tag_input i
LEFT ANTI JOIN {{catalog}}.{{schema}}.need_state_tag_run r
  ON r.product_id = i.product_id AND r.content_hash = i.content_hash;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.need_state_tag_stage AS
WITH raw AS (
  SELECT t.product_id, t.content_hash,
    from_json(cast(ai_classify(t.content, l.labels_json, map('version', '2.1', 'multilabel', 'true', 'enableConfidenceScores', 'true')) AS STRING),
      'struct<response:array<struct<value:string,confidence_score:double>>,error_message:string>') AS r
  FROM {{catalog}}.{{schema}}.v_tag_todo t
  CROSS JOIN {{catalog}}.{{schema}}.v_need_label_json l
),
ex AS (
  SELECT raw.product_id, raw.content_hash, x.value AS label, x.confidence_score AS confidence
  FROM raw LATERAL VIEW explode(coalesce(raw.r.response, array())) e AS x
  WHERE x.value IS NOT NULL
),
ranked AS (
  SELECT ex.*, row_number() OVER (PARTITION BY product_id ORDER BY confidence DESC) AS rank FROM ex
)
SELECT * FROM ranked WHERE rank <= 2;

DELETE FROM {{catalog}}.{{schema}}.need_state_tags
WHERE product_id IN (SELECT product_id FROM {{catalog}}.{{schema}}.v_tag_todo);

INSERT INTO {{catalog}}.{{schema}}.need_state_tags
SELECT s.product_id, n.label_id, s.label, s.confidence,
  CASE WHEN s.confidence >= CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'tag_high_band') AS DOUBLE) THEN 'High'
       WHEN s.confidence >= CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'tag_medium_band') AS DOUBLE) THEN 'Medium'
       ELSE 'Low' END AS band,
  s.rank, 'ai_classify', '2.1', current_timestamp(), s.content_hash
FROM {{catalog}}.{{schema}}.need_state_tag_stage s
JOIN {{catalog}}.{{schema}}.need_state_label n ON n.label = s.label;

DELETE FROM {{catalog}}.{{schema}}.need_state_tag_run
WHERE product_id IN (SELECT product_id FROM {{catalog}}.{{schema}}.v_tag_todo);

INSERT INTO {{catalog}}.{{schema}}.need_state_tag_run
SELECT t.product_id, t.content_hash, current_timestamp(),
  (SELECT count(*) FROM {{catalog}}.{{schema}}.need_state_tag_stage s WHERE s.product_id = t.product_id)
FROM {{catalog}}.{{schema}}.v_tag_todo t;

-- Tags are held for a steward when confidence is below the medium band. Held tags do not count in need aggregates.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_need_tag_counted AS
SELECT tg.product_id, tg.label_id, tg.label, tg.confidence, tg.band
FROM {{catalog}}.{{schema}}.need_state_tags tg
JOIN {{catalog}}.{{schema}}.v_active_product p ON p.product_id = tg.product_id;

-- ============ 4. business rule: GLP-1 companion (Merchandising definition, Draft) ============
CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.business_rule (
  rule_id STRING, version STRING, definition STRING, criteria_json STRING, owner STRING, status STRING, created_ts TIMESTAMP
) COMMENT 'Versioned business rules. Rules are written by the business owner, never by a model.';
INSERT INTO {{catalog}}.{{schema}}.business_rule (rule_id, version, definition, criteria_json, owner, status)
SELECT s.rule_id, s.version, s.definition, s.criteria_json, s.owner, s.status FROM (SELECT * FROM VALUES
  ('glp1-companion', 'v0.1',
   'Protein, fibre or electrolyte products that a customer on a GLP-1 medication is likely to add to a weight-management basket.',
   '["Primary function is protein, fibre or electrolytes, read from the product category.","Same customer bought a weight-management product within 14 days.","Excludes products with stimulant, caffeine or medical-use wording in the name."]',
   'Merchandising, Health & Wellness', 'Draft')
) AS s(rule_id, version, definition, criteria_json, owner, status)
LEFT ANTI JOIN {{catalog}}.{{schema}}.business_rule t ON t.rule_id = s.rule_id AND t.version = s.version;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.glp1_rule_match AS
WITH rp AS (
  SELECT product_id FROM {{catalog}}.{{schema}}.v_active_product
  WHERE category_name IN ('Protein Powder', 'Protein Bars & Shakes', 'Beverages & Electrolytes', 'Fibre & Digestive')
    AND NOT regexp_like(lower(product_name), 'stimulant|caffeine|thermo|medical|prescription')
),
an AS (
  SELECT product_id FROM {{catalog}}.{{schema}}.v_active_product
  WHERE category_name IN ('Fat / Calorie Burners', 'Meal Replacement', 'Satiety & GLP-1 Companions')
),
buys AS (
  SELECT s.customer_id, s.product_id, s.business_date
  FROM {{catalog}}.{{schema}}.src_sales_line s CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  WHERE s.is_identified AND s.transaction_type = 'S' AND s.business_date > a.asof - 365 AND s.business_date <= a.asof
    AND s.product_id IN (SELECT product_id FROM rp UNION SELECT product_id FROM an)
)
SELECT DISTINCT r.product_id
FROM buys r
JOIN buys a ON a.customer_id = r.customer_id AND abs(datediff(a.business_date, r.business_date)) <= 14
WHERE r.product_id IN (SELECT product_id FROM rp) AND a.product_id IN (SELECT product_id FROM an);

-- ============ 5. embeddings, candidates and equivalent pairs ============
CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.product_embedding (
  product_id STRING, content_hash STRING, embedding ARRAY<DOUBLE>, model STRING, run_ts TIMESTAMP
) COMMENT 'gte-large-en embeddings of name and item description. Recomputed only when the text changes.';

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_embed_todo AS
SELECT p.product_id,
  md5(concat_ws('|', p.product_name, coalesce(p.item_description, ''))) AS content_hash,
  concat_ws('. ', p.product_name, coalesce(p.item_description, '')) AS content
FROM {{catalog}}.{{schema}}.v_active_product p
LEFT ANTI JOIN {{catalog}}.{{schema}}.product_embedding e
  ON e.product_id = p.product_id AND e.content_hash = md5(concat_ws('|', p.product_name, coalesce(p.item_description, '')));

DELETE FROM {{catalog}}.{{schema}}.product_embedding WHERE product_id IN (SELECT product_id FROM {{catalog}}.{{schema}}.v_embed_todo);

INSERT INTO {{catalog}}.{{schema}}.product_embedding
SELECT product_id, content_hash,
  CAST(ai_query('databricks-gte-large-en', content) AS ARRAY<DOUBLE>),
  'databricks-gte-large-en', current_timestamp()
FROM {{catalog}}.{{schema}}.v_embed_todo;

-- Third-party products to find alternatives for: top N by 52-week units in each division
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.tp_top AS
WITH u AS (
  SELECT p.product_id, p.division_name, p.category_name, p.product_name, p.class_name, p.size_qty, p.size_unit,
    sum(d.units) AS units_52
  FROM {{catalog}}.{{schema}}.v_active_product p
  CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  JOIN {{catalog}}.{{schema}}.product_day_sales d ON d.product_id = p.product_id AND d.business_date > a.asof - 364
  WHERE NOT p.is_owned
  GROUP BY p.product_id, p.division_name, p.category_name, p.product_name, p.class_name, p.size_qty, p.size_unit
)
SELECT * FROM (
  SELECT u.*, row_number() OVER (PARTITION BY division_name ORDER BY units_52 DESC) AS rn FROM u
) WHERE rn <= CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'top_n_third_party_per_division') AS INT);

-- Size family and base size (grams, count or servings) so sizes can be compared
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_size_norm AS
SELECT product_id,
  CASE size_unit WHEN 'OZ' THEN 'mass' WHEN 'LB' THEN 'mass' WHEN 'GM' THEN 'mass'
       WHEN 'CT' THEN 'count' WHEN 'BR' THEN 'count' WHEN 'SV' THEN 'servings' ELSE 'other' END AS size_family,
  CASE size_unit WHEN 'OZ' THEN size_qty * 28.35 WHEN 'LB' THEN size_qty * 453.6 ELSE size_qty END AS base_size
FROM {{catalog}}.{{schema}}.v_active_product;

-- Owned candidates in the same division and size family within the size ratio, top N by cosine similarity.
-- Similarity is used only to choose candidates. It is not passed to the judge.
CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.pair_candidate AS
WITH tp AS (
  SELECT t.product_id AS tp_id, t.division_name, t.product_name AS tp_name, t.class_name AS tp_form,
    concat(t.size_qty, ' ', t.size_unit) AS tp_size, sn.size_family, sn.base_size AS tp_base, e.embedding AS tp_emb
  FROM {{catalog}}.{{schema}}.tp_top t
  JOIN {{catalog}}.{{schema}}.v_size_norm sn ON sn.product_id = t.product_id
  JOIN {{catalog}}.{{schema}}.product_embedding e ON e.product_id = t.product_id
),
own AS (
  SELECT p.product_id AS own_id, p.division_name, p.product_name AS own_name, p.class_name AS own_form,
    concat(p.size_qty, ' ', p.size_unit) AS own_size, sn.size_family, sn.base_size AS own_base, e.embedding AS own_emb
  FROM {{catalog}}.{{schema}}.v_active_product p
  JOIN {{catalog}}.{{schema}}.v_size_norm sn ON sn.product_id = p.product_id
  JOIN {{catalog}}.{{schema}}.product_embedding e ON e.product_id = p.product_id
  WHERE p.is_owned
),
scored AS (
  SELECT tp.*, own.own_id, own.own_name, own.own_form, own.own_size, own.own_base,
    aggregate(zip_with(tp.tp_emb, own.own_emb, (x, y) -> x * y), CAST(0 AS DOUBLE), (acc, v) -> acc + v)
      / (sqrt(aggregate(transform(tp.tp_emb, x -> x * x), CAST(0 AS DOUBLE), (acc, v) -> acc + v))
         * sqrt(aggregate(transform(own.own_emb, x -> x * x), CAST(0 AS DOUBLE), (acc, v) -> acc + v))) AS similarity
  FROM tp JOIN own
    ON own.division_name = tp.division_name AND own.size_family = tp.size_family AND tp.size_family <> 'other'
   AND own.own_base / tp.tp_base BETWEEN CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'size_ratio_min') AS DOUBLE)
                                    AND CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'size_ratio_max') AS DOUBLE)
),
kept AS (
  SELECT * FROM (
    SELECT s.*, row_number() OVER (PARTITION BY tp_id ORDER BY similarity DESC) AS rk FROM scored s
  ) WHERE rk <= CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'candidates_per_product') AS INT)
)
SELECT md5(concat(tp_id, '|', own_id)) AS pair_id, tp_id, tp_name, tp_form, tp_size, division_name,
  own_id, own_name, own_form, own_size, similarity, rk
FROM kept
UNION ALL
-- third-party products with no owned candidate: a rule-based gap, no judge call
SELECT md5(concat(t.product_id, '|gap')), t.product_id, t.product_name, t.class_name, concat(t.size_qty, ' ', t.size_unit), t.division_name,
  CAST(NULL AS STRING), CAST(NULL AS STRING), CAST(NULL AS STRING), CAST(NULL AS STRING), CAST(NULL AS DOUBLE), CAST(NULL AS INT)
FROM {{catalog}}.{{schema}}.tp_top t
WHERE t.product_id NOT IN (SELECT tp_id FROM kept);

-- Judge each new candidate pair once. ai_decide sees the two names, forms and sizes. It does not see the similarity score.
-- score is a 0 to 2 ordered scale: 0 different use or form, 1 close alternative, 2 same use and format.
CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.equivalent_pairs (
  pair_id STRING, tp_product_id STRING, tp_name STRING, division_name STRING, owned_product_id STRING, owned_name STRING,
  similarity DOUBLE, judge_score DOUBLE, judge_confidence DOUBLE, same_form BOOLEAN, fit STRING, reason STRING,
  model STRING, model_version STRING, run_ts TIMESTAMP
) COMMENT 'Equivalent-pair judgements. fit is set from fixed score thresholds in workbench_config, and "same" needs the same form.';

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_pair_todo AS
SELECT c.* FROM {{catalog}}.{{schema}}.pair_candidate c
LEFT ANTI JOIN {{catalog}}.{{schema}}.equivalent_pairs e ON e.pair_id = c.pair_id
WHERE c.own_id IS NOT NULL;

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.pair_judge_stage AS
SELECT t.pair_id, t.tp_id, t.tp_name, t.division_name, t.own_id, t.own_name, t.similarity,
  t.tp_form = t.own_form AS same_form,
  from_json(cast(ai_decide(
    concat('Reference product: ', t.tp_name, '. Form: ', t.tp_form, '. Size: ', t.tp_size, '. Candidate product: ', t.own_name, '. Form: ', t.own_form, '. Size: ', t.own_size, '.'),
    '{"fit":{"type":"score","instructions":"How close is the candidate to the reference product? Same use and format means the same job and the same physical form (for example powder with powder, capsule with capsule). Size can differ within a band. Different flavour alone is still same use and format.","criteria":["Different use or different form","Close alternative: same job, one attribute differs","Same use and format: same job and same physical form"]}}',
    map('version', '1.0')) AS STRING),
    'struct<response:struct<answers:struct<fit:struct<score:double,confidence:double>>>,error_message:string>') AS j
FROM {{catalog}}.{{schema}}.v_pair_todo t;

INSERT INTO {{catalog}}.{{schema}}.equivalent_pairs
SELECT s.pair_id, s.tp_id, s.tp_name, s.division_name, s.own_id, s.own_name, s.similarity,
  s.j.response.answers.fit.score, s.j.response.answers.fit.confidence, s.same_form,
  CASE WHEN s.j.response.answers.fit.score IS NULL THEN 'No good match'
       WHEN s.j.response.answers.fit.score >= CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'judge_same_threshold') AS DOUBLE) AND s.same_form THEN 'Same use & format'
       WHEN s.j.response.answers.fit.score >= CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'judge_close_threshold') AS DOUBLE) THEN 'Close alternative'
       ELSE 'No good match' END,
  concat('Judge score ', CAST(round(s.j.response.answers.fit.score, 2) AS STRING), ' of 2 (0 = different use or form, 2 = same use and format). ',
         CASE WHEN s.same_form THEN 'Same form. ' ELSE 'Different form, so it cannot be Same use and format. ' END,
         'Similarity is not shown to the judge; it only chose the candidate.'),
  'ai_decide', '1.0', current_timestamp()
FROM {{catalog}}.{{schema}}.pair_judge_stage s;

-- Gap rows (no owned candidate) are recorded once, by rule
INSERT INTO {{catalog}}.{{schema}}.equivalent_pairs
SELECT c.pair_id, c.tp_id, c.tp_name, c.division_name, NULL, NULL, NULL, NULL, NULL, NULL, 'No good match',
  'No GNC-owned product in the same division and size family within the size ratio. Rule-based, no judge call.',
  'rule', 'v1', current_timestamp()
FROM {{catalog}}.{{schema}}.pair_candidate c
WHERE c.own_id IS NULL AND c.pair_id NOT IN (SELECT pair_id FROM {{catalog}}.{{schema}}.equivalent_pairs);

-- ============ 6. aggregates for the cards ============
-- Category level, 52 weeks against the prior 52 weeks. Owned = GNC private-label flag TRUE (NULL flags count as third-party, see data_quality_flags).
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_category_kpi AS
WITH d AS (
  SELECT p.category_name, p.division_name, p.is_owned, p.product_id, s.units, s.net_sales, s.item_cost,
    CASE WHEN s.business_date > a.asof - 364 THEN '52w' WHEN s.business_date > a.asof - 728 THEN 'prior' END AS period
  FROM {{catalog}}.{{schema}}.product_day_sales s
  CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  JOIN {{catalog}}.{{schema}}.v_active_product p ON p.product_id = s.product_id
),
agg AS (
  SELECT category_name, division_name,
    sum(CASE WHEN period = '52w' THEN net_sales END) AS net52,
    sum(CASE WHEN period = '52w' AND is_owned THEN net_sales END) AS owned_net52,
    sum(CASE WHEN period = '52w' AND is_owned THEN net_sales - item_cost END) AS owned_gm52,
    sum(CASE WHEN period = '52w' AND NOT is_owned THEN net_sales END) AS tp_net52,
    sum(CASE WHEN period = '52w' AND NOT is_owned THEN net_sales - item_cost END) AS tp_gm52,
    sum(CASE WHEN period = '52w' THEN units END) AS units52,
    sum(CASE WHEN period = 'prior' THEN units END) AS units_prior
  FROM d GROUP BY category_name, division_name
)
SELECT category_name, division_name, net52,
  owned_net52 / net52 * 100 AS owned_share_pct,
  (owned_gm52 / owned_net52) / (tp_gm52 / tp_net52) * 100 AS margin_index,
  (units52 / units_prior - 1) * 100 AS momentum_pct,
  units52, units_prior
FROM agg
WHERE net52 > 0;

-- Need level: tagged products (confident tags only), share and growth from the same sales, band mix from all tags
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_need_kpi AS
WITH counted AS (
  SELECT label_id, product_id FROM {{catalog}}.{{schema}}.v_need_tag_counted WHERE confidence >= CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'tag_medium_band') AS DOUBLE)
),
sales AS (
  SELECT c.label_id, p.is_owned, s.units, s.net_sales,
    CASE WHEN s.business_date > a.asof - 364 THEN '52w' WHEN s.business_date > a.asof - 728 THEN 'prior' END AS period
  FROM counted c
  JOIN {{catalog}}.{{schema}}.product_day_sales s ON s.product_id = c.product_id
  CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  JOIN {{catalog}}.{{schema}}.v_active_product p ON p.product_id = c.product_id
),
n AS (SELECT label_id, count(DISTINCT product_id) AS tagged FROM counted GROUP BY label_id),
mix AS (
  SELECT label_id, count(*) AS tags,
    sum(CASE WHEN band = 'High' THEN 1 ELSE 0 END) AS high,
    sum(CASE WHEN band = 'Medium' THEN 1 ELSE 0 END) AS medium,
    sum(CASE WHEN band = 'Low' THEN 1 ELSE 0 END) AS low
  FROM {{catalog}}.{{schema}}.v_need_tag_counted GROUP BY label_id
),
g AS (
  SELECT label_id,
    sum(CASE WHEN period = '52w' AND is_owned THEN net_sales END) / sum(CASE WHEN period = '52w' THEN net_sales END) * 100 AS owned_share_pct,
    (sum(CASE WHEN period = '52w' THEN units END) / sum(CASE WHEN period = 'prior' THEN units END) - 1) * 100 AS momentum_pct
  FROM sales GROUP BY label_id
)
SELECT l.label_id, l.label, n.tagged,
  coalesce(g.owned_share_pct, 0) AS owned_share_pct, coalesce(g.momentum_pct, 0) AS momentum_pct,
  round(100.0 * mix.high / mix.tags) AS mix_high, round(100.0 * mix.medium / mix.tags) AS mix_medium, round(100.0 * mix.low / mix.tags) AS mix_low,
  (n.tagged < CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'min_tagged_for_growth') AS INT)) AS small_sample
FROM {{catalog}}.{{schema}}.need_state_label l
LEFT JOIN n ON n.label_id = l.label_id
LEFT JOIN mix ON mix.label_id = l.label_id
LEFT JOIN g ON g.label_id = l.label_id
WHERE l.status = 'Active';

-- Uncovered demand per category: third-party 52-week sales of products with no Same or Close owned pair
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_category_uncovered AS
WITH best AS (
  SELECT tp_product_id, max(CASE WHEN fit = 'Same use & format' THEN 2 WHEN fit = 'Close alternative' THEN 1 ELSE 0 END) AS best_rank
  FROM {{catalog}}.{{schema}}.equivalent_pairs GROUP BY tp_product_id
),
u AS (
  SELECT t.category_name, sum(d.net_sales) AS uncovered_net
  FROM {{catalog}}.{{schema}}.tp_top t
  CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  JOIN {{catalog}}.{{schema}}.product_day_sales d ON d.product_id = t.product_id AND d.business_date > a.asof - 364
  LEFT JOIN best b ON b.tp_product_id = t.product_id
  WHERE coalesce(b.best_rank, 0) = 0
  GROUP BY t.category_name
)
SELECT category_name, uncovered_net, round(uncovered_net / max(uncovered_net) OVER () * 100) AS uncovered_index
FROM u;

-- Write-back tables first: views below read them.
CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.review_pair (
  decision_id STRING, pair_id STRING, decision STRING, reason STRING, reviewer STRING, decided_ts TIMESTAMP, payload STRING
) COMMENT 'Merchandiser decisions on equivalent pairs. Confirm or reject with a reason.';

CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.steward_task (
  decision_id STRING, product_id STRING, need_label STRING, decision STRING, reason STRING, reviewer STRING, decided_ts TIMESTAMP, payload STRING
) COMMENT 'Steward decisions on held need tags, and data-fix requests.';

CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.proposed_action (
  decision_id STRING, lot_id STRING, product_id STRING, dc_id STRING, action STRING, target_dc STRING, reason STRING,
  reviewer STRING, decided_ts TIMESTAMP, payload STRING
) COMMENT 'Proposed stock actions (transfer, promote, mark down). Proposals only; nothing changes in the ERP or WMS.';

CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.rule_version (
  decision_id STRING, rule_id STRING, version STRING, definition STRING, criteria_json STRING, status STRING,
  reason STRING, reviewer STRING, decided_ts TIMESTAMP, payload STRING
) COMMENT 'Edits to business rules. Saved as Draft versions until the owner signs off.';

-- Latest decision per pair (write-back). No decision means Proposed.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_pair_status AS
SELECT e.pair_id, coalesce(r.decision, 'Proposed') AS status, r.reason AS decision_reason, r.reviewer, r.decided_ts
FROM {{catalog}}.{{schema}}.equivalent_pairs e
LEFT JOIN (
  SELECT pair_id, decision, reason, reviewer, decided_ts,
    row_number() OVER (PARTITION BY pair_id ORDER BY decided_ts DESC) AS rn
  FROM {{catalog}}.{{schema}}.review_pair
) r ON r.pair_id = e.pair_id AND r.rn = 1;

-- ============ 6b. deep-dive aggregates for the See steps (SQL only, no AI in the arithmetic) ============
-- Members of a dimension: a category (all active products) or a need (products with a confident tag).
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_dim_member AS
SELECT 'category' AS dim_type, p.category_name AS dim_id, p.product_id, CAST(NULL AS DOUBLE) AS confidence
FROM {{catalog}}.{{schema}}.v_active_product p
UNION ALL
SELECT 'need', tg.label_id, tg.product_id, tg.confidence
FROM {{catalog}}.{{schema}}.need_state_tags tg
JOIN {{catalog}}.{{schema}}.v_active_product p ON p.product_id = tg.product_id
WHERE tg.confidence >= CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'tag_medium_band') AS DOUBLE);

-- Monthly net sales, ours vs others, for the last 24 months
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_trend_month AS
SELECT m.dim_type, m.dim_id, date_trunc('month', d.business_date) AS month_start, p.is_owned,
  sum(d.net_sales) AS net_sales, sum(d.units) AS units
FROM {{catalog}}.{{schema}}.v_dim_member m
JOIN {{catalog}}.{{schema}}.product_day_sales d ON d.product_id = m.product_id
JOIN {{catalog}}.{{schema}}.v_active_product p ON p.product_id = m.product_id
CROSS JOIN {{catalog}}.{{schema}}.v_asof a
WHERE d.business_date > a.asof - 730
GROUP BY m.dim_type, m.dim_id, date_trunc('month', d.business_date), p.is_owned;

-- Top products in a dimension by 52-week sales, with share of the dimension
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_dim_top_product AS
WITH base AS (
  SELECT m.dim_type, m.dim_id, p.product_id, p.product_name, p.item_description, p.is_owned,
    max(m.confidence) AS confidence, sum(d.net_sales) AS net52
  FROM {{catalog}}.{{schema}}.v_dim_member m
  JOIN {{catalog}}.{{schema}}.v_active_product p ON p.product_id = m.product_id
  JOIN {{catalog}}.{{schema}}.product_day_sales d ON d.product_id = p.product_id
  CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  WHERE d.business_date > a.asof - 364
  GROUP BY m.dim_type, m.dim_id, p.product_id, p.product_name, p.item_description, p.is_owned
)
SELECT b.*, b.net52 / sum(b.net52) OVER (PARTITION BY dim_type, dim_id) * 100 AS share_pct,
  row_number() OVER (PARTITION BY dim_type, dim_id ORDER BY net52 DESC) AS rk
FROM base b;

-- Margin by form (class: powder, capsule, tablet or gummy, ...) inside each category, 52 weeks
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_category_form_margin AS
SELECT p.category_name, p.class_name AS form, p.is_owned,
  count(DISTINCT p.product_id) AS products,
  sum(d.net_sales) AS net52, sum(d.net_sales - d.item_cost) AS gm52,
  (sum(d.net_sales - d.item_cost) / sum(d.net_sales)) * 100 AS margin_rate
FROM {{catalog}}.{{schema}}.v_active_product p
JOIN {{catalog}}.{{schema}}.product_day_sales d ON d.product_id = p.product_id
CROSS JOIN {{catalog}}.{{schema}}.v_asof a
WHERE d.business_date > a.asof - 364
GROUP BY p.category_name, p.class_name, p.is_owned;

-- Growth by channel inside each category: 52 weeks against the prior 52 weeks
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_category_channel_growth AS
WITH s AS (
  SELECT p.category_name, sl.channel, p.is_owned, sl.net_sales,
    CASE WHEN sl.business_date > a.asof - 364 THEN '52w' ELSE 'prior' END AS period
  FROM {{catalog}}.{{schema}}.src_sales_line sl
  JOIN {{catalog}}.{{schema}}.v_active_product p ON p.product_id = sl.product_id
  CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  WHERE sl.business_date > a.asof - 728 AND sl.business_date <= a.asof
)
SELECT category_name, channel, is_owned,
  sum(CASE WHEN period = '52w' THEN net_sales END) AS net52,
  (sum(CASE WHEN period = '52w' THEN net_sales END) / sum(CASE WHEN period = 'prior' THEN net_sales END) - 1) * 100 AS growth_pct
FROM s
GROUP BY category_name, channel, is_owned;

-- Third-party products by 52-week unit growth, with the best owned pair if one was judged Same or Close
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_tp_winner AS
WITH u AS (
  SELECT p.category_name, p.product_id, p.product_name,
    sum(CASE WHEN d.business_date > a.asof - 364 THEN d.units END) AS u52,
    sum(CASE WHEN d.business_date > a.asof - 728 AND d.business_date <= a.asof - 364 THEN d.units END) AS u_prior
  FROM {{catalog}}.{{schema}}.v_active_product p
  JOIN {{catalog}}.{{schema}}.product_day_sales d ON d.product_id = p.product_id
  CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  WHERE NOT p.is_owned
  GROUP BY p.category_name, p.product_id, p.product_name
),
best AS (
  SELECT tp_product_id, owned_name, fit,
    row_number() OVER (PARTITION BY tp_product_id ORDER BY coalesce(judge_score, -1) DESC) AS rn
  FROM {{catalog}}.{{schema}}.equivalent_pairs
  WHERE fit IN ('Same use & format', 'Close alternative')
)
SELECT u.category_name, u.product_id, u.product_name, u.u52, u.u_prior,
  round((u.u52 / u.u_prior - 1) * 100, 1) AS growth_pct,
  b.owned_name AS alt_name, b.fit AS alt_fit,
  row_number() OVER (PARTITION BY u.category_name ORDER BY (u.u52 / u.u_prior) DESC) AS rk
FROM u
LEFT JOIN best b ON b.tp_product_id = u.product_id AND b.rn = 1
WHERE u.u_prior >= 20 AND u.u52 >= 20;

-- Owned share before and after the data fix (unflagged GNC-branded products counted as owned)
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_dq_effect AS
WITH base AS (
  SELECT m.dim_type, m.dim_id, p.is_owned,
    (p.brand_name LIKE 'GNC%' AND p.is_gnc_private_label IS NULL) AS unflagged,
    p.product_id, sum(d.net_sales) AS net
  FROM {{catalog}}.{{schema}}.v_dim_member m
  JOIN {{catalog}}.{{schema}}.v_active_product p ON p.product_id = m.product_id
  JOIN {{catalog}}.{{schema}}.product_day_sales d ON d.product_id = p.product_id
  CROSS JOIN {{catalog}}.{{schema}}.v_asof a
  WHERE d.business_date > a.asof - 364
  GROUP BY m.dim_type, m.dim_id, p.is_owned, unflagged, p.product_id
)
SELECT dim_type, dim_id,
  sum(CASE WHEN is_owned THEN net END) / sum(net) * 100 AS owned_before_pct,
  sum(CASE WHEN is_owned OR unflagged THEN net END) / sum(net) * 100 AS owned_after_pct,
  count(DISTINCT CASE WHEN unflagged THEN product_id END) AS unflagged_products
FROM base
GROUP BY dim_type, dim_id;

-- ============ 7. expiry risk (lots, DC level) ============
-- Projected unsold = max(0, units on hand - lot share of DC pace x days left / 7). Risk = projected unsold / units on hand x 100.
-- A lot's share of its DC's pace is proportional to its units on hand within that DC and product.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_lot_risk AS
WITH lots AS (
  SELECT l.snapshot_date, l.dc_id, l.product_id, l.lot_number, l.on_hand_units, l.expiry_date,
    datediff(l.expiry_date, l.snapshot_date) AS days_left
  FROM {{catalog}}.{{schema}}.src_inventory_lot l
  WHERE l.expiry_date IS NOT NULL
),
dc_oh AS (SELECT dc_id, product_id, sum(on_hand_units) AS dc_on_hand FROM lots GROUP BY dc_id, product_id),
x AS (
  SELECT lo.*, p.product_name, p.category_name, p.size_description,
    coalesce(pc.wk_units, 0) AS dc_wk_units,
    dco.dc_on_hand,
    lo.on_hand_units / dco.dc_on_hand * coalesce(pc.wk_units, 0) AS lot_wk_units
  FROM lots lo
  JOIN dc_oh dco ON dco.dc_id = lo.dc_id AND dco.product_id = lo.product_id
  LEFT JOIN {{catalog}}.{{schema}}.dc_pace pc ON pc.dc_id = lo.dc_id AND pc.product_id = lo.product_id
  LEFT JOIN {{catalog}}.{{schema}}.v_active_product p ON p.product_id = lo.product_id
  WHERE lo.days_left BETWEEN 0 AND 90
),
r AS (
  SELECT x.*,
    greatest(0, on_hand_units - lot_wk_units * days_left / 7) AS projected_unsold,
    greatest(0, on_hand_units - lot_wk_units * days_left / 7) / on_hand_units * 100 AS risk_pct
  FROM x
),
cover AS (
  SELECT dc_id, product_id, dc_on_hand / nullif(dc_wk_units, 0) AS dc_cover_weeks FROM r GROUP BY dc_id, product_id, dc_on_hand, dc_wk_units
),
tgt AS (
  SELECT r.dc_id AS from_dc, r.product_id, c2.dc_id AS to_dc,
    row_number() OVER (PARTITION BY r.dc_id, r.product_id ORDER BY c2.dc_cover_weeks) AS rn
  FROM (SELECT DISTINCT dc_id, product_id FROM r) r
  JOIN cover c1 ON c1.dc_id = r.dc_id AND c1.product_id = r.product_id
  JOIN cover c2 ON c2.product_id = r.product_id AND c2.dc_id <> r.dc_id
  WHERE c2.dc_cover_weeks < c1.dc_cover_weeks * 0.6
)
SELECT
  concat('LT-', substr(md5(concat(r.dc_id, r.product_id, coalesce(r.lot_number, ''), cast(r.expiry_date AS STRING))), 1, 8)) AS lot_id,
  r.lot_number, r.product_id, r.product_name AS product, r.category_name AS category, r.size_description,
  r.dc_id, dc.dc_name AS dc, r.days_left AS days,
  r.on_hand_units AS on_hand,
  r.lot_wk_units AS pace,
  round(r.projected_unsold) AS remaining,
  round(r.risk_pct) AS risk,
  CASE WHEN r.risk_pct >= CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'lot_high_risk') AS DOUBLE) THEN 'High'
       WHEN r.risk_pct >= CAST((SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'lot_medium_risk') AS DOUBLE) THEN 'Medium'
       ELSE 'Low' END AS tier,
  CASE WHEN r.days_left <= 30 THEN 30 WHEN r.days_left <= 60 THEN 60 ELSE 90 END AS bucket,
  tdc.dc_name AS transfer_to
FROM r
JOIN {{catalog}}.{{schema}}.v_dc dc ON dc.dc_id = r.dc_id
LEFT JOIN (SELECT t.from_dc, t.product_id, d.dc_name FROM tgt t JOIN {{catalog}}.{{schema}}.v_dc d ON d.dc_id = t.to_dc WHERE t.rn = 1) tdc
  ON tdc.from_dc = r.dc_id AND tdc.product_id = r.product_id;

-- Suggested action (rule v0, no AI). Proposals only: nothing changes in the ERP or WMS.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_lot_action AS
SELECT l.*,
  CASE WHEN tier = 'High' AND transfer_to IS NOT NULL THEN 'Transfer'
       WHEN tier = 'High' THEN 'Mark down'
       WHEN tier = 'Medium' THEN 'Promote'
       ELSE 'OK' END AS suggested_action
FROM {{catalog}}.{{schema}}.v_lot_risk l;

-- ============ 8. insight headlines (SQL templates over the aggregates; no generated text) ============
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_insight AS
WITH b AS (
  SELECT c.* FROM {{catalog}}.{{schema}}.v_category_kpi c
  WHERE c.category_name = (SELECT value FROM {{catalog}}.{{schema}}.workbench_config WHERE key = 'brand_story_category')
),
nd AS (
  SELECT * FROM {{catalog}}.{{schema}}.v_need_kpi WHERE NOT small_sample ORDER BY momentum_pct DESC LIMIT 1
),
st AS (
  SELECT count(*) AS lots30, sum(remaining) AS units30, sum(CASE WHEN suggested_action = 'Transfer' THEN 1 ELSE 0 END) AS moves
  FROM {{catalog}}.{{schema}}.v_lot_action WHERE bucket = 30
)
SELECT 'brand' AS story,
  concat(b.category_name, ': growing ', format_string('%+.1f%%', CAST(b.momentum_pct AS DOUBLE)), ', and our version earns ',
         format_string('%d', CAST(round(b.margin_index) - 100 AS INT)), ' points more margin.') AS headline
FROM b
UNION ALL
SELECT 'need',
  concat(nd.label, ': growing ', format_string('%+.1f%%', CAST(nd.momentum_pct AS DOUBLE)), ', and we sell only ',
         format_string('%d', CAST(round(nd.owned_share_pct) AS INT)), '% of it.')
FROM nd
UNION ALL
SELECT 'stock',
  concat(st.lots30, ' lots expire within 30 days and are likely to go unsold where they are.')
FROM st;

-- ============ 9. data quality ============
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.data_quality_flags AS
SELECT 'gnc_branded_missing_private_label' AS check_name,
  count(*) AS products_all,
  sum(CASE WHEN p.product_id IN (SELECT product_id FROM {{catalog}}.{{schema}}.v_active_product) THEN 1 ELSE 0 END) AS products_active,
  'Products with a GNC brand and no private-label flag are counted as third-party, so owned share is understated until fixed.' AS note,
  'Data Stewardship' AS owner
FROM {{catalog}}.{{schema}}.src_product p
WHERE p.brand_name LIKE 'GNC%' AND p.is_gnc_private_label IS NULL;

-- ============ 10. write-back tables, activity view ============
-- Every decision row names who, when, what, why and the full payload. Activity reads these tables.
CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_rule_current AS
SELECT rule_id, version, definition, criteria_json, owner, status, created_ts AS updated_ts, 'seed' AS source
FROM {{catalog}}.{{schema}}.business_rule
UNION ALL
SELECT rule_id, version, definition, criteria_json, 'Merchandising, Health & Wellness', status, decided_ts, 'edit'
FROM {{catalog}}.{{schema}}.rule_version;

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_activity AS
SELECT decided_ts AS ts, 'Pair review' AS kind, reviewer AS who, decision, concat(pair_id) AS target, reason, payload FROM {{catalog}}.{{schema}}.review_pair
UNION ALL
SELECT decided_ts, 'Steward', reviewer, decision, product_id, reason, payload FROM {{catalog}}.{{schema}}.steward_task
UNION ALL
SELECT decided_ts, 'Stock action', reviewer, action, lot_id, reason, payload FROM {{catalog}}.{{schema}}.proposed_action
UNION ALL
SELECT decided_ts, 'Rule draft', reviewer, status, rule_id, reason, payload FROM {{catalog}}.{{schema}}.rule_version;
