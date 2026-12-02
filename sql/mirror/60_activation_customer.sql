-- Mirror-only. SYNTHETIC loyalty audiences for the New Year activation shape (Bloomreach-style import).
-- GNC has no customer activation data in the demo yet, so this is built on the synthetic loyalty members in silver.
-- Segments are defined from each member's purchase mix (need-state affinity) and the timing of their purchases.
-- One row per member x segment. Holdout is 10% per member x segment. Consent is a synthetic flag at 85%.
-- Never run against GNC. Not for any real send.

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.act_bloomreach_ny_audiences
COMMENT 'SYNTHETIC. New Year loyalty audiences with need-state affinity, 10% holdout, synthetic consent flag and recommended offer. One row per member x segment. Mirror demo only.'
TBLPROPERTIES (delta.enableChangeDataFeed = true)
AS
WITH asof AS (
  SELECT max(business_date) AS as_of FROM {{catalog}}.{{schema}}.src_sales_line
), l AS (
  SELECT s.customer_id, s.business_date, s.net_sales, d.need_state, d.brand_owner
  FROM {{catalog}}.{{schema}}.src_sales_line s
  JOIN {{catalog}}.{{schema}}.dim_product d ON d.product_id = s.product_id
  WHERE s.customer_id <> '0' AND s.transaction_type = 'S'
), f AS (
  SELECT l.customer_id,
    max(l.business_date) AS last_purchase_date,
    min(l.business_date) AS first_purchase_date,
    count_if(l.business_date > date_sub(a.as_of, 365) AND l.need_state = 'GLP-1 companion') AS glp1_lines_12m,
    count_if(l.business_date > date_sub(a.as_of, 365) AND l.need_state = 'Protein' AND l.brand_owner <> 'GNC-owned') AS protein_3p_lines_12m,
    count_if(l.business_date > date_sub(a.as_of, 365) AND l.need_state = 'Protein' AND l.brand_owner = 'GNC-owned') AS protein_owned_lines_12m,
    count_if(l.business_date BETWEEN DATE'2025-01-01' AND DATE'2025-02-28') AS jan_feb_2025_lines,
    count_if(l.business_date > DATE'2025-02-28') AS lines_since_mar_2025
  FROM l CROSS JOIN asof a
  GROUP BY l.customer_id
), sp AS (
  SELECT l.customer_id, l.need_state, sum(l.net_sales) AS sales_12m
  FROM l CROSS JOIN asof a
  WHERE l.business_date > date_sub(a.as_of, 365)
  GROUP BY ALL
), aff AS (
  SELECT customer_id, need_state AS top_need_state
  FROM (SELECT customer_id, need_state, row_number() OVER (PARTITION BY customer_id ORDER BY sales_12m DESC) AS rn FROM sp)
  WHERE rn = 1
), m AS (
  SELECT f.*, aff.top_need_state, lo.loyalty_number, lo.tier
  FROM f
  JOIN {{catalog}}.silver.loyalty_account lo ON lo.loyalty_number = f.customer_id
  LEFT JOIN aff ON aff.customer_id = f.customer_id
), u AS (
  SELECT customer_id, loyalty_number, tier, last_purchase_date,
    'GLP-1 companion buyers' AS segment, 'GLP-1 companion' AS need_state_affinity, 'NY-GLP1-COMPANION' AS recommended_offer
  FROM m WHERE glp1_lines_12m > 0
  UNION ALL
  SELECT customer_id, loyalty_number, tier, last_purchase_date,
    'Lapsed New Year resolvers', coalesce(top_need_state, 'Unknown'), 'NY-WELCOME-BACK'
  FROM m WHERE jan_feb_2025_lines > 0 AND lines_since_mar_2025 = 0
  UNION ALL
  SELECT customer_id, loyalty_number, tier, last_purchase_date,
    'New Year 2026 newcomers not back', coalesce(top_need_state, 'Unknown'), 'NY-SECOND-VISIT'
  FROM m WHERE first_purchase_date BETWEEN DATE'2026-01-01' AND DATE'2026-03-08' AND last_purchase_date < date_sub(DATE'2026-11-22', 90)
  UNION ALL
  SELECT customer_id, loyalty_number, tier, last_purchase_date,
    'Protein switch candidates', 'Protein', 'NY-OWNED-PROTEIN-TRIAL'
  FROM m WHERE protein_3p_lines_12m > 0 AND protein_owned_lines_12m = 0
)
SELECT u.customer_id, u.loyalty_number, u.tier, u.segment, u.need_state_affinity, u.recommended_offer,
  u.last_purchase_date,
  pmod(xxhash64(u.customer_id, u.segment, 'holdout'), 100) < 10 AS holdout_flag,
  pmod(xxhash64(u.customer_id, 'consent'), 100) < 85 AS consent_flag,
  'synthetic' AS data_source,
  a.as_of
FROM u CROSS JOIN asof a;

SELECT segment, count(*) members, count_if(holdout_flag) holdout, count_if(consent_flag) consented
FROM {{catalog}}.{{schema}}.act_bloomreach_ny_audiences GROUP BY ALL ORDER BY 1;
