-- Match reasons: one short sentence per judged pair saying what matches and what differs.
-- ai_decide returns a score only, so the reason is a second, separate AI call (ai_query). It sees the two products'
-- attributes and the verdict already set from the score. It must explain from the attributes given, and it starts
-- with "Check:" when the attributes do not support the verdict, so an analyst sees the doubt instead of a rationalisation.
-- Incremental: a pair is re-explained only when its inputs change (input_hash). Run after 65_workbench_app.sql.
-- Parameterised with {{catalog}}.{{schema}}.

CREATE TABLE IF NOT EXISTS {{catalog}}.{{schema}}.pair_reason (
  pair_id STRING, input_hash STRING, reason STRING, model STRING, run_ts TIMESTAMP
) COMMENT 'AI-written match reason per judged pair (ai_query). Explains the verdict from product attributes; starts with Check: when they disagree.';

CREATE OR REPLACE VIEW {{catalog}}.{{schema}}.v_pair_reason_input AS
SELECT p.pair_id, p.fit,
  concat(
    'Other-brand product: ', tp.product_name, '. Brand: ', tp.brand_name,
    '. Shopper need: ', CASE WHEN tp.need = tp.category_name THEN 'not tagged' ELSE tp.need END, '. Form: ', tp.form, '. Size: ', concat(tp.size_qty, ' ', tp.size_unit), '. Price band: ', tp.price_band, '.\n',
    'GNC product: ', own.product_name,
    '. Shopper need: ', CASE WHEN own.need = own.category_name THEN 'not tagged' ELSE own.need END, '. Form: ', own.form, '. Size: ', concat(own.size_qty, ' ', own.size_unit), '. Price band: ', own.price_band, '.\n',
    'Verdict: ', p.fit, '.') AS facts
FROM {{catalog}}.{{schema}}.wb_pair p
JOIN {{catalog}}.{{schema}}.wb_product tp ON tp.product_id = p.tp_product_id
JOIN {{catalog}}.{{schema}}.wb_product own ON own.product_id = p.owned_product_id;

MERGE INTO {{catalog}}.{{schema}}.pair_reason t
USING (
  SELECT i.pair_id, sha2(i.facts, 256) AS input_hash,
    trim(ai_query(
      'databricks-claude-haiku-4-5',
      concat(
        'You help a merchandising analyst decide whether a GNC product is a fair alternative for a shopper who buys the other-brand product. ',
        'Write one sentence of at most 25 words: what matches and what differs (job, form, size, flavour, price band). ',
        'Use only the facts below. Do not mention scores. Plain words, no quotes, no dashes. ',
        'The verdict rule: a fair alternative does the same job for the shopper in the same physical form. Size may differ within a band. ',
        'Flavour and price band never change the verdict, so mention them as differences only. The Form field is authoritative; do not infer form from names. A need of not tagged and a form of Other are unknown, never a difference. ',
        'Only when the verdict is Same use and format or Close alternative and the known facts clearly contradict it on job or form, start with Check: and say why.\n\n', i.facts),
      modelParameters => named_struct('max_tokens', 90, 'temperature', 0.0))) AS reason
  FROM {{catalog}}.{{schema}}.v_pair_reason_input i
  LEFT ANTI JOIN {{catalog}}.{{schema}}.pair_reason r ON r.pair_id = i.pair_id AND r.input_hash = sha2(i.facts, 256)
) s
ON t.pair_id = s.pair_id
WHEN MATCHED THEN UPDATE SET t.input_hash = s.input_hash, t.reason = s.reason, t.model = 'databricks-claude-haiku-4-5', t.run_ts = current_timestamp()
WHEN NOT MATCHED THEN INSERT (pair_id, input_hash, reason, model, run_ts)
  VALUES (s.pair_id, s.input_hash, s.reason, 'databricks-claude-haiku-4-5', current_timestamp());
