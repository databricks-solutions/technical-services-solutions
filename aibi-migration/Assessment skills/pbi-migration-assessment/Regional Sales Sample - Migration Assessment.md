# Individual Report — Regional Sales Sample.pbit

**File**: Regional Sales Sample.pbit | **Type**: .pbit | **Storage**: Import | **Date scanned**: 2026-12-17
**/importBI**: version not reported | **Reference patterns**: read live — 8 patterns checked

**Source path**: `/Volumes/<catalog>/<schema>/<volume>/Regional Sales Sample.pbit`

| Metric | Count |
|---|---|
| Pages / visuals | 9 (4 regular + 5 hidden drillthrough) / 138 |
| Fact / Dimension tables (excl. auto date/time) | 2 / 7 (+2 disconnected helper tables) |
| Auto date/time tables (excluded) | 0 |
| Physical data sources | 1 (Excel workbook on SharePoint) |
| Business measures | 14 |
| Display measures | 1 |
| Unused measures (excluded) | 0 |
| 🔗 External measures (EXTERNALMEASURE, not in rates) | 0 |
| Root 🔧 measures / blocked dependents | 1 / 6 |
| Calculated columns / tables | 5 / 3 |
| Calculation groups | 0 |
| RLS roles (static / dynamic) / OLS | 0 / 0 / No |

## Prerequisites

### M-Query Parameters

| Parameter | Status | Action |
|---|---|---|
| None | — | No M parameters are defined |

### Source Tables

| UC Schema.Table | Used By | Accessible |
|---|---|---|
| None in UC: 8 Excel tables (AccountTbl, IndustryTbl, OpportunityTbl, OwnerTbl, ProductTbl, ContactTbl, TerritoriesTbl, CampaignsTbl) | Accounts, Industries, Opportunities, Owners, Products, Contacts, Territories, Campaigns | Not in UC. Must be loaded into UC first |

### M-Query Transformations

| Query Type | Count | Depends on / Used by | /importBI Handling |
|---|---|---|---|
| Non-Databricks source + transforms (type changes, removed columns, row filters, renames, integer divide, added date columns) | 8 | No dependencies between queries | After the data is in UC, the transforms are rebuilt as source SQL views |
| Dependent query | 0 | — | — |

### Non-Databricks Sources

- `Excel.Workbook(Web.Contents(...))`: one SharePoint-hosted Excel workbook feeds all 8 source queries. The data must be loaded into UC (ingest or federation) before conversion.
- ⚠️ In the Opportunities query, the created and close dates are generated from `DateTimeZone.UtcNow()`, so they move forward at every refresh. Decide whether to freeze these dates when loading or to recompute them in a view with `current_date()`.

### External Semantic Models

None — no EXTERNALMEASURE

## Executive Overview

**Overall Complexity**: Medium (score 5) — root 🔧 1 · non-Databricks sources 1 · what-if parameter 1 · custom/unsupported visuals 2

**Rationale**: This is a small, clean star schema: 8 active many-to-one relationships, no row-level security and no calculation groups. 13 of the 14 business measures convert automatically. The work is concentrated in three areas: loading the Excel/SharePoint data into UC, one what-if parameter that drives the pipeline and forecast measures, and six AI or custom visuals that have no AI/BI equivalent.

### Complexity Drivers (ranked by impact)

| # | Driver | Count | Impact | Resolution |
|---|---|---|---|---|
| 1 | Excel/SharePoint source, not in UC | 8 tables | 🔴 | Load into UC, then rebuild the M steps as source views |
| 2 | What-if forecast adjustment (GENERATESERIES + SELECTEDVALUE) | 1 root, 6 dependents | 🟠 | Build the measures at the default 0% adjustment; re-apply the multiplier through a dashboard parameter |
| 3 | AI and custom visuals (Key Influencers, Decomposition Tree, Smart Narrative, Power Automate) | 6 | 🟠 | Redesign as standard charts or drop |
| 4 | Conditional formatting (gradients, data bars, rule-based) | 17 visuals | 🟡 | Re-apply manually where the widget supports it |
| 5 | Drillthrough pages and bookmarks | 5 / 2 | 🟡 | Become standalone pages with filters; no drill navigation |

## Feature Inventory

### Data Sources

| Connection Type | Count | Databricks? | Migration Impact |
|---|---|---|---|
| Calculated / DATATABLE | 3 | Abstraction | Calendar becomes a source view; the what-if table becomes a dashboard parameter; the measure-host table (`{1}`) is not needed |
| Non-Databricks (Excel via SharePoint) | 8 | No | Requires migration / federation |

### Relationships

| Pattern | Count | Bucket | /importBI Resolution |
|---|---|---|---|
| Standard M:1, active, single direction | 8 | ✅ | Metric view joins: Opportunities is the star root, with Accounts → Industries / Territories as a snowflake; Contacts → Accounts goes in its own view if needed |
| Joins on differently named columns | 1 (included in the 8) | ✅ | Opportunities[CloseDate] = Calendar[Date] becomes an explicit join condition |
| Disconnected tables (slicer helpers) | 2 | 🔧 / ✅ | Forecast Adjustment (what-if) becomes a dashboard parameter; Calculations is a measure host and is dropped |

