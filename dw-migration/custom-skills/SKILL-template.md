---
name: {{SKILL_NAME}}
description: >
  {{DESCRIPTION — keep ONE of the two variants below, delete the other}}
  [SQL target] Project conversion rules for migrating {{SOURCE_DIALECT}} SQL to
  Databricks SQL (SQL target only) with Genie Migrate. Load when converting,
  reviewing, or fixing {{SOURCE_DIALECT}} tables, views, stored procedures, and
  functions whose target is Databricks SQL. Do NOT load for Notebook / PySpark
  targets or ETL-tool conversions.
  [Notebook target] Project conversion rules for migrating {{SOURCE_DIALECT}} SQL
  to Databricks notebooks (PySpark target only) with Genie Migrate. Load when
  converting, reviewing, or fixing {{SOURCE_DIALECT}} procedures and scripts
  whose target is a Databricks notebook. Do NOT load for Databricks SQL targets.
---

<!--
  ========================================================================
  TEMPLATE — fill in every {{PLACEHOLDER}}, then delete this comment block.
  ========================================================================
  One template, two targets. Sections A, C, D, E and the Changelog are shared.
  Section B and parts of F exist in two variants:
    [SQL target]       → keep B-SQL, delete B-NB
    [Notebook target]  → keep B-NB, delete B-SQL
  Then rename the kept heading to plain "B." and drop the [SQL target] /
  [Notebook target] markers that don't apply.
  Build ONE skill per conversion type (one for SQL→SQL, one for SQL→Notebook);
  never keep both variants in the same skill.

  | Placeholder              | Meaning                                         | Example                    |
  |--------------------------|-------------------------------------------------|----------------------------|
  | {{SKILL_NAME}}           | Folder + skill name (kebab-case)                | tsql-to-dbsql-rules        |
  | {{SOURCE_DIALECT}}       | Source dialect of this project                  | T-SQL                      |
  | {{SCHEMA_MAPPING_ROWS}}  | One row per source schema in table A.1          | see A.1                    |
  | {{DEFAULT_CATALOG}}      | Target catalog for objects with no source schema| main_dwh                   |
  | {{DEFAULT_SCHEMA}}       | Target schema for objects with no source schema | default                    |
  | {{REFERENCE_POLICY}}     | How references to other objects are named (A.3) | "in-scope objects renamed" |
  | {{PROC_SECURITY_MODE}}   | [SQL] DEFINER or INVOKER                        | DEFINER                    |
  | {{REVIEW_TAG}}           | Marker for items needing human review           | -- MIGRATION-REVIEW: (SQL) / # MIGRATION-REVIEW: (Notebook) |
  | {{SKILL_VERSION}}        | Version of this rule set                        | 0.1.0                      |

  Free-text fill-ins ({{...}}, {{e.g. ...}}, {{list}}, {{YYYY-MM-DD}}) are
  project-specific content: replace them, or delete the line if not needed.

  Design principle: this skill is a DELTA on top of the built-in migration
  skill. Only add rules for (1) project decisions, (2) customer-specific
  constructs, and (3) corrections you saw the converter get wrong in a
  conversion run. Do not restate standard dialect translation.
  Every rule must be short, testable in the output, and have a before/after example.
-->

# {{SOURCE_DIALECT}} → {{Databricks SQL | Databricks notebooks}}: Project Conversion Rules
Version {{SKILL_VERSION}} · see the Changelog at the bottom.

## When to use this skill
Use this skill **only** for conversion projects where:

- the **source** is {{SOURCE_DIALECT}} SQL (DDL, views, stored procedures, functions, scripts), and
- the **target** is **{{Databricks SQL (SQL scripts / SQL procedures) | Databricks notebooks (PySpark DataFrame API + spark.sql)}}**.

Other conversion types need their own skill with different rules. Do not apply
these rules to them.

## Scope & precedence
- These rules are **applied on top of** the built-in migration skill. Keep using
  its standard dialect translation (types, functions, syntax).
- When a rule here conflicts with the default behavior, **this skill wins**.
- Rules are **cumulative**: every rule applies to every script unless a rule
  says otherwise.

---

## A. Mapping & naming
Naming is driven by **one mapping table, one row per source schema**. When
several source schemas (or databases) migrate together, each one can land in a
different catalog / schema and use a different naming rule. If the output
violates a rule in section A, the conversion is wrong — fix it before finishing.

