**Contents**: [Migration Summary Report](#migration-summary-report) · [Individual Report — Partner Campaign Performance](#individual-report--partner-campaign-performance) · [Individual Report — Product Activation](#individual-report--product-activation) · [🔧 Manual Adjustment Report](Tableau%20Sample%20-%20Manual%20Adjustment%20Report.md)

> Profile-only run: nothing was converted, and no datasets, widgets, pages, metric views or SQL views were created. Figures include the root-count correction from the Manual Adjustment check (the 4 Product gating calcs are counted as root 🔧 calcs).

# Migration Summary Report

**Date scanned**: 2026-11-03 | **Files**: 2 | **File type(s)**: .twb | **Report mode**: full  
**/importBI**: version not reported | **Reference patterns**: read live — 7 patterns checked  
**Source**: /Volumes/sample_catalog/tableau_dashboards/tableau_sample → target UC schema `sample_catalog.tableau_migration`

| Metric | Total |
|---|---|
| Files (.twb / .twbx / .tds / .tdsx) | 2 / 0 / 0 / 0 |
| Unique data sources | 5 |
| Worksheets / dashboards | 27 / 7 |
| Classified calcs (aggregate / LOD / table calc / cross-datasource) | 28 (23 / 4 / 1 / 0) |
| Display & gating calcs (not in headline rate) | 7 |
| Row-level calcs / groups / bins / sets | 14 / 0 / 5 / 0 |
| Unused / disabled calcs (excluded) | 16 |
| Root 🔧 calcs (manual effort units) / blocked dependents | 7 / 0 |

## Unique Data Sources

Each file has its own data sources. No data source is shared between the two files.

## Complexity Distribution

| Complexity | Workbooks | % of Total |
|---|---|---|
| Low | 0 | 0% |
| Medium | 1 | 50% |
| High | 1 | 50% |

**Overall portfolio complexity**: Medium — Most of the calculation logic converts automatically. Partner Campaign scores High mainly because it is large (22 worksheets, 149 dashboard objects) and uses three `.hyper` extracts. Product scores Medium because of EXCLUDE LODs, a parameter-driven sheet swap and a column that is missing from the new tables.

## Per-Workbook Automation

| # | Workbook | File Type | Complexity (score) | Classified Calcs | Auto % | Auto with review % | 🔧 % | Root 🔧 | Auto with review % (with patterns) | Uplift (pp) | Outlier |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Partner Campaign Performance | .twb | High (8) | 22 | 95.5% | 95.5% | 4.5% | 1 | 100.0% | +4.5 | — |
| 2 | Product Activation | .twb | Medium (6) | 6 | 0.0% (small n) | 66.7% (small n) | 33.3% (small n) | 6 | 66.7% (small n) | +0 | — |

**Distribution (Auto with review %, baseline)**: 1 file ≥ 80% · 1 file 50–80% · 0 files < 50%

## Portfolio Automation Summary

| View | Files / Data Sources | Classified Calcs | ✅ | ⚠️ | 🔧 | Root 🔧 | Auto % | Auto with review % (baseline) | Auto with review % (with patterns) | Uplift (pp) |
|---|---|---|---|---|---|---|---|---|---|---|
| All files (unique data sources, calc-weighted) | 2 / 5 | 28 | 21 | 4 | 3 | 7 | 75.0% | 89.3% | 92.9% | +3.6 |
| Excluding outliers (calc-weighted) | 2 / 5 | 28 | 21 | 4 | 3 | 7 | 75.0% | 89.3% | 92.9% | +3.6 |
| Per-file median | 2 / — | — | — | — | — | — | 47.7% | 81.1% | 83.3% | +2.2 |

Root 🔧 includes the 4 Product gating calcs (display & gating population). The ✅/⚠️/🔧 columns count classified calcs only.

## Automation Uplift with Reference Patterns

This rolls up the uplift tables from each file.

| 🔧 Family | Applicable Pattern | Recipe | Files | Calcs Reclassified to ⚠️ |
|---|---|---|---|---|
| Table calc — analytical windows (running / moving / rank / period) | Ranking — Row Number | `Ranking/` — `ROW_NUMBER() OVER (ORDER BY <agg> DESC)` measure for a clean top-N list | Partner Campaign Performance | 1 |

> **Portfolio automation uplift**: applying [uc-semantics-patterns](https://github.com/databricks-solutions/uc-semantics-patterns) recipes raises Auto with review % from **89.3%** to **92.9%** (**+3.6pp**) across all files, and from 89.3% to 92.9% excluding outliers. Largest gains: Partner Campaign Performance (+4.5pp), Product Activation (+0pp).

## Outliers

None. Outlier rules only apply when a run has 3 or more files.

> **Reading the portfolio rate**: The 89.3% rate across all files is mostly Partner Campaign (22 of the 28 classified calcs). Product's 66.7% is based on only 6 calcs (small n).

## Cross-cutting Findings

- **Recurring 🔧 families**: Each family appears in only one file. Table calc — analytical windows: 1 file, 1 root. INCLUDE / EXCLUDE LODs: 1 file, 2 roots. Gating calcs: 1 file, 4 roots.
- **Aggregate data prerequisites** (Unity Catalog): all 5 tables exist in `sample_catalog.tableau_migration`. **`Journey` column is missing** from `product_activation` and `product_activation_post_launch`. Partner Campaign's 3 `.hyper` extracts must be re-pointed at the live tables.
- **Non-Databricks sources across portfolio**: None.
- **Unresolved connections / parameters across files**: The original workspace `adb-0000000000000000` (catalog `main`, schema `sample_workbooks`) must be re-pointed to `sample_catalog.tableau_migration`. No parameters are left unresolved.

## Recommended Migration Sequence

| Wave | Workbooks | Why |
|---|---|---|
| 1 — Quick wins | Partner Campaign Performance | 95.5% → 100% Auto with review %, all Databricks, no LODs or blends. Size is the only driver |
| 2 | Product Activation | Fix the missing `Journey` column first, then check the EXCLUDE workarounds |
| 3 — Redesign | — (Product sheet swap and LOD row header only) | Six root 🔧 calcs (2 LOD row headers, 4 sheet-swap flags) need redesign after conversion |

---

# Individual Report — Partner Campaign Performance

**Date scanned**: 2026-11-03 | **Source path**: /Volumes/sample_catalog/tableau_dashboards/tableau_sample/Partner Campaign Performance_migrated.twb | **File type**: .twb  
**/importBI**: version not reported | **Reference patterns**: read live — 7 patterns checked

| Metric | Count |
|---|---|
| Worksheets / dashboards | 22 / 5 |
| Data sources (live / extract) | 0 / 3 (each a live Databricks connection plus a `.hyper` extract) |
| Physical data connections | 3 |
| Classified calcs (aggregate / LOD / table calc / cross-datasource) | 22 (21 / 0 / 1 / 0) |
| Display & gating calcs | 3 |
| Row-level calcs / groups / bins / sets | 12 / 0 / 5 / 0 |
| Unused / disabled calcs (excluded) | 16 |
| Root 🔧 calcs / blocked dependents / max calc depth | 1 / 0 / 3 |
| Parameters | 4 |
| User filters / entitlement calcs (USERNAME / ISMEMBEROF) | 0 |

## Prerequisites

### Connections & Parameters

| Connection / Parameter | Status | Action |
|---|---|---|
| Databricks `adb-0000000000000000` · catalog `main` · schema `sample_workbooks` | Unresolved in this workspace | Re-point to `sample_catalog.tableau_migration` (verified) |
| 3 × `.hyper` extract | Point-in-time | Informational. Live source identified: same tables, now in UC |
| Month_Parameter (date, default 2019-03-01) | Resolved | Default falls inside data coverage (2018-01 → 2019-12) |
| Bin Size (int 2–10) / Number of Previous Months (int 1–6) | Resolved | Become metric-view parameters |
| Channel Cost Rule (int list 1,2) | No consumer | Only mentioned in a commented-out line. Dropped with no loss |

### Source Tables

| Schema.Table | Used By | Accessible |
|---|---|---|
| tableau_migration.campaign_signups_by_month | Campaign Signups | Yes — all referenced columns present |
| tableau_migration.top_partners_by_month | Top Partners | Yes — all referenced columns present |
| tableau_migration.top_offers_by_month | Top Offers | Yes — all referenced columns present |

### Data Source Transformations

| Source type | Count | Depends on / Used by | /importBI Handling |
|---|---|---|---|
| Direct connection (no transforms) | 3 | One per worksheet group | One dashboard metric view (DLMV) per data source, with the table as source |

### Non-Databricks Sources

None — all sources are Databricks.

## Executive Overview

**Complexity**: High (score 8) — root 🔧 1 · calcs 1 · depth 1 · extracts 2 · worksheets + objects 2 · dual-axis > 3 1

**Rationale**: All three sources are single-table Databricks tables with no joins, blends or LODs. Nearly all logic is conditional SUM, COUNT or MEDIAN measures, plus date-window filters driven by parameters. The score comes from workbook size, the three extracts, six dual-axis histograms and one INDEX-based Top-N filter.

### Complexity Drivers (ranked by impact)

| # | Driver | Count | Impact | Resolution |
|---|---|---|---|---|
| 1 | INDEX() ≤ 100 Top-N filter | 1 | 🟠 | ROW_NUMBER measure (Ranking pattern). Top-N cut needs review |
| 2 | Dual-axis bar histograms with parameter-sized bins | 6 | 🟠 | Grouped/combo bar on a FLOOR-bucket dimension plus a Bin Size parameter |
| 3 | Parameter-driven date-window filters and measures | 15 | 🟡 | Metric-view parameters (Month, Number of Previous Months) |
| 4 | `.hyper` extracts | 3 | 🟡 | Re-point to the live UC tables |

## Feature Inventory

### Data Sources

| Connection Type | Count | Databricks? | Migration Impact |
|---|---|---|---|
| Databricks (live, passthrough) | 3 | Yes | One DLMV per source |
| Extract (.hyper) | 3 | Depends | Informational. Live tables confirmed in UC |

> Physical joins: 0 · Logical relationships: 0.

### Relationships

| Pattern | Count | Bucket | /importBI Resolution |
|---|---|---|---|
| Disconnected sources (blend helpers / parameter-driven) | 3 | ✅ | Independent single-table sources. Each worksheet uses one source and there are no cross-source calcs, so they stay as separate DLMVs |

### Data Modeling

| Feature | Population | Count | Classification | Note |
|---|---|---|---|---|
| Simple aggregations (SUM, AVG, etc.) | Classified | 21 | ✅ | Conditional SUM/COUNT/MEDIAN become DLMV measures. Ratios become composed `MEASURE()/MEASURE()` |
| Table calc — analytical windows (running / moving / rank / period) | Classified | 1 | 🔧 | INDEX() ≤ 100 used as a Top-N row limit. INDEX becomes ROW_NUMBER, but a Top-N filter on a table calc has no direct widget equivalent |
| Display calcs (color / shape / label / title / KPI text) | Display & gating | 3 | ⚠️ | Bin-end tooltip labels driven by Bin Size become a DLMV dimension with a metric-view parameter |
| Parameters | Model feature | 4 | ⚠️ 3 / ✅ 1 | Not in calc %. Month and Previous Months: date-arithmetic metric-view parameters. Bin Size: bin parameter. Channel Cost Rule: dropped (no consumer) |

### Row-level Calculations, Groups, Bins & Sets

| Pattern | Count | Bucket | /importBI Handling |
|---|---|---|---|
| Row-level calculated fields (arithmetic, IF/CASE, string/date) | 12 | ✅ 2 / ⚠️ 10 | Plain arithmetic/passthrough fields: DLMV dimensions. 10 parameter-driven fields (date-window booleans, custom bins, Current/Previous Month weighting): DLMV expressions with metric-view parameters |
| Bins | 5 | ⚠️ | Bins sized by Bin Size become FLOOR-bucket dimensions with a metric-view parameter. Not used on any worksheet in this file: 5 (info) |

### Visualizations

| Visual / Mark Type | Count | AI/BI Equivalent | Issues |
|---|---|---|---|
| Bar (Measure Names multi-series / stacked / horizontal) | 9 | Bar chart | None |
| Bar, Automatic, two measures on separate rows | 1 | Multi-series bar | Two-pane layout merged into one axis |
| Dual-axis / combined multi-mark | 6 | Grouped/combo bar | Dual axis is approximated. X-axis is a parameter-sized bin |
| KPI / counter (BAN) | 2 | Counter pairs | None |
| Text tables (pivot, Top-N partner lists, highlight table) | 4 | Table / pivot | Top-100 limit needs review. Highlight colouring on Top Regions is simplified |

### Interactivity & Filters

| Filter metric | Count |
|---|---|
| Distinct filter fields | 15 |
| Worksheet filter instances | 41 |
| Dashboard controls (filter cards) | 0 (+7 parameter controls) |
| Measure Names / Measure Values (display selection — not a data filter) | 12 |

| Feature | Count | Status |
|---|---|---|
| Filter controls (quick filters) | 7 (parameter controls) | ⚠️ |
| Dashboard filter actions | 0 | — |

## Automation Classification

### Feature Classification

| Feature (from Inventory) | Population | Count | Bucket | /importBI Behavior |
|---|---|---|---|---|
| Simple aggregations (SUM, AVG, etc.) | Classified | 21 | ✅ | DLMV measures |
| Table calc — analytical windows | Classified | 1 | 🔧 | INDEX Top-N filter needs redesign |
| Display calcs | Display & gating | 3 | ⚠️ | Parameter-driven label dimensions |
| Row-level calculated fields | Row-level | 12 | ✅ 2 / ⚠️ 10 | DLMV dimensions / parameter expressions |
| Bins | Row-level | 5 | ⚠️ | FLOOR bucket plus Bin Size parameter |
| Parameters | Model | 4 | ✅ 1 / ⚠️ 3 | Metric-view parameters. One dropped (no consumer) |
| Direct sources / disconnected sources | Model | 3 | ✅ | One DLMV each |
| Bar / KPI / plain tables | Visual | 12 | ✅ | Native widgets |
| Dual-axis, two-pane bar, Top-N/highlight tables | Visual | 10 | ⚠️ | Approximated (see Visualizations) |
| Raw-field categorical / range filters | Visual | 9 | ✅ | Widget filters (include-null kept) |
| Parameter-driven boolean filters | Visual | 5 | ⚠️ | Widget filter = true on a parameter dimension |
| Top 100 filter | Visual | 1 | 🔧 | See the 🔧 calc |
| Parameter controls | Visual | 7 | ⚠️ | Dashboard parameter inputs. A range slider becomes a single value |

### Automation Summary

| Bucket | Features | Classified Calcs | % of Classified Calcs |
|---|---|---|---|
| ✅ Auto | 6 | 21 | 95.5% |
| ⚠️ Auto + workaround | 8 | 0 | 0.0% |
| 🔧 Manual | 2 | 1 | 4.5% |

**Auto %**: 95.5% · **Auto with review %**: 95.5% (of 22 classified calcs)  
**Root 🔧 calcs**: 1 root blocks 0 dependents (0 of them 🔧); max calc depth 3

| Layer | Items | ✅ | ⚠️ | 🔧 | Auto with review % |
|---|---|---|---|---|---|
| Model layer | 24 | 6 | 18 | 0 | 100.0% |
| Calcs (classified) | 22 | 21 | 0 | 1 | 95.5% |
| Visual layer | 44 | 21 | 22 | 1 | 97.7% |
| Display & gating calcs | 3 | 0 | 3 | 0 | 100.0% (small n) |

**Unused / disabled calcs (excluded)**: 16  
**Row-level calcs, groups, bins & sets (Model layer, not in calc %)**: ✅ 2 / ⚠️ 15 / 🔧 0

## Automation Uplift with Reference Patterns

| 🔧 Family | Calcs | Applicable Pattern | Reclassified To | Recipe |
|---|---|---|---|---|
| Table calc — analytical windows | 1 | Ranking — Row Number | ⚠️ Auto + workaround | `Ranking/` — `ROW_NUMBER() OVER (ORDER BY SUM(total_responses) DESC)` measure for a clean top-N list |

**Revised Automation Summary (with patterns)**:

| Bucket | Classified Calcs (baseline) | Classified Calcs (with patterns) | % Baseline | % With Patterns |
|---|---|---|---|---|
| ✅ Auto | 21 | 21 | 95.5% | 95.5% |
| ⚠️ Auto + workaround | 0 | 1 | 0.0% | 4.5% |
| 🔧 Manual | 1 | 0 | 4.5% | 0.0% |

> **Automation uplift**: Applying [uc-semantics-patterns](https://github.com/databricks-solutions/uc-semantics-patterns) recipes during migration can raise Auto with review % from **95.5%** to **100.0%** (a **+4.5pp** improvement), potentially shifting the complexity from High (8) to Medium (7).

## Readiness Summary

**Primary blockers** (root 🔧 calcs, by family):

- Table calc — analytical windows — 1 root

**Data prerequisites** (Unity Catalog):

- Re-point the 3 sources from `main.sample_workbooks` to `sample_catalog.tableau_migration` (verified)
- Retire the 3 `.hyper` extracts. Dashboards will query the live tables

**Semantic-model remediation** (🔧 only, before conversion):

- Table calc — analytical windows — 1 root (names are in the 🔧 Manual Adjustment Report)

**Dashboard-gating calculations**:

- None. The 5 date-window booleans filter rows; they don't gate layout.

**Visualization / interaction redesign** (🔧 visuals/interaction):

- Top 100 limit on the two "Top … Partners w/o Campaign" tables

**Recommended next steps**:

1. Resolve prerequisites (re-point connections, retire extracts)
2. Rebuild the Top-N root using the Row Number pattern
3. Run /importBI for ✅ and ⚠️ items
4. Review ⚠️ workaround results (dual-axis histograms, parameter controls)

### Specific Risks

- One measure labelled as conversions actually counts `click_count`. Copy the source logic exactly and confirm the intent.
- 16 unused calcs, including 5 unused bins, will be left out.
- Month_Parameter feeds 5 parameter controls across 5 dashboards. They need one shared parameter so they stay in sync.

### Validation Checks

- Six-month, twelve-month and current-month windows match Tableau for the 2019-03 default
- Histogram bucket edges match Tableau for Bin Size values 2–10
- MEDIAN measures and Avg ratios (÷ All Partners) match Tableau

---

# Individual Report — Product Activation

**Date scanned**: 2026-11-03 | **Source path**: /Volumes/sample_catalog/tableau_dashboards/tableau_sample/Product Activation_migrated.twb | **File type**: .twb  
**/importBI**: version not reported | **Reference patterns**: read live — 7 patterns checked

| Metric | Count |
|---|---|
| Worksheets / dashboards | 5 / 2 |
| Data sources (live / extract) | 2 / 0 |
| Physical data connections | 2 |
| Classified calcs (aggregate / LOD / table calc / cross-datasource) | 6 (2 / 4 / 0 / 0) |
| Display & gating calcs | 4 |
| Row-level calcs / groups / bins / sets | 2 / 0 / 0 / 0 |
| Unused / disabled calcs (excluded) | 0 |
| Root 🔧 calcs / blocked dependents / max calc depth | 6 / 0 / 3 |
| Parameters | 1 |
| User filters / entitlement calcs (USERNAME / ISMEMBEROF) | 0 |

## Prerequisites

### Connections & Parameters

| Connection / Parameter | Status | Action |
|---|---|---|
| Databricks `adb-0000000000000000` · catalog `main` (driver property only) · schema `sample_workbooks` | Unresolved in this workspace | Re-point to `sample_catalog.tableau_migration`. Note: data-source captions say `dev_sandbox`, which doesn't match the connection schema |
| Conversion (string list: Cumulative / Distributive) | Resolved | Drives the sheet swap (see Gating) |

### Source Tables

| Schema.Table | Used By | Accessible |
|---|---|---|
| tableau_migration.product_activation | product_activation | Yes — **`Journey` column missing** |
| tableau_migration.product_activation_post_launch | product_activation_post_launch | Yes — **`Journey` column missing** |

### Data Source Transformations

| Source type | Count | Depends on / Used by | /importBI Handling |
|---|---|---|---|
| Databricks + custom SQL / Initial SQL / transforms | 2 | Data-source filter `l1_tag` include list (with null) | Becomes the DLMV top-level `filter:` (`l1_tag IN (…) OR l1_tag IS NULL`). The `business_channel` filter is set to "All" and has no consumer |

### Non-Databricks Sources

None — all sources are Databricks.

## Executive Overview

**Complexity**: Medium (score 6) — root 🔧 2 · depth 1 · EXCLUDE LODs 1 · sheet swap 1 · worksheets + objects 1

**Rationale**: Two mirrored single-table sources feed four heatmaps. Registered users is an EXCLUDE LOD that turns into a window measure. Its string-wrapped copy is used as a row header, which a heatmap can't do. A parameter switches between the Cumulative and Distributive sheets, and the global `Journey` filter points at a column that doesn't exist in the new tables.

### Complexity Drivers (ranked by impact)

| # | Driver | Count | Impact | Resolution |
|---|---|---|---|---|
| 1 | EXCLUDE LOD used as a row header (STR(ATTR(...))) | 2 | 🔴 | Manual redesign |
| 2 | Parameter-driven sheet swap | 4 gating calcs / 2 controls | 🔴 | Manual: AI/BI has no sheet swap |
| 3 | `Journey` column missing in UC | 2 filter cards | 🔴 | Add the column to the UC tables |
| 4 | EXCLUDE LOD measure and the ratio built on it | 4 | 🟠 | Window measure (all values of day_bucket) plus a composed ratio |

## Feature Inventory

### Data Sources

| Connection Type | Count | Databricks? | Migration Impact |
|---|---|---|---|
| Databricks (with custom SQL / transforms) | 2 | Yes | Data-source filter becomes the DLMV `filter:` |

> Physical joins: 0 · Logical relationships: 0.

### Relationships

| Pattern | Count | Bucket | /importBI Resolution |
|---|---|---|---|
| Disconnected sources (blend helpers / parameter-driven) | 2 | ✅ | Independent mirrored sources, one per dashboard, no blends. Separate DLMVs |

### Data Modeling

| Feature | Population | Count | Classification | Note |
|---|---|---|---|---|
| Simple aggregations (SUM, AVG, etc.) | Classified | 2 | ⚠️ | SUM(activated) ÷ the EXCLUDE measure becomes a composed `MEASURE()` ratio |
| INCLUDE / EXCLUDE LODs | Classified | 4 | ⚠️ 2 / 🔧 2 | EXCLUDE day_bucket becomes a window measure over all day_bucket values. The STR() copy used as a discrete row header is 🔧 |
| Gating calcs (visibility / zone / sheet-swap / action flags) | Display & gating | 4 | 🔧 | Cumulative/Distributive flags switch which sheet is shown. AI/BI has no sheet swap |
| Parameters | Model feature | 1 | 🔧 | Not in calc %. Its only role is the sheet swap |

### Row-level Calculations, Groups, Bins & Sets

| Pattern | Count | Bucket | /importBI Handling |
|---|---|---|---|
| Row-level calculated fields (arithmetic, IF/CASE, string/date) | 2 | ✅ | CASE becomes a DLMV dimension. `WHEN null` never matches in Tableau, so the field just passes `l1_tag` through |

### Visualizations

| Visual / Mark Type | Count | AI/BI Equivalent | Issues |
|---|---|---|---|
| Heatmap (square marks, day_bucket × month) | 4 | Heatmap | Measure-as-row-header is lost. The two Cumulative sheets use quick running totals, which become window measures ordered by day_bucket. Tableau sorts that string alphabetically (D0, D1, D16-D30…) |

### Interactivity & Filters

| Filter metric | Count |
|---|---|
| Distinct filter fields | 6 |
| Worksheet filter instances | 12 |
| Dashboard controls (filter cards) | 6 (+2 parameter controls) |
| Measure Names / Measure Values (display selection — not a data filter) | 4 |

| Feature | Count | Status |
|---|---|---|
| Filter controls (quick filters) | 6 | ✅ 4 / 🔧 2 (`Journey` missing) |
| Dynamic zone visibility / sheet swapping | 2 | 🔧 |

## Automation Classification

### Feature Classification

| Feature (from Inventory) | Population | Count | Bucket | /importBI Behavior |
|---|---|---|---|---|
| Simple aggregations (SUM, AVG, etc.) | Classified | 2 | ⚠️ | Composed ratio over the window measure |
| INCLUDE / EXCLUDE LODs | Classified | 4 | ⚠️ 2 / 🔧 2 | Window measure. Row-header copy needs redesign |
| Gating calcs | Display & gating | 4 | 🔧 | Sheet swap needs redesign |
| Row-level calculated fields | Row-level | 2 | ✅ | DLMV dimension |
| Data-source filters / direct sources | Model | 4 | ✅ | DLMV `filter:` |
| Parameters | Model | 1 | 🔧 | Sheet swap only |
| Heatmaps (including running totals) | Visual | 4 | ⚠️ | Heatmap plus window measures |
| business_channel1 / l1 tag filter cards | Visual | 4 | ✅ | Page/global filters |
| Journey filter cards | Visual | 2 | 🔧 | Column missing in UC |
| Not-null filter on the row-header LOD | Visual | 1 | 🔧 | Tied to the 🔧 root |
| Parameter (sheet-swap) controls | Visual | 2 | 🔧 | No AI/BI equivalent |

### Automation Summary

| Bucket | Features | Classified Calcs | % of Classified Calcs |
|---|---|---|---|
| ✅ Auto | 3 | 0 | 0.0% |
| ⚠️ Auto + workaround | 3 | 4 | 66.7% |
| 🔧 Manual | 6 | 2 | 33.3% |

**Auto %**: 0.0% (small n) · **Auto with review %**: 66.7% (of 6 classified calcs, small n)  
**Root 🔧 calcs**: 6 roots (2 classified LODs + 4 gating calcs) block 0 dependents (0 of them 🔧); max calc depth 3

| Layer | Items | ✅ | ⚠️ | 🔧 | Auto with review % |
|---|---|---|---|---|---|
| Model layer | 7 | 6 | 0 | 1 | 85.7% (small n) |
| Calcs (classified) | 6 | 0 | 4 | 2 | 66.7% (small n) |
| Visual layer | 13 | 4 | 4 | 5 | 61.5% |
| Display & gating calcs | 4 | 0 | 0 | 4 | 0.0% (small n) |

**Unused / disabled calcs (excluded)**: 0 (the empty, unplaced worksheet "Sheet 3" is ignored)  
**Row-level calcs, groups, bins & sets (Model layer, not in calc %)**: ✅ 2 / ⚠️ 0 / 🔧 0

## Automation Uplift with Reference Patterns

No matching pattern — no uplift; baseline applies.

## Readiness Summary

**Primary blockers** (root 🔧 calcs, by family):

- Gating calcs — 4 roots
- INCLUDE / EXCLUDE LODs — 2 roots

**Data prerequisites** (Unity Catalog):

- Add `Journey` to `product_activation` and `product_activation_post_launch`, or decide to drop the global Journey filter
- Re-point from `main.sample_workbooks` (captions say `dev_sandbox`) to `sample_catalog.tableau_migration`

**Semantic-model remediation** (🔧 only, before conversion):

- INCLUDE / EXCLUDE LODs — 2 roots
- Gating calcs — 4 roots (names are in the 🔧 Manual Adjustment Report)

**Dashboard-gating calculations**:

- 4 Cumulative/Distributive flags (2 per source), switched by the Conversion parameter, decide whether the Cumulative or Distributive heatmap is shown on each dashboard

**Visualization / interaction redesign** (🔧 visuals/interaction):

- Replace the sheet swap: show both heatmaps, or put them on separate pages
- Rebuild the "registered users" row header, e.g. as a separate counter/table next to the heatmap

**Recommended next steps**:

1. Resolve prerequisites (`Journey` column, re-point the connection)
2. Rebuild the 6 root 🔧 calcs (2 LOD row headers, 4 sheet-swap flags)
3. Run /importBI for ✅ and ⚠️ items
4. Review ⚠️ workaround results (EXCLUDE window measure, running totals)

### Specific Risks

- The running total follows alphabetical day_bucket order (D0, D1, D16-D30, D2-D7…). Tableau does the same today, but it is probably not the intended order.
- `case [l1_tag] when null` never assigns "legacy". Copy that behaviour exactly; don't turn it into COALESCE.
- The post-launch dashboard's Journey card excludes null by default, so the Journey filters on the two dashboards behave differently.

### Validation Checks

- Registered users stays constant across day_bucket within each month
- Activations ratio and cumulative values match Tableau for each month
- The l1_tag data-source filter keeps null rows

---