### Data Modeling

| Feature Group | Population | Count | Classification | Note |
|---|---|---|---|---|
| Simple aggregations | Business | 2 | ✅ | COUNT(*); ratio of won to closed |
| CALCULATE with filters | Business | 5 | ✅ | Status filters become `FILTER (WHERE …)`; MROUND becomes ROUND(x/n)*n |
| CALCULATE with filters | Business | 2 | ⚠️ | Open-pipeline revenue that depends on the what-if value |
| Simple aggregations (composed forecast) | Business | 3 | ⚠️ | Composed from measures; inherits the what-if adjustment |
| Iterators | Business | 1 | ⚠️ | AVERAGEX over the won-revenue measure becomes AVG(value) over won rows |
| Field / what-if parameters | Business | 1 | 🔧 | SELECTEDVALUE over a GENERATESERIES table |
| Dynamic titles & labels | Display | 1 | 🔧 | CONCATENATE text for slicer alt text |

### Calculated Columns & Tables

| Pattern | Count | Bucket | /importBI Handling |
|---|---|---|---|
| Columns relative to TODAY() (weeks open, days remaining) | 2 | ⚠️ | Source view with `current_date()` and `datediff` |
| Binning column (5-day bins) | 1 | ⚠️ | Source view: `floor(x/5)*5` |
| `BLANK()` / constant helper columns | 2 | ✅ | Dropped (layout helpers) |
| DAX calendar table (CALENDAR + relative periods) | 1 | ⚠️ | Source view built with `sequence()` / `explode`; relative columns computed from `current_date()` |
| What-if table (GENERATESERIES) | 1 | 🔧 | Replaced by a dashboard parameter (−80…20, step 10) |
| Measure-host table `{1}` | 1 | ✅ | Not needed |

### Visualizations

| Visual Type | Count | AI/BI Equivalent | Issues |
|---|---|---|---|
| Bar / column / line / combo charts | 19 | Bar / line / combo | Gradient colors are lost |
| Table / matrix | 7 | Table / pivot | Data bars and conditional icons are lost |
| Multi-value card (cardVisual) | 4 | Several counters | Each card is split into one counter per measure |
| Scatter with Play axis | 1 | Scatter | Play axis (animation) is dropped |
| Shape map | 1 | Choropleth map | Region keys need checking |
| Ribbon chart | 1 | Stacked column | Rank ribbons are lost |
| Funnel | 1 | Funnel | — |
| Key Influencers / Decomposition Tree / Smart Narrative | 3 / 1 / 1 | None | 🔧 Redesign |
| Power Automate (FlowVisual, custom) | 1 | None | 🔧 Drop |
| Page navigators / text, shapes, images | 21 / 75 | Pages / text widgets | Navigation becomes page tabs; shapes and images are dropped |

### Interactivity & Filters

| Feature | Count | Status |
|---|---|---|
| Page-level filters | 9 pages | ✅ Page / global filters |
| What-if slicer | 1 | 🔧 Dashboard parameter |
| Drillthrough target pages (single-select) | 5 | 🔧 Standalone filtered pages; no drill action |
| Bookmarks + bookmark navigator | 2 + 1 | 🔧 No bookmark equivalent |
| Conditional formatting | 17 visuals | 🔧 Manual re-styling |

## Automation Classification

### Feature Classification

| Feature (from Inventory) | Population | Count | Bucket | /importBI Behavior |
|---|---|---|---|---|
| Simple aggregations | Business | 2 | ✅ | Direct metric-view measures |
| CALCULATE with filters | Business | 5 | ✅ | Filtered aggregates in a metric view |
| CALCULATE with filters | Business | 2 | ⚠️ | Built at 0% adjustment; the what-if multiplier is applied in the dashboard |
| Simple aggregations (composed forecast) | Business | 3 | ⚠️ | Composed with `MEASURE()`; inherits the adjustment workaround |
| Iterators | Business | 1 | ⚠️ | Rewritten as AVG over won rows |
| Field / what-if parameters | Business | 1 | 🔧 | Metric views cannot take parameters; rebuild as a dashboard parameter |
| Dynamic titles & labels | Display | 1 | 🔧 | No dynamic measure-bound text |
| Relationships (M:1 active) | Model | 8 | ✅ | Metric view joins |
| Calc columns / tables | Model | 8 | ✅ 3 / ⚠️ 4 / 🔧 1 | Source views; the what-if table becomes a parameter |
| Excel source queries | Model | 8 | 🔧 | Data must be loaded into UC first |
| Standard visuals | Visual | 27 / 103 | ✅ / ⚠️ | Native widgets (⚠️ rows: cards, scatter, map, ribbon, navigation, text) |
| AI / custom visuals, what-if slicer, bookmark navigator | Visual | 8 | 🔧 | No equivalent |
| Conditional formatting, drillthrough, bookmarks | Visual | 24 | 🔧 | Manual |
| Page filters | Visual | 9 | ✅ | Page / global filters |

### Automation Summary

