# Win the New Year: governed self-service demo

A Databricks demo for a specialty health and nutrition retailer. Executives get a weekly briefing in Genie One, explore certified metrics through dedicated Genie Agents and an AI/BI dashboard, check plans against data, and create artifacts. Every number comes from one owned definition.

All data in the reference workspace is synthetic.

## What's here

| Path | What it is |
|---|---|
| `sql/mirror/` | Synthetic silver and demo adjustments. Reference workspace only, never run in a customer workspace |
| `sql/adapters/` | The only environment-specific layer. `CONTRACT.md` defines the six `src_*` views; `mirror.sql` is the reference implementation |
| `sql/core/` | Gold, metric views, New Year readiness, weekly signals, activation tables, glossary and assumptions register |
| `genie/` | Three Genie Agent configs: New Year Readiness, Owned Brands & Margin, Stores & Franchise Performance |
| `dashboards/` | The New Year Readiness AI/BI dashboard, exported from the reference workspace |
| `ontology/pages/` | Business-term Pages (definition, calculation, owner, assumptions) |
| `genie_one/skills/` | Genie One skills: weekly briefing, plan vs data, review prep, executive slides |
| `scripts/` | Laptop deploys (`--profile`): SQL runner, Genie spaces, dashboard (dry run by default), ontology |
| `src/` | The same deploys as notebooks, for running from a Git folder inside a workspace |
| `docs/GENIE_CODE_PLAYBOOK.md` | How to build this in a new workspace with Genie Code |
| `docs/GENIE_CODE_DEV_PORT.md` | Step-by-step dev port of the Assortment Workbench app and the Growth Genie space, for Genie Code |
| `apps/workbench-appkit/` | Assortment Workbench app (AppKit, Lakebase decisions) |
| `sql/dev/` | Customer dev only: SQL that replaces synthetic pieces with real data |

## Reference build (synthetic)
```
./scripts/build_mirror.sh --with-synthetic
python3 scripts/deploy_genie.py --profile <profile> --catalog <catalog> --schema dbx_exec_demo --warehouse-id <id>
python3 scripts/deploy_dashboard.py --profile <profile> --catalog <catalog> --schema dbx_exec_demo --warehouse-id <id>   # dry run; add --apply
python3 -I scripts/deploy_ontology.py --profile <profile> --catalog <catalog> --schema dbx_exec_demo --warehouse-id <id>
```
Then copy `genie_one/skills/*` to `/Workspace/Users/<you>/.assistant/skills/`.

## New workspace
Follow `docs/GENIE_CODE_PLAYBOOK.md`. Write the adapter against the real tables, run `sql/core` in order, then run the `src/deploy_*` notebooks. Keep environment-specific notes and targets outside the repo.