**Strategy guardrail: remap, don't restructure.** The mapping must stay
**1:1**: one source object → one target object, same columns, same grain.
Moving objects between catalogs/schemas and renaming them is fine because it's
mechanical and testable. Splitting or merging tables, changing grain, renaming
columns, or re-layering into bronze/silver/gold is **not** a conversion rule.
Flag it (section E) and leave it for the modernization phase after parity.

### A.1 Source → target schema mapping
*(The example rows are illustrative; examples in this skill use them. Replace with your rows.)*

| Source database.schema | Target catalog | Target schema | Object name rule | Liquid clustering | Notes |
| :-- | :-- | :-- | :-- | :-- | :-- |
| SalesDB.dbo | main_dwh | core | prefix mig_ | yes | example row |
| SalesDB.stg | main_dwh | staging | prefix stg_ | yes | example row |
| FinanceDB.dbo | finance_dwh | core | none (keep name) | no | example row |
| {{SCHEMA_MAPPING_ROWS}} |  |  |  |  |  |
| (no schema in source) | {{DEFAULT_CATALOG}} | {{DEFAULT_SCHEMA}} | none | no |  |

- Every created or referenced object gets a full three-level name:
  `<target catalog>.<target schema>.<object>` — in SQL text and in
  `spark.table()` / `saveAsTable()` calls alike. Never leave a reference
  unqualified and never use `hive_metastore`.
- **Object name rule** options: `prefix <x>`, `suffix <x>`, `none`, or an
  explicit rename list for that schema (see A.4).
- A source schema **not** in the table: keep its name, use {{DEFAULT_CATALOG}},
  and add `{{REVIEW_TAG}} unmapped schema <name>` — never guess a mapping.
- Two source objects that would collide on the same target name (e.g. both
  `SalesDB.dbo.orders` and `FinanceDB.dbo.orders` → `core.orders`): flag with
  `{{REVIEW_TAG}} name collision` instead of picking one.

### A.2 Applying the name rule
- [SQL target] Apply the **row's** name rule to the identifier right after
  `TABLE` / `VIEW` / `PROCEDURE` / `FUNCTION` in every `CREATE`,
  `CREATE OR REPLACE`, and `ALTER`.
- [Notebook target] Apply it to every table the notebook **creates or writes**,
  and to the **notebook name** of a converted procedure.

```
-- Source:     CREATE PROCEDURE SalesDB.dbo.usp_load_orders ...
-- SQL:        CREATE OR REPLACE PROCEDURE main_dwh.core.mig_usp_load_orders ...
-- Notebook:   notebook  mig_usp_load_orders  (writes main_dwh.core.mig_orders)

-- Source:     CREATE TABLE FinanceDB.dbo.gl_entries ...
-- SQL:        CREATE OR REPLACE TABLE finance_dwh.core.gl_entries ...
```

### A.3 References to other objects
Policy: **{{REFERENCE_POLICY}}** — choose one and delete the other:

