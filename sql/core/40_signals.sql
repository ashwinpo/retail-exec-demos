-- Weekly signal: one row per (week, need state, region), plus need-state and region rollups and an exec rollup.
-- Weeks are Monday-Sunday. Each row's windows are the 4 weeks ending in that week:
--   pace       = net sales vs the same 4 weeks a year earlier
--   owned      = GNC-owned share vs the 4 weeks before that
--   readiness  = New Year readiness from ny_store_readiness, a point-in-time snapshot at as_of,
--                so readiness columns are filled for the latest complete week only.
-- Latest week = last complete Monday-Sunday week on or before as_of.
--
-- Alert rules (latest week only; each fires on a single row):
--   alert_pace_thin_cover   need state x region: pace > +10% vs LY AND > 20% of store x need-state pairs At risk (< 3 weeks cover)
--   alert_owned_share_slip  national need state in the top 3 by 4-week net sales: GNC-owned share down > 1.0 pt vs prior 4 weeks
--   alert_region_readiness  region (all need states): readiness share below 80% (share of pairs not At risk)
-- Owned-share rule is national only: a one-region share move on 50 stores is mostly noise.

CREATE OR REPLACE TABLE {{catalog}}.{{schema}}.ny_weekly_signal
COMMENT 'Weekly New Year signal per week x need state x region, with rollups. 4-week net sales pace vs last year, GNC-owned share change, readiness (latest week only) and conditional alert flags. Directional; not a forecast.' AS
WITH asof AS (
  SELECT max(business_date) AS as_of FROM {{catalog}}.{{schema}}.fact_sales_daily
), latest AS (
  SELECT as_of,
    CASE WHEN date_add(CAST(date_trunc('WEEK', as_of) AS DATE), 6) <= as_of THEN CAST(date_trunc('WEEK', as_of) AS DATE)
         ELSE date_sub(CAST(date_trunc('WEEK', as_of) AS DATE), 7) END AS latest_week
  FROM asof
), weeks AS (
  SELECT explode(sequence(date_sub(l.latest_week, 175), l.latest_week, INTERVAL 1 WEEK)) AS week_start
  FROM latest l
), wk AS (
  SELECT CAST(date_trunc('WEEK', f.business_date) AS DATE) AS wk,
    CASE WHEN grouping(f.need_state) = 1 THEN 'All need states' ELSE f.need_state END AS need_state,
    CASE WHEN grouping(f.region) = 1 THEN 'All regions' ELSE f.region END AS region,
    sum(CAST(f.net_sales AS DOUBLE)) AS ns,
    sum(CASE WHEN f.brand_owner = 'GNC-owned' THEN CAST(f.net_sales AS DOUBLE) ELSE 0 END) AS owned_ns
  FROM {{catalog}}.{{schema}}.fact_sales_daily f
  GROUP BY CAST(date_trunc('WEEK', f.business_date) AS DATE),
    GROUPING SETS ((f.need_state, f.region), (f.need_state), (f.region), ())
), combos AS (
  SELECT DISTINCT need_state, region FROM wk
), spine AS (
  SELECT w.week_start, c.need_state, c.region FROM weeks w CROSS JOIN combos c
), roll AS (
  SELECT s.week_start, s.need_state, s.region,
    sum(CASE WHEN x.wk BETWEEN date_sub(s.week_start, 21) AND s.week_start THEN x.ns END) AS ns_4w,
    sum(CASE WHEN x.wk BETWEEN date_sub(s.week_start, 21) AND s.week_start THEN x.owned_ns END) AS owned_4w,
    sum(CASE WHEN x.wk BETWEEN date_sub(s.week_start, 385) AND date_sub(s.week_start, 364) THEN x.ns END) AS ns_4w_ly,
    sum(CASE WHEN x.wk BETWEEN date_sub(s.week_start, 49) AND date_sub(s.week_start, 28) THEN x.ns END) AS ns_4w_prior,
    sum(CASE WHEN x.wk BETWEEN date_sub(s.week_start, 49) AND date_sub(s.week_start, 28) THEN x.owned_ns END) AS owned_4w_prior
  FROM spine s
  JOIN wk x ON x.need_state = s.need_state AND x.region = s.region
    AND x.wk BETWEEN date_sub(s.week_start, 385) AND s.week_start
  GROUP BY ALL
), rd AS (
  SELECT CASE WHEN grouping(need_state) = 1 THEN 'All need states' ELSE need_state END AS need_state,
    CASE WHEN grouping(region) = 1 THEN 'All regions' ELSE region END AS region,
    count(*) AS pairs_total,
    count_if(readiness = 'At risk') AS pairs_at_risk
  FROM {{catalog}}.{{schema}}.ny_store_readiness
  GROUP BY GROUPING SETS ((need_state, region), (need_state), (region), ())
), top_ns AS (
  SELECT week_start, need_state, row_number() OVER (PARTITION BY week_start ORDER BY ns_4w DESC) AS sales_rank
  FROM roll WHERE region = 'All regions' AND need_state <> 'All need states' AND ns_4w > 0
), base AS (
  SELECT r.week_start, r.need_state, r.region, r.ns_4w, r.ns_4w_ly, r.ns_4w_prior, r.owned_4w, r.owned_4w_prior,
    r.week_start = l.latest_week AS is_latest,
    CASE WHEN r.need_state = 'All need states' AND r.region = 'All regions' THEN 'Exec'
         WHEN r.need_state = 'All need states' THEN 'Region'
         WHEN r.region = 'All regions' THEN 'Need state'
         ELSE 'Need state x region' END AS scope,
    CASE WHEN r.week_start = l.latest_week THEN rd.pairs_total END AS pairs_total,
    CASE WHEN r.week_start = l.latest_week THEN rd.pairs_at_risk END AS pairs_at_risk,
    t.sales_rank,
    l.as_of
  FROM roll r
  CROSS JOIN latest l
  LEFT JOIN rd ON rd.need_state = r.need_state AND rd.region = r.region
  LEFT JOIN top_ns t ON t.week_start = r.week_start AND t.need_state = r.need_state AND r.region = 'All regions'
), m AS (
  SELECT b.*,
    b.ns_4w / nullif(b.ns_4w_ly, 0) - 1 AS pace_vs_ly,
    b.owned_4w / nullif(b.ns_4w, 0) AS owned_share_4w,
    b.owned_4w_prior / nullif(b.ns_4w_prior, 0) AS owned_share_prior_4w,
    b.pairs_at_risk / nullif(b.pairs_total, 0) AS at_risk_share
  FROM base b
), flags AS (
  SELECT m.*,
    (m.owned_share_4w - m.owned_share_prior_4w) * 100 AS owned_share_change_pts,
    1 - m.at_risk_share AS readiness_share,
    CASE WHEN m.is_latest AND m.scope = 'Need state x region'
         AND m.pace_vs_ly > 0.10 AND m.at_risk_share > 0.20 THEN true ELSE false END AS alert_pace_thin_cover,
    CASE WHEN m.is_latest AND m.scope = 'Need state' AND m.sales_rank <= 3
         AND (m.owned_share_4w - m.owned_share_prior_4w) * 100 < -1.0 THEN true ELSE false END AS alert_owned_share_slip,
    CASE WHEN m.is_latest AND m.scope = 'Region' AND (1 - m.at_risk_share) < 0.80 THEN true ELSE false END AS alert_region_readiness
  FROM m
)
SELECT
  f.week_start,
  date_add(f.week_start, 6) AS week_end,
  f.as_of,
  f.is_latest,
  f.scope,
  f.need_state,
  f.region,
  round(f.ns_4w, 0) AS net_sales_4w,
  round(f.ns_4w_ly, 0) AS net_sales_4w_ly,
  round(f.pace_vs_ly, 3) AS pace_vs_ly,
  round(f.owned_share_4w, 4) AS owned_share_4w,
  round(f.owned_share_prior_4w, 4) AS owned_share_prior_4w,
  round(f.owned_share_change_pts, 2) AS owned_share_change_pts,
  f.sales_rank AS top_need_state_rank,
  f.pairs_total AS store_need_pairs,
  f.pairs_at_risk AS store_need_pairs_at_risk,
  round(f.at_risk_share, 3) AS at_risk_share,
  round(f.readiness_share, 3) AS readiness_share,
  f.alert_pace_thin_cover,
  f.alert_owned_share_slip,
  f.alert_region_readiness,
  CASE WHEN f.scope = 'Exec' AND f.is_latest THEN
    sum(CASE WHEN f.scope <> 'Exec' THEN (CAST(f.alert_pace_thin_cover AS INT) + CAST(f.alert_owned_share_slip AS INT) + CAST(f.alert_region_readiness AS INT)) END)
      OVER (PARTITION BY f.week_start)
  ELSE CAST(f.alert_pace_thin_cover AS INT) + CAST(f.alert_owned_share_slip AS INT) + CAST(f.alert_region_readiness AS INT) END AS alert_count,
  nullif(concat_ws('; ',
    CASE WHEN f.alert_pace_thin_cover THEN concat(f.need_state, ' in ', f.region, ': sales ', format_string('%+.0f%%', f.pace_vs_ly * 100),
      ' vs last year over 4 weeks, ', format_string('%.0f%%', f.at_risk_share * 100), ' of stores under 3 weeks cover') END,
    CASE WHEN f.alert_owned_share_slip THEN concat(f.need_state, ': GNC-owned share ', format_string('%.1f%%', f.owned_share_4w * 100),
      ' over 4 weeks, down ', format_string('%.1f', -f.owned_share_change_pts), ' pts vs the prior 4 weeks') END,
    CASE WHEN f.alert_region_readiness THEN concat(f.region, ' readiness ', format_string('%.0f%%', f.readiness_share * 100),
      ' across need states (below 80%)') END
  ), '') AS alert_reason
FROM flags f;

-- latest-week alerts for the exec view
SELECT scope, need_state, region, pace_vs_ly, at_risk_share, owned_share_change_pts, alert_reason
FROM {{catalog}}.{{schema}}.ny_weekly_signal
WHERE is_latest AND (alert_pace_thin_cover OR alert_owned_share_slip OR alert_region_readiness OR scope = 'Exec');
