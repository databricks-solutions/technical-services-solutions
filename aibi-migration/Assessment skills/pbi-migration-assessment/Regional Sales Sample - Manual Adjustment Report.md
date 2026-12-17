# 🔧 Manual Adjustment Report — Regional Sales Sample.pbit

**Source path**: `/Volumes/<catalog>/<schema>/<volume>/Regional Sales Sample.pbit` | **Date scanned**: 2026-12-17
**Companion report**: Regional Sales Sample - Migration Assessment.md

**Root 🔧 measures**: 1 (manual effort units) | **Blocked dependents**: 6 (of which 🔧: 1)

## Field / what-if parameters — 1 root, 1 🔧 measure

| Root Measure | Table | Reason | Blocks |
|---|---|---|---|
| Forecast Adjustment Value | Calculations | `SELECTEDVALUE('Opportunity Forecast Adjustment'[Forecast Adjustment], 0)` reads a what-if slicer over a `GENERATESERIES(-80, 20, 10)` table. A plain metric view measure has no slicer selection to read. | 6: [Revenue In Pipeline], [Revenue Open] (direct); [Forecast], [Forecast %] (through Revenue In Pipeline); [Forecast by Win/Loss Ratio] (through Revenue Open); [Forecast Adjustment Slicer Alt Text] 🔧 (direct) |

## Dynamic titles & labels — 0 roots, 1 🔧 measure

| Measure | Table | Reason | Listed under root |
|---|---|---|---|
| Forecast Adjustment Slicer Alt Text 🔧 | Calculations | `CONCATENATE("Use the slicer to adjust the forecast, current value is ", [Forecast Adjustment Value])`: dynamic text bound to a measure, and AI/BI text widgets are static | Forecast Adjustment Value |

**Rebuild guidance**:
- Forecast Adjustment Value: replace it with a dashboard parameter (−80…20, step 10, default 0). With the patterns applied, use a metric view parameter `p_forecast_adjustment` instead (see Automation Uplift in the companion report). Revenue In Pipeline and Revenue Open then multiply by `(1 + p_forecast_adjustment / 100)`, and the 3 forecast measures inherit it through them.
- Forecast Adjustment Slicer Alt Text: replace it with a static text widget next to the parameter control (e.g. "Adjust the forecast by −80% to +20%"). The current value is shown by the parameter control itself.

**After uplift**: Forecast Adjustment Value moves to ⚠️. Forecast Adjustment Slicer Alt Text stays 🔧 and becomes its own root (display only, not in the headline rate).

**Consistency**: 1 root + 1 🔧 dependent = 2 🔧 measures = 🔧 in the Automation Summary (business 1 + display 1); group counts match the Feature Classification table (Field / what-if parameters 1, Dynamic titles & labels 1).
