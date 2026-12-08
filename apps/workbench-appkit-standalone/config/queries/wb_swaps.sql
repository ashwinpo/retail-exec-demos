-- @param wb_schema STRING = gnc_exec_mirror.dbx_exec_demo
-- own_product_id is read from equivalent_pairs (pair_id is unique there). The snapshot does not carry it.
SELECT s.*, ep.owned_product_id AS own_product_id
FROM IDENTIFIER(:wb_schema || '.wb_swaps_snap') s
LEFT JOIN IDENTIFIER(:wb_schema || '.equivalent_pairs') ep ON ep.pair_id = s.pair_id
