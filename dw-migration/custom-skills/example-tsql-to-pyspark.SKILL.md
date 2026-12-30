---
name: tsql-to-pyspark-rules
description: >
  Project conversion rules for migrating T-SQL (SQL Server) to Databricks
  notebooks (PySpark target only) with Genie Migrate. Load this skill when
  converting, reviewing, or fixing T-SQL stored procedures and scripts whose
  target is a Databricks notebook. Do NOT load it for Databricks SQL targets.
  Applies catalog, naming, notebook, parameter, write, and review-policy rules.
---

<!--
  ILLUSTRATIVE EXAMPLE — NOT A PRODUCTION SKILL.
  A filled-in version of SKILL-template.md ([Notebook target]) for the same
  fictional T-SQL estate as example-tsql-to-dbsql.SKILL.md, so the two can be
  compared side by side. A real project grows it through the
  convert → feedback → adjust loop.
-->

# T-SQL → Databricks notebooks: Project Conversion Rules
Version 0.3.0 · see the Changelog at the bottom.

## When to use this skill
Only for conversion projects where the source is **T-SQL** and the target is a
**Databricks notebook** (PySpark). Databricks SQL conversions use a separate skill.

## Scope & precedence
Applied on top of the built-in migration skill; on conflict, this skill wins.
Rules are cumulative.

## A. Mapping & naming
### A.1 Source → target schema mapping
| Source schema | Target catalog | Target schema | Object name rule | Liquid clustering |
| :-- | :-- | :-- | :-- | :-- |
| tpcds | demo_dev | tpcds_silver | prefix mig_ | no |
| work | demo_dev | work_silver | prefix mig_ | yes |
| dbo | demo_dev | core_silver | prefix mig_ | no |
| (none) | demo_dev | default | prefix mig_ | no |

Unmapped schemas: keep the name in demo_dev and add `# MIGRATION-REVIEW: unmapped schema <name>`.
Two source objects that land on the same target name: flag `# MIGRATION-REVIEW: name collision`, don't pick one.
Keep the mapping 1:1 (same columns, same grain); restructuring goes to E.
If the output violates a rule in section A, the conversion is wrong — fix it before finishing.

### A.2 Applying the name rule
The prefix goes on the **notebook name** and on every table the notebook **creates or writes**.

| Source object | Converted notebook | Writes |
| :-- | :-- | :-- |
| tpcds.sp_less_than | mig_sp_less_than | — (returns a result) |
| work.usp_load_staging_orders | mig_usp_load_staging_orders | `demo_dev.work_silver.mig_staging_orders` |

### A.3 References — keep original names
Tables the notebook only **reads** (e.g. `tpcds.item`) already exist in the
target, so they keep their names and are only re-qualified per A.1:
`spark.table("demo_dev.tpcds_silver.item")`. No prefix.

## B. Notebook conventions
### B.1 Procedure → notebook
One procedure → one notebook. First cell (markdown): source object, skill name, version.

### B.2 Parameters
Procedure parameters → widgets with defaults, cast once at the top. The same
names are used as job parameters.

```
# Source: CREATE PROCEDURE tpcds.sp_less_than @max_price DECIMAL(10,2) = 10.00
dbutils.widgets.text("max_price", "10.00")
max_price = float(dbutils.widgets.get("max_price"))
```

### B.3 Style — DataFrame API first
DataFrame API for transformations; `spark.sql` only for DDL and `MERGE`. Never both in one step.

```
from pyspark.sql import functions as F

result = (spark.table("demo_dev.tpcds_silver.item")
          .where(F.col("i_current_price") < max_price)
          .select(F.lit("LESS THAN (<)").alias("demo_type"),
                  "i_item_id", "i_current_price")
          .orderBy("i_current_price")
          .limit(10))
display(result)
```

### B.4 Layout
Cells in this order: header → parameters → imports → logic → write → row-count log.

### B.5 Writes — rerun-safe, clustered where A.1 says yes (`work`)
Full reloads overwrite; incremental loads `MERGE` (SQL `MERGE` via `spark.sql`). Never a plain `append`.

