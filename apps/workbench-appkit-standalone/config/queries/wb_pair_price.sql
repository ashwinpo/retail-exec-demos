-- @param wb_schema STRING = gnc_exec_mirror.dbx_exec_demo
SELECT * FROM IDENTIFIER(:wb_schema || '.wb_pair_price_snap')
