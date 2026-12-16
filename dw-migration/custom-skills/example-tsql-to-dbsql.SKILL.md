---
name: tsql-to-dbsql-rules
description: >
  Project conversion rules for migrating T-SQL (SQL Server) to Databricks SQL
  (SQL target only) with Genie Migrate. Load this skill when
  converting, reviewing, or fixing T-SQL scripts — tables, views, stored
  procedures — whose target framework is Databricks SQL. Do NOT load it for
  Notebook / PySpark targets. Applies catalog, naming, security, clustering,
  and review-policy rules.
---

<!--
  ILLUSTRATIVE EXAMPLE — NOT A PRODUCTION SKILL.
  A filled-in version of SKILL-template.md ([SQL target]) for a fictional T-SQL estate
  (TPC-DS-like schemas). It shows what a small, real first iteration looks
  like; a real project grows it through the convert → feedback → adjust loop.
-->

# T-SQL → Databricks SQL: Project Conversion Rules
Version 0.4.0 · see the Changelog at the bottom.

## When to use this skill
Only for conversion projects where the source is **T-SQL** and the target
framework is **Databricks SQL**. Notebook / PySpark conversions use a separate skill.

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

Unmapped schemas: keep the name in demo_dev and add `-- MIGRATION-REVIEW: unmapped schema <name>`.
Two source objects that land on the same target name: flag `-- MIGRATION-REVIEW: name collision`, don't pick one.
Keep the mapping 1:1 (same columns, same grain); restructuring goes to E.
If the output violates a rule in section A, the conversion is wrong — fix it before finishing.

### A.2 Applying the name rule in DDL
| Source object | Converted DDL name |
| :-- | :-- |
| tpcds.sp_add | demo_dev.tpcds_silver.mig_sp_add |
| tpcds.sp_less_than | demo_dev.tpcds_silver.mig_sp_less_than |
| work.simple_truncate_demo | demo_dev.work_silver.mig_simple_truncate_demo |

### A.3 References — keep original names
Referenced tables (e.g. `tpcds.item`) already exist in the target, so references
in `FROM` / `JOIN` / `WHERE` / `INSERT INTO` keep their names and are only
re-qualified per A.1 (`demo_dev.tpcds_silver.item`). No prefix.

## B. Object conventions
### B.1 Stored procedures — `SQL SECURITY DEFINER`

Rationale: mirrors the source `EXECUTE AS OWNER` pattern; callers get `EXECUTE` only.

```
-- Source: CREATE PROCEDURE tpcds.sp_less_than @max_price DECIMAL(10,2) = 10.00
CREATE OR REPLACE PROCEDURE demo_dev.tpcds_silver.mig_sp_less_than(
  IN max_price DECIMAL(10,2) DEFAULT 10.00
)
LANGUAGE SQL
SQL SECURITY DEFINER
AS BEGIN
  SELECT 'LESS THAN (<)' AS demo_type, i_item_id, i_current_price
  FROM demo_dev.tpcds_silver.item
  WHERE i_current_price < max_price
  ORDER BY i_current_price
  LIMIT 10;
END;
```

### B.2 Tables — liquid clustering where A.1 says yes (`work`)
Those tables get `CLUSTER BY AUTO`, after the column list and before
`TBLPROPERTIES` / `AS SELECT`.

```
CREATE OR REPLACE TABLE demo_dev.work_silver.mig_staging_orders (
  order_id BIGINT, customer_id BIGINT, order_date DATE, total DECIMAL(18,2)
)
CLUSTER BY AUTO;
```

## C. Customer-specific constructs
*(None identified yet — add here as conversions surface them.)*

## D. Review policy
### D.1 Convert silently (accepted by the team)
- Multiple result sets → only the final result set is returned.
- Procedure security / owner grants → `SQL SECURITY DEFINER` is intended; grants are handled post-deployment.

### D.2 Always flag with `-- MIGRATION-REVIEW:`
- Dynamic SQL built from string concatenation.
- Unmapped schemas, name collisions, unknown custom types or functions.

One comment line directly above the affected statement:

```
DECLARE stmt STRING DEFAULT 'SELECT * FROM demo_dev.tpcds_silver.' || table_name;
-- MIGRATION-REVIEW: dynamic SQL from string concatenation — verify the generated statement
EXECUTE IMMEDIATE stmt;
```

## E. Out of scope — stub and flag
- Linked-server queries.
- Any restructuring (split/merge tables, new grain, column renames, medallion
  re-layering): convert 1:1 and add `-- MIGRATION-REVIEW: modernization candidate <reason>`.

## F. Self-check
| # | Check |
| :-- | :-- |
| A.1 | Every object is `demo_dev.<target schema>.<object>` per its row; unmapped schemas and collisions flagged |
| A.2 | DDL name carries `mig_` |
| A.3 | References keep original names, re-qualified only |
| B.1 | `SQL SECURITY DEFINER` on procedures |
| B.2 | `CLUSTER BY AUTO` on `work` tables |
| D | Only D.1 items silent; D.2 items flagged |
| E | Out-of-scope and restructuring items stubbed and flagged |

## Changelog
*(Illustrative history, showing how converter feedback drives skill changes.)*

| Version | Change | Trigger |
| :-- | :-- | :-- |
| 0.1.0 | Catalog + DDL prefix rules | Kickoff |
| 0.2.0 | Added reference policy (A.3): references keep original names | Iteration 1 — converter also prefixed referenced tables |
| 0.3.0 | Narrowed "no flags" to an explicit D.1 list; added D.2 | Iteration 2 — blanket suppression hid a dynamic-SQL issue |
| 0.4.0 | Naming moved to a per-source-schema mapping table (A.1) | dbo objects needed to land in core with a different target schema |