```
# Source: TRUNCATE TABLE work.staging_orders; INSERT INTO work.staging_orders SELECT ...
spark.sql("""
  CREATE TABLE IF NOT EXISTS demo_dev.work_silver.mig_staging_orders (
    order_id BIGINT, customer_id BIGINT, order_date DATE, total DECIMAL(18,2)
  ) CLUSTER BY AUTO
""")
staging_df.write.mode("overwrite").saveAsTable("demo_dev.work_silver.mig_staging_orders")
```

```
# Source: incremental upsert with UPDATE ... FROM + INSERT ... WHERE NOT EXISTS
new_orders_df.createOrReplaceTempView("new_orders")
spark.sql("""
  MERGE INTO demo_dev.work_silver.mig_staging_orders t
  USING new_orders s ON t.order_id = s.order_id
  WHEN MATCHED THEN UPDATE SET *
  WHEN NOT MATCHED THEN INSERT *
""")
```

### B.6 Control flow
Cursors and `WHILE` loops over rows → set-based DataFrame logic. Temp tables
(`#tmp`) → temp views. No `collect()` / `toPandas()` on unbounded data.

```
# Source: DECLARE c CURSOR FOR SELECT order_id, total FROM work.staging_orders ...
#         WHILE @@FETCH_STATUS = 0 BEGIN UPDATE ... SET total = total * 1.2 ... END
# Wrong:  for row in df.collect(): ...
# Right:
adjusted_df = staging_df.withColumn("total", F.col("total") * 1.2)
```

### B.7 Errors
`TRY/CATCH` → `try/except` that re-raises, so the job task fails.

```
# Source: BEGIN TRY ... END TRY BEGIN CATCH THROW; END CATCH
try:
    load_staging_orders()
except Exception as e:
    print(f"mig_usp_load_staging_orders failed: {e}")
    raise
```

### B.8 Code style
PEP 8, snake_case, no wildcard imports, no hard-coded paths or credentials.

### B.9 Compute & orchestration
Serverless compute: no RDD APIs. One notebook per Lakeflow Jobs task; a
procedure calling other procedures → task dependencies.

## C. Customer-specific constructs
*(None identified yet — add here as conversions surface them.)*

## D. Review policy
### D.1 Convert silently (accepted by the team)
- Multiple result sets → only the final result is displayed.
- `PRINT` → `print()`.

### D.2 Always flag with `# MIGRATION-REVIEW:`
- Dynamic SQL built from string concatenation.
- Any unavoidable `collect()` / `toPandas()`.
- Unmapped schemas, name collisions, unknown custom types or functions.

One comment line directly above the affected statement:

```
# MIGRATION-REVIEW: dynamic SQL from string concatenation — verify the generated statement
spark.sql(f"SELECT * FROM demo_dev.tpcds_silver.{table_name}")
```

## E. Out of scope — stub and flag
- Linked-server queries.
- Logic that needs a driver-side loop over data.
- Any restructuring (split/merge tables, new grain, column renames, medallion
  re-layering): convert 1:1 and add `# MIGRATION-REVIEW: modernization candidate <reason>`.

## F. Self-check
| # | Check |
| :-- | :-- |
| A.1 | Every table is `demo_dev.<target schema>.<object>` per its row; unmapped schemas and collisions flagged |
| A.2 | Notebook name and written tables carry `mig_` |
| A.3 | Read-only references keep original names, re-qualified only |
| B.2 | Parameters come from widgets; no hard-coded values |
| B.3 | DataFrame API for logic; `spark.sql` only for DDL and `MERGE` |
| B.5 | Writes overwrite or `MERGE`; `CLUSTER BY AUTO` on `work` tables |
| B.6 | No row loops, no unbounded `collect()` / `toPandas()` |
| D | Only D.1 items silent; D.2 items flagged |
| E | Out-of-scope and restructuring items stubbed and flagged |

## Changelog
*(Illustrative history, showing how converter feedback drives skill changes.)*

| Version | Change | Trigger |
| :-- | :-- | :-- |
| 0.1.0 | Catalog, naming, widgets, DataFrame-first style | Kickoff |
| 0.2.0 | Writes must be rerun-safe (B.5): overwrite / `MERGE`, no append | Iteration 1 — rerunning a notebook duplicated staging rows |
| 0.3.0 | Flag unavoidable `collect()` / `toPandas()` (D.2) | Iteration 2 — a converted cursor loop pulled a full table to the driver |