| Bucket | Features | Business Measures | % of Business Measures |
|---|---|---|---|
| ✅ Auto | 2 groups | 7 | 50.0% |
| ⚠️ Auto + workaround | 3 groups | 6 | 42.9% |
| 🔧 Manual | 1 group | 1 | 7.1% |

**Auto %**: 50.0% · **Auto with review %**: 92.9% (of 14 business measures)
**Root 🔧 measures**: 1 root blocks 6 dependents (1 of them 🔧)

| Layer | Items | ✅ | ⚠️ | 🔧 | Auto with review % |
|---|---|---|---|---|---|
| Model layer | 24 | 11 | 4 | 9 | 62.5% |
| Measures (business) | 14 | 7 | 6 | 1 | 92.9% |
| Visual layer | 171 | 36 | 103 | 32 | 81.3% |
| Display measures | 1 | 0 | 0 | 1 | 0% (small n) |

**Unused measures (excluded)**: 0
**🔗 External measures (excluded — assess source model separately)**: 0
**Calculated columns / tables (Model layer, not in measure %)**: ✅ 3 / ⚠️ 4 / 🔧 1

## Automation Uplift with Reference Patterns

| 🔧 Feature Group | Measures | Applicable Pattern | Reclassified To | Recipe |
|---|---|---|---|---|
| Field / what-if parameters | 1 | Currency conversion (query-time metric view parameters) | ⚠️ Auto + workaround | `Currency conversion/` — declare a typed `parameters:` entry (e.g. `p_forecast_adjustment`, INT, default `0`) and reference it by name in measure expressions; bind it at query time with `metric_view(p_forecast_adjustment => value)` |

**Revised Automation Summary (with patterns)**:

| Bucket | Business Measures (baseline) | Business Measures (with patterns) | % Baseline | % With Patterns |
|---|---|---|---|---|
| ✅ Auto | 7 | 7 | 50.0% | 50.0% |
| ⚠️ Auto + workaround | 6 | 7 | 42.9% | 50.0% |
| 🔧 Manual | 1 | 0 | 7.1% | 0.0% |

> **Automation uplift**: Applying
> [uc-semantics-patterns](https://github.com/databricks-solutions/uc-semantics-patterns)
> recipes during migration can raise Auto with review % from **92.9%** to
> **100.0%** (a **+7.1pp** improvement). The overall complexity stays Medium (score 5 → 4, because there are no root 🔧 measures left).

**What changes with the pattern**:
- The what-if table and slicer become one metric view parameter, so the matching dashboard filter has to pass the value to the metric view.
- The 6 dependents (pipeline revenue, open revenue, the forecast measures) apply `(1 + p_forecast_adjustment / 100)` inside the metric view, so the 0%-default workaround is no longer needed.
- On the model layer, the what-if table moves from 🔧 to ⚠️, so the model layer goes from 62.5% to 66.7% (16 of 24 items).

**Checked, no reclassification**:
- Calendars: the recipes cover fiscal and 4-5-4 retail calendars. This model uses a Gregorian calendar with relative periods. The repo recommends a materialized calendar table, which matches the existing ⚠️ source-view approach.
- Static segmentation: the 5-day bins are already ⚠️ through a source view.
- Display measure (slicer alt text): stays 🔧. It is outside the headline rate and no pattern covers dynamic text.
- Time intelligence, semi-additive, ranking, dynamic segmentation, ABC classification: no matching items in this file.

**To verify**: binding a dashboard parameter to a parameterized metric view in the dataset query, i.e. `FROM mv(p_forecast_adjustment => :adj)`.

## Readiness Summary

**Primary blockers** (root 🔧 measures, by feature group):
- Field / what-if parameters: 1 root (forecast adjustment value)

**Data prerequisites**:
- Load the 8 Excel tables into UC.
- Decide how to handle the created and close dates generated from `UtcNow()`: freeze them or recompute them.

**Pre-conversion remediation** (🔧 only):
- Plan a dashboard parameter to replace the what-if slicer and table. With the patterns applied: a metric view parameter `p_forecast_adjustment` (see Automation Uplift).

**Post-conversion manual work** (🔧 visuals/interaction):
- 6 AI/custom visuals
- 17 visuals with conditional formatting
- 5 drillthrough pages
- 2 bookmarks
- Dynamic alt-text label

**Recommended next steps**:
1. Load the data into UC and confirm access.
2. Rebuild the what-if adjustment as a dashboard parameter.
3. Run /importBI for the ✅ and ⚠️ items.
4. Review the forecast/pipeline measures and the source views that use TODAY().
5. Redesign the AI/custom visuals and re-apply the key formatting.

### Specific Risks
- Values relative to TODAY() (calendar relative periods, days remaining, generated dates) shift every day. Results won't match a Power BI snapshot that was refreshed on a different day.
- Dashboard numbers that depend on the forecast adjustment only match Power BI at the default 0% setting.

### Validation Checks
- Compare Revenue Won, Close %, Rev Goal and Forecast by owner and territory against Power BI at 0% adjustment.
- Check the calendar range and the bins for days remaining in the pipeline.
- Check the region keys on the choropleth map.

The measure-level manual work is in the companion file: Regional Sales Sample - Manual Adjustment Report.md.
