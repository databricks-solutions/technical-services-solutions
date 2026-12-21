# Source extracts

Offline extractors that write **local `.sql` files** in the layout Databricks Lakebridge Analyzer/Genie Migrate expects.

Run them on a **laptop or jump host** with network access to the source platform. Do **not** run them in Databricks.

Use this kit when the live Profiler / query-history path cannot run: privilege limits, scale, or the customer will not let query text leave the account.

## Sources

| Source | Path | Tooling | Scope | Status |
|---|---|---|---|---|
| Snowflake | [`snowflake`](snowflake) | Python (`export.py`) | DDL; optional query history | Ready |
| BigQuery | [`bigquery`](bigquery) | bash + PowerShell (`bq` CLI) | DDL only | Ready (tested on macOS, Linux, Windows) |

Each source is self-contained: its own exporter, auth setup, and runbook (`README.md`).

## Shared rules

| Rule | Why |
|---|---|
| Run on a laptop or jump host | The machine must reach the source; Databricks is the wrong place. |
| Read-only | Extractors read metadata (and optionally query history). They never change the source. |
| DDL first | Object definitions are enough for a first Analyzer pass. |
| Workloads optional | Historical SQL usually needs extra grants and is the step customers block. |
| One statement per file | Analyzer expects that. |
| No customer SQL in git | Output folders stay local (see `.gitignore`). |
| No secrets in git | Use the source's native auth (`.env` from `.env.example`, `gcloud auth`, ...). Never commit `.env` or key files. |

## Typical flow

1. Confirm the customer role can read metadata (DDL). Workload SQL is optional.
2. Set up authentication as described in the source's README:
   - **Snowflake:** copy `.env.example` → `.env` (gitignored) or export the same variables in your shell.
   - **BigQuery:** `gcloud auth login` (user) or `gcloud auth activate-service-account --key-file=<key>.json`.
3. Run the exporter for that source:
   - **Snowflake:** `python export.py --output sf_export`
   - **BigQuery:** `./bq_list_pairs.sh <project> > pairs.txt` then `./bq_export_ddl.sh bq_export $(cat pairs.txt)` (PowerShell equivalents: `bq_list_pairs.ps1`, `bq_export_ddl.ps1`)
4. Give the output directory to Lakebridge Analyzer.

## Output layout

| Source | Default output folder | Layout |
|---|---|---|
| Snowflake | `sf_export/` | `<database>/<object_type>/<schema>.<object>.sql` + `export_summary.json` |
| BigQuery | `bq_export/` | `<project>/<dataset>/<object_type>/<object>.sql` |

Use a **separate output directory per source account** (Snowflake account, or set of GCP projects per customer).

## Adding another source

```
dw-migration/source-extracts/
  snowflake/
    README.md  export.py  .env.example  requirements.txt
  bigquery/
    README.md  bq_list_pairs.{sh,ps1}  bq_export_ddl.{sh,ps1}
  <engine>/
    README.md            # runbook: prerequisites, grants, run, check output, troubleshooting
    <exporter>           # Python, or shell + PowerShell pair for Windows customers
    .env.example         # only if the engine uses env-based credentials
    requirements.txt     # only for Python exporters
```

Keep the same contract: local run, read-only, DDL by default, one `.sql` file per object or statement, audit tags where the engine supports them (e.g. Snowflake `QUERY_TAG`), no secrets in the repo.

Add the default output folder of the new source to [`.gitignore`](.gitignore) and a row to the tables above.