- **In-scope objects renamed** — a reference (`FROM` / `JOIN` / `WHERE` /
  `INSERT INTO` / `EXEC`, or `spark.table()`) to an object that is *also
  migrated in this project* uses its **target** name (mapped catalog.schema +
  that row's name rule). Objects outside the migration scope keep their name
  and are only re-qualified.
- **References keep original names** — referenced objects already exist in the
  target (e.g. tables landed by ingestion); only re-qualify catalog.schema per A.1.

```
-- Source (in SalesDB):  INSERT INTO stg.orders_load SELECT * FROM dbo.orders
-- Converted (in-scope objects renamed):
INSERT INTO main_dwh.staging.stg_orders_load SELECT * FROM main_dwh.core.mig_orders;
```

### A.4 Explicit renames (optional)
Object-level overrides that win over the row rule:

| Source object | Target object |
| :-- | :-- |
| SalesDB.dbo.tblCust | main_dwh.core.mig_customer |
| {{...}} |  |

---

## B-SQL. Object conventions — [SQL target]

### B.1 Stored procedures
- Use `SQL SECURITY {{PROC_SECURITY_MODE}}` on every converted procedure.
  *Rationale (fill in):* {{e.g. "DEFINER mirrors EXECUTE AS OWNER; callers get EXECUTE only"}}.
- Use `CREATE OR REPLACE PROCEDURE ... LANGUAGE SQL ... AS BEGIN ... END;`.

```
CREATE OR REPLACE PROCEDURE main_dwh.core.mig_usp_top_customers(IN top_n INT)
LANGUAGE SQL
SQL SECURITY {{PROC_SECURITY_MODE}}
AS BEGIN
  SELECT customer_id, SUM(order_total) AS total_spend
  FROM main_dwh.core.mig_orders
  GROUP BY customer_id
  ORDER BY total_spend DESC
  LIMIT top_n;
END;
```

### B.2 Tables
- Create **managed** Unity Catalog tables (no `LOCATION`) unless the source
  object is explicitly external.
- Tables whose A.1 row says **Liquid clustering = yes** get `CLUSTER BY AUTO`,
  or explicit keys (max 4) when the source index / partition columns clearly
  dominate filters. Place it after the column list and before
  `TBLPROPERTIES` / `AS SELECT`.
- Replace source partitioning and clustered indexes with `CLUSTER BY`; drop
  non-clustered indexes (add nothing for them).
- *(Optional project standard)* Carry source column descriptions into `COMMENT`.

```
CREATE OR REPLACE TABLE main_dwh.core.mig_orders (
  order_id    BIGINT,
  customer_id BIGINT,
  order_date  DATE,
  total       DECIMAL(18,2)
)
CLUSTER BY AUTO;
```

### B.3 Views
- `CREATE OR REPLACE VIEW`, fully qualified, named per A.1–A.4.
- *(Add any project rule, e.g. "no SELECT \* in views — list columns".)*

### B.4 Functions
- Scalar / table-valued functions → Unity Catalog SQL functions
  (`CREATE OR REPLACE FUNCTION ... RETURNS ... RETURN ...`), fully qualified and
  named per A.1–A.4. Functions listed in C.2 are **not** re-created — call the
  mapped target instead.

```
-- Source:     CREATE FUNCTION dbo.fn_net(@gross DECIMAL(18,2)) RETURNS DECIMAL(18,2) ...
CREATE OR REPLACE FUNCTION main_dwh.core.mig_fn_net(gross DECIMAL(18,2))
RETURNS DECIMAL(18,2)
RETURN gross * 0.8;
```

---

## B-NB. Notebook conventions — [Notebook target]

### B.1 Procedure → notebook
- One source procedure → one notebook, named per A.2. Shared logic used by
  several procedures → a Python function in a project module
  ({{e.g. /Workspace/Shared/<project>/lib/}}), not copy-paste.
- No `SQL SECURITY`: access follows the job's run-as identity.
- Header markdown cell: source object, skill name and version.

### B.2 Parameters
- Procedure parameters → `dbutils.widgets` with a default, read once at the top
  with a typed cast; the same names are used as job parameters.
- No hard-coded environment values (see C.4).

```
dbutils.widgets.text("top_n", "10")
top_n = int(dbutils.widgets.get("top_n"))
```

### B.3 DataFrame vs spark.sql style
- {{e.g. "DataFrame API for transformations; spark.sql only for DDL and for long
  set-based queries that read more clearly as SQL."}}
- Never mix both styles inside one logical step.

### B.4 Notebook layout
Fixed cell order: header (markdown) → parameters → imports / config → logic →
write → row-count log.

### B.5 Write patterns (idempotent)
- Every write is **rerun-safe**: full reloads use `mode("overwrite")` (or
  `CREATE OR REPLACE TABLE ... AS SELECT`); incremental loads use `MERGE`.
  Never a plain `append` that duplicates rows on rerun.
- Target tables are managed UC tables named per A.1–A.4; create them with
  `saveAsTable(...)` or `spark.sql("CREATE OR REPLACE TABLE ...")`.
- Tables whose A.1 row says **Liquid clustering = yes** get `CLUSTER BY AUTO`
  (in the `CREATE` statement) or `.clusterBy(...)` on the writer.
- `MERGE`: {{DeltaTable.merge | SQL MERGE via spark.sql}} — pick one.

```
(df.write.mode("overwrite")
   .saveAsTable("main_dwh.core.mig_orders"))
```

### B.6 Control flow
- Cursors / `WHILE` loops over rows → set-based DataFrame operations.
- Temp tables / table variables → temp views or intermediate DataFrames
  (`cache()` only when reused).
- No `collect()` / `toPandas()` on unbounded data; flag it if unavoidable.

### B.7 Error handling & logging
- `TRY/CATCH` / `RAISERROR` → `try/except` that re-raises, so the job task fails.
- `PRINT` → `print()` / logging, or remove (decide in D.1).

### B.8 Code style
PEP 8, snake_case, no wildcard imports, no hard-coded paths or credentials.

### B.9 Compute & orchestration
- Target compute: {{serverless | classic}}. On serverless, avoid RDD APIs and
  unsupported caching patterns.
- One notebook per Lakeflow Jobs task; procedure call chains → task dependencies.

---

## C. Customer-specific constructs
Only items unique to **this** source estate. The built-in skill does not know them.

### C.1 Custom / user-defined types
| Source type | Target type | Note |
| :-- | :-- | :-- |
| MYDATE | TIMESTAMP_NTZ | example from the product docs |
| {{...}} |  |  |

### C.2 In-house functions → Databricks equivalents
| Source function | Target (UC function / SQL expression / Python function) | Note |
| :-- | :-- | :-- |
| dbo.fn_fiscal_year(d) | main_dwh.util.fiscal_year(d) | UC SQL UDF already deployed; callable from SQL and spark.sql |
| {{...}} |  |  |

### C.3 Deprecated / dropped objects
Objects to **omit** from converted output (e.g. audit triggers replaced by
system tables, legacy logging procs): {{list}}. Replace calls to them with a
`{{REVIEW_TAG}} removed call to <name>` comment.

### C.4 Environment literals
Hard-coded server names, file paths, or environment codes ({{e.g. 'PRODSQL01'}})
become parameters or are removed — never copied into the target.

---

## D. Review policy
Be explicit about what to flag. Flags are how the converter tells reviewers
what to check — suppress only what the team has consciously accepted.

### D.1 Convert silently (accepted differences)
- {{e.g. "Multiple result sets → only the final result set is returned."}}
- {{e.g. "PRINT statements → removed."}}

### D.2 Always flag with `{{REVIEW_TAG}}`
- {{e.g. "Any change in transaction / isolation semantics."}}
- {{e.g. "Any dynamic SQL built from string concatenation."}}
- Anything this skill could not map (unmapped schema, unknown custom type/function).

Format: one comment line directly above the affected statement —
`-- MIGRATION-REVIEW: <short reason>` in SQL, `# MIGRATION-REVIEW: <short reason>`
in Python cells.

---

## E. Out of scope — stub and flag
Do not attempt a creative rewrite for constructs that need an architecture
decision. Keep the logic as close as possible, add `{{REVIEW_TAG}}`, and move on:

- Linked-server / cross-server queries (needs a Lakehouse Federation decision).
- Any request to restructure during conversion (split/merge tables, change
  grain, rename columns, re-layer). Convert 1:1 and add
  `{{REVIEW_TAG}} modernization candidate <reason>`.
- Cross-database references with no row in A.1: re-qualify and flag as in A.1;
  never invent a mapping.
- [Notebook target] Logic that needs a driver-side loop over data.
- {{e.g. "Cursor-based row-by-row ETL longer than N lines."}}

---

## F. Self-check before finishing a file
| # | Check | Applies to |
| :-- | :-- | :-- |
| A.1 | Every object is <catalog>.<schema>.<object> per its source-schema row; unmapped schemas and collisions flagged | All |
| A.2 | Created objects (and notebook names) follow the row's name rule or the A.4 override | CREATE / writes |
| A.3 | References follow the reference policy | All references |
| B.1 (SQL) | SQL SECURITY {{PROC_SECURITY_MODE}} | Procedures |
| B.2 (SQL) | Managed table; CLUSTER BY where A.1 says yes | Tables |
| B.2 (NB) | Parameters come from widgets / job parameters; no hard-coded values | Notebooks |
| B.5 (NB) | Every write is rerun-safe (overwrite / MERGE, no plain append); clustering where A.1 says yes | Writes |
| B.6 (NB) | No row loops, no unbounded collect() / toPandas() | Notebooks |
| C | Custom types / functions mapped; deprecated objects removed | All |
| D | Only D.1 items converted silently; D.2 items flagged | All |
| E | Out-of-scope constructs stubbed and flagged | All |

*(Delete the rows for the target you don't use.)*

## Changelog
| Version | Date | Change | Trigger (iteration / finding) |
| :-- | :-- | :-- | :-- |
| {{SKILL_VERSION}} | {{YYYY-MM-DD}} | Initial rules | Project kickoff |
