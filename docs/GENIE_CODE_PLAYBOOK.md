# Deploying into a customer workspace with Genie Code

The customer environment is built by Genie Code, working as a careful junior engineer, rather than by a bundle deploy.
That way the mapping to real data is discovered and checked step by step.

1. **Standing rules.** Read-only everywhere except one demo schema. Show SQL before any write. Aggregates only, no personal data.
2. **Get the code.** Create a Git folder from this repo. Read `README.md` and `sql/adapters/CONTRACT.md`.
3. **Discover.** For each `src_*` view in the contract, find the source tables, keys and row counts, and test the assumptions in `sql/core/55_assumptions.sql`.
4. **Adapter.** Write the six `src_*` views in the demo schema, using `sql/adapters/mirror.sql` as the reference shape. Validate uniqueness, join rates and date range.
5. **Core.** Run `sql/core/*.sql` in order with `{{catalog}}` and `{{schema}}` substituted. Never run `sql/mirror/` in a customer workspace.
6. **Assumptions.** Update `model_assumptions` status (Confirmed / Changed / Open) with one line of evidence each. This is the working list for the delivery team.
7. **Surfaces.** Run the notebooks `src/deploy_genie_spaces`, `src/deploy_dashboard` and `src/deploy_ontology`, then copy `genie_one/skills/*` to the user's `.assistant/skills` folder.
8. **Check.** Run the demo prompts in Genie One and compare the answers with the mirror.

Keep customer-specific notes, table names and targets outside the repo (`private/` is git-ignored).

## Assortment & Science Workbench (app, pipeline, Genie)

> The current workbench is the AppKit app in `apps/workbench-appkit` with Lakebase decisions. For the dev port of the app and the Growth Genie space, follow `docs/GENIE_CODE_DEV_PORT.md`. The steps below describe the earlier FastAPI build in `apps/workbench`.

The workbench is a Databricks App over the same demo schema. It runs the AI steps (need tags, embeddings, equivalent pairs) as incremental SQL, so a second run only touches new or changed products. Everything is generic: no customer table names in the repo.

1. **Adapter for the product master.** `sql/adapters/CONTRACT.md` lists the `src_product` fields the workbench needs: `product_id`, `division_name`, `category_name`, `class_name` (the form, for example powder or capsule), `subclass_name`, `brand_name`, `product_name` (full description), `item_description` (item-master short name), `size_qty`, `size_unit`, `size_description`, `upc_code`, `is_gnc_private_label` (TRUE or NULL, never FALSE), `brand_owner`, `is_weight_loss`. Map each one from the target product master. Expect renames: the target's UPC column becomes `upc_code`, its size description becomes `size_description`, and its hierarchy descriptions become the four name columns. If the target has no class or form attribute, derive it from the product type, because "same use and format" depends on it.
2. **Adapter for inventory lots.** Write `src_inventory_lot` from the DC-level lot table: `snapshot_date`, `dc_id`, `product_id`, `lot_number`, `on_hand_units`, `expiry_date`. Store-level expiry is not used. If the target has no DC id, use the DC name and keep it consistent with `v_store_dc` in `sql/core/60_workbench.sql`.
3. **Check the flag.** Count GNC-branded products with no private-label flag. Report the count before quoting an owned share. The workbench shows this as a data-quality finding; it does not fill the flag.
4. **Pipeline.** Run `src/run_workbench.py` as a notebook task (serverless or a SQL-enabled cluster). It runs `sql/core/60_workbench.sql` with `{{catalog}}` and `{{schema}}` substituted. The first run tags every active product and judges every candidate pair. Later runs only process changes. Look at the tag and pair distributions in `need_state_tags` and `equivalent_pairs` before accepting the defaults in `workbench_config`: the score thresholds for Same and Close, and the size ratio.
5. **Genie space.** Run `src/deploy_genie_spaces.py` with `only = workbench`. It creates the space from `genie/workbench.json` and prints its id. Put that id in the bundle variable `genie_space_id`.
6. **Dashboard-free check.** The See steps read the same views the Genie space reads. Compare one number from the app with one answer from Genie before a demo.
7. **App.** Copy the UI into the app folder (`scripts/build_app.sh`), then deploy only the new resources: `databricks bundle deploy -t <target> --select apps.assortment_workbench,jobs.workbench_pipeline`. Do not use `--force`, and do not deploy the existing dashboards from this bundle if they have been edited in the workspace.
8. **Grants.** Run `scripts/grant_workbench.py` with the warehouse id and the catalog. It gives the app's service principal read access to the schema and write access only to `review_pair`, `steward_task`, `proposed_action` and `rule_version`.
9. **Target variables.** `targets/gnc_dev.yml` has placeholders for the catalog, the lookup schema and the warehouse id. Put the real values in the git-ignored private config, never in tracked files.

Write-back is Delta tables in the demo schema, written through the SQL warehouse. Lakebase is not used in this build.
