# 🔧 Manual Adjustment Report

**Source path**: `/Volumes/sample_catalog/tableau_dashboards/tableau_sample/` | **Date scanned**: 2026-11-03  
**Companion report**: [Tableau Sample - Migration Assessment.md](Tableau%20Sample%20-%20Migration%20Assessment.md)

**Root 🔧 calcs**: 7 (manual effort units) | **Blocked dependents**: 0 (of which 🔧: 0)

## INCLUDE / EXCLUDE LODs — 2 roots, 2 🔧 calcs

| Root Calc | Data Source | Workbook | Reason | Blocks |
|---|---|---|---|---|
| `Product registration` (`Calculation_0001`) | product_activation | Product Activation_migrated.twb | `STR(ATTR({EXCLUDE [day_bucket]: SUM([registered])}))`: a string version of an EXCLUDE LOD aggregate is used as a discrete row header next to `mnth` on the heatmap. A heatmap axis can't take a measure, and a source-computed dimension wouldn't react to the business_channel1 / l1 tag / Journey filters | 0 calcs (also has an exclude-null worksheet filter on Cumulative and Distributive) |
| `Post-launch Activated` (`Calculation_0001`) | product_activation_post_launch | Product Activation_migrated.twb | Same pattern on `post_launch_activated`: an EXCLUDE LOD aggregate wrapped in STR() and used as a heatmap row header | 0 calcs (also has an exclude-null worksheet filter on post_launch_Cumulative and post_launch_Distributive) |

## Table calc — analytical windows (running / moving / rank / period) — 1 root, 1 🔧 calc

| Root Calc | Data Source | Workbook | Reason | Blocks |
|---|---|---|---|---|
| `Top 100 Filter` (`Calculation_0002`) | Top Partners | Partner Campaign Performance_migrated.twb | `INDEX() <= 100` is used as a Top-N row limit on the filter shelf, with Compute Using = Columns and the table sorted by SUM(total_responses) descending. INDEX itself converts to a `ROW_NUMBER()` measure, but the record limit has no direct equivalent. Pattern uplift: Ranking → Row Number (`ROW_NUMBER() OVER (ORDER BY SUM(total_responses) DESC, MIN(partner_id))`), then a widget filter keeping rows ≤ 100 | 0 calcs (Top Tier-1 Partners w/o Campaign and Top Tier-2 Partners w/o Campaign tables) |

## Gating calcs (visibility / zone / sheet-swap / action flags) — 4 roots, 4 🔧 calcs

| Root Calc | Data Source | Workbook | Reason | Blocks |
|---|---|---|---|---|
| `Cumulative filter` (`Calculation_0003`) | product_activation | Product Activation_migrated.twb | Sheet swap: `CASE [Conversion] WHEN 'Cumulative' THEN true ELSE false END` is a worksheet filter that shows or hides the whole Cumulative heatmap. There is no column to filter on, and AI/BI has no sheet swap | 0 calcs (Cumulative worksheet and the Conversion control) |
| `Distributive Filter` (`Calculation_0004`) | product_activation | Product Activation_migrated.twb | Sheet swap: the matching flag for 'Distributive' shows or hides the Distributive heatmap | 0 calcs (Distributive worksheet) |
| `Cumulative filter` (`Calculation_0003`) | product_activation_post_launch | Product Activation_migrated.twb | Same sheet-swap flag on the post-launch source | 0 calcs (post_launch_Cumulative worksheet and the Conversion control) |
| `Distributive Filter` (`Calculation_0004`) | product_activation_post_launch | Product Activation_migrated.twb | Same sheet-swap flag on the post-launch source | 0 calcs (post_launch_Distributive worksheet) |

**Suggested redesign for the sheet swap**: drop the Conversion control and either place both heatmaps on the page (Cumulative above Distributive) or put them on separate pages.

**Per-workbook subtotals**: Partner Campaign Performance — 1 root, 1 🔧 calc; Product Activation — 6 roots, 6 🔧 calcs.

**Consistency**: 7 roots + 0 🔧 dependents = 7 🔧 calcs. That matches the 🔧 counts in the Automation Summary plus the Display & gating lines (Partner Campaign: 1 classified; Product: 2 classified + 4 gating). The family counts match Feature Classification.
