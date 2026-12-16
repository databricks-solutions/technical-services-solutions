# DW Migration

Solutions and accelerators for migrating data warehouses onto the Databricks Lakehouse. This track covers schema conversion, data movement, and query migration from legacy warehouse platforms.

## Projects

| Project | Description |
|---|---|
| [source-extracts](source-extracts) | Offline extractors that write local `.sql` files for Lakebridge Analyzer. Snowflake and BigQuery today; add other engines as sibling folders. |
| [custom-skills](custom-skills) | Prompts, a template, and two worked examples for building custom Genie Migrate skills that encode a project's conversion rules (schema mapping, naming, security, review policy). Covers SQL → Databricks SQL and SQL → notebook (PySpark) targets. |
| [semantics-builder](semantics-builder) | STS Semantics Builder: a Databricks App that turns migrated tables into governed Unity Catalog metric views, from sources and intent to a validated, stress-tested and optimized design. |
| [utilities/utf8-conversion](utilities/utf8-conversion) | Convert exported code (SQL, SSIS, other XML) from UTF-16 to UTF-8 before Lakebridge / Genie Migrate. Single-file commands, plus bulk scripts for macOS/Linux (bash) and Windows (PowerShell). |
