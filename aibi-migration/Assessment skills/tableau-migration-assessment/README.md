# Tableau Migration Assessment

A read-only profiling skill that assesses Tableau files for migration to
Databricks AI/BI dashboards. It profiles each file, classifies every feature as
Auto / Auto + workaround / Manual (anchored to the `/importBI`
migration agent), and estimates the automation uplift from applying
[uc-semantics-patterns](https://github.com/databricks-solutions/uc-semantics-patterns).

It **does not convert anything** — no datasets, no widgets, no dashboards are created.

**Current version**: 2.0.2 — see [CHANGELOG.md](CHANGELOG.md).

> [!CAUTION]
> Results are produced by an LLM-based agent under active development and are
> **indicative only** — review and validate them before planning a migration. See
> the full [Disclaimer](../README.md#disclaimer).

For installation, invocation, prerequisites (including GitHub access for the
Automation Uplift), and troubleshooting, see the [main README](../README.md).

> [!NOTE]
> The skill reads uc-semantics-patterns live from GitHub at each run. If the
> Automation Uplift section shows "Pattern repo unavailable", work through the
> [GitHub connectivity checklist](../GITHUB_CONNECTIVITY.md).

## Supported file types

| Type | What it is | Profiled as |
|---|---|---|
| `.twb` | Raw workbook XML | Full workbook |
| `.twbx` | Zipped workbook (XML + extracts + resources) | Full workbook |
| `.tds` | Raw data-source definition (connection + calc fields) | Model-only |
| `.tdsx` | Zipped data source (`.tds` + extract) | Model-only |

`.tds` / `.tdsx` have no worksheets, dashboards, filters, or actions, so their
visual/interaction sections collapse into a single model-only callout.

## Example prompts

Start prompts with `@tableau-migration-assessment` so the skill is used.

Assess a UC Volume (bulk):
```
@tableau-migration-assessment assess the Tableau files in /Volumes/catalog/schema/volume/ for AI/BI migration.
```

Assess attached files:
```
@tableau-migration-assessment profile these workbooks for migration complexity. <attach .twb/.twbx/.tds/.tdsx files>
```

Run the assessment and get the 🔧 Manual Adjustment Report in one pass:
```
@tableau-migration-assessment assess the Tableau files in /Volumes/catalog/schema/volume/
and include the 🔧 Manual Adjustment Report.
```

If the run falls back to a plain `/importBI` assessment:
```
@tableau-migration-assessment wrap up the migration report.
```

Convert with the patterns repo (when the Automation Uplift section shows a
positive uplift):
```
/importBI Convert the workbook [attach the file, or provide a volume path], as additional
reference for the calculations conversion use https://github.com/databricks-solutions/uc-semantics-patterns
```

## What it does

1. **Enumerate** — lists all `.twb` / `.twbx` / `.tds` / `.tdsx` files at the path
   (or uses attached files) and reports the count before proceeding.
2. **Prerequisites check** — flags connection strings/parameters to resolve,
   non-Databricks sources (and their in-source transforms — custom SQL, unions,
   cross-DB joins, filters — to rebuild as source views), `.hyper` extracts, the
   source-table inventory, source dependencies (never drop a source another object
   uses), and relationship/join quality (disconnected sources, fact-to-fact,
   mismatched keys, many-to-many, cardinality overrides).
3. **Profile** — hands each file to the `/importBI` specialist in **profile-only**
   mode, asking it to state how it would handle each category (transformations,
   relationships by pattern, calculation families, row-level calcs/groups/bins/sets,
   cross-datasource ratios, unconvertible calcs with names, unused, display & gating
   calcs, calc dependencies). With **2+ files, profiling runs in parallel batches of
   up to 4 at a time where the environment supports concurrent handoffs**, otherwise
   sequentially; a single file is profiled directly. All files are profiled in one
   run — you only see a `Profiled <i>/<n>` progress line per file, with no need to
   reply "continue". Each answer is reduced to a short structured digest, so large
   batches fit.
4. **Consolidate** — reads uc-semantics-patterns live once per run (every report
   header shows whether it was read), builds an Individual Report for each file
   (with its own Automation Summary and Uplift), groups data sources shared across
   files, then aggregates everything into the Migration Summary Report and flags
   outliers.
5. **Consistency check (mandatory, silent)** — reconciles every calc population and
   bucket count, checks that calculation-family counts add up to the total, keeps
   row-level calcs and model features out of the calc %, checks root 🔧 + dependents
   and the complexity score, and — in bulk runs — that portfolio counts equal the sum
   over unique data sources.
6. **Follow-ups** — offers the 🔧 Manual Adjustment Report (printed straight away if
   requested up front). For 6+ files it also offers the full Individual Report for
   files you choose.

## Output

The report layout depends on how many files are assessed:

| Files | Report |
|---|---|
| 1 | One full Individual Report |
| 2–5 | Migration Summary Report + a full Individual Report per file |
| 6+ | Migration Summary Report + a compact Individual Report per file; ask for the full report of any file afterwards |

**Migration Summary Report** (bulk runs, opens the report):

- **Unique Data Sources** — data sources shared across files (e.g. a `.tdsx` and the
  workbooks that use it) are grouped and counted once in every portfolio total.
- **Complexity Distribution** and overall portfolio complexity.
- **Per-Workbook Automation** — each file's complexity score, Auto % and Auto with
  review % (baseline and with patterns), root 🔧 calcs, uplift, and outlier flag,
  plus a distribution line.
- **Portfolio Automation Summary** — the rate for all files (unique data sources),
  excluding outliers, and the per-file median.
- **Automation Uplift with Reference Patterns** — roll-up of the per-file uplift.
- **Outliers** — files flagged (3+ file runs) because they hold more than 40% of the
  portfolio's classified calcs and more than twice the average share, or (with at
  least 10 classified calcs) their rate is more than 20pp away from the rest. Their
  statistics are shown separately.
- **Cross-cutting Findings** and a **Recommended Migration Sequence**.

**Individual Report** (one per file): metrics, prerequisites (including a **Data
Source Transformations** table), executive overview with the complexity score and
drivers, a feature inventory with a grouped **Relationships** table and a separate
**Row-level Calculations, Groups, Bins & Sets** block, Automation Classification
(✅ Auto / ⚠️ Auto + workaround / 🔧 Manual) with layer rates, Automation Uplift with
reference patterns, and a readiness summary. The **compact** form (6+ files, up to
~25 lines each) keeps a metrics line, the ⚠️/🔧 families, a combined Automation
Summary & Uplift table, and the top root 🔧 blockers. See the
[example](Tableau%20Sample%20-%20Migration%20Assessment.md) and
[How to read the report](#how-to-read-the-report).

Individual 🔧 item names are **not** inlined in the main report — they appear only
in the optional **🔧 Manual Adjustment Report**, organised by **root 🔧 calcs** (the
calcs whose own formula blocks conversion), each with its data source, reason, and
the calcs it blocks — no top-N cap. It uses the same format whether you ask for it
in the first prompt or later. See the
[example](Tableau%20Sample%20-%20Manual%20Adjustment%20Report.md).

The report is returned in chat (summary first, then the per-file sections). You can
optionally ask to save the results in MD and HTML format in your user folder.

## How to read the report

The examples in this folder come from a two-file run on two sample workbooks
(Partner Campaign Performance and Product Activation):
[Migration Assessment](Tableau%20Sample%20-%20Migration%20Assessment.md)
and [🔧 Manual Adjustment Report](Tableau%20Sample%20-%20Manual%20Adjustment%20Report.md).
Because the run has more than one file, it opens with the Migration Summary Report,
followed by a full Individual Report per file. The steps below go through it in the
order a reviewer usually reads it.

**Migration Summary Report**

1. **Header and metrics table.** Check what was scanned and whether the patterns
   repo was read (`Reference patterns: read live — 7 patterns checked`). If it says
   "Pattern repo unavailable", the uplift isn't computed. See the
   [GitHub connectivity checklist](../GITHUB_CONNECTIVITY.md). The metrics table
   gives the size of the portfolio. *Root 🔧 calcs / blocked dependents* (`7 / 0`)
   is the manual effort: seven calcs to rebuild, and none of them blocks another
   calc.
2. **Unique Data Sources and Complexity Distribution.** Shared data sources are
   counted once in every portfolio total (none are shared in the example). The
   distribution shows how many workbooks are Low / Medium / High, with a one-line
   reason for the overall rating.
3. **Per-Workbook Automation.** One row per file: complexity score, Auto % and
   **Auto with review %** (baseline and with patterns), root 🔧 calcs and uplift.
   Use it to spot the files that need the most work. In the example, Partner
   Campaign Performance is 95.5% → 100.0%, while Product Activation stays at
   66.7% (small n) with 6 root 🔧 calcs.
4. **Portfolio Automation Summary.** The rate for all files, excluding outliers,
   and the per-file median. When one large file holds most of the calcs (22 of 28
   in the example), compare the calc-weighted rate (89.3%) with the median (81.1%)
   to see how much that file shapes the result.
5. **Automation Uplift with Reference Patterns and Outliers.** Which
   uc-semantics-patterns recipes apply, in which files, and the portfolio rate
   before and after patterns. Outlier rules only apply from 3 files up.
6. **Cross-cutting Findings and Recommended Migration Sequence.** Recurring 🔧
   families, data prerequisites across files (for example, a `Journey` column
   missing from the UC tables, `.hyper` extracts to re-point), and the waves to
   migrate in: quick wins first, redesign work last.

**Individual Report** (one per file)

1. **Header and metrics table.** Worksheets and dashboards, live vs extract data
   sources, classified calcs by type, display & gating calcs, row-level calcs,
   unused calcs, root 🔧 calcs with max calc depth, parameters, and user filters.
2. **Prerequisites.** These come before conversion:
   - **Connections & Parameters**: connections to re-point (for example, from the
     original workspace's `main.sample_workbooks` to the target UC schema),
     `.hyper` extracts, and whether each parameter resolves or has no consumer.
   - **Source Tables**: whether each table is in UC with all referenced columns.
     Look for *column missing* notes.
   - **Data Source Transformations**: custom SQL, data-source filters and other
     in-source logic, and how `/importBI` rebuilds it.
   - **Non-Databricks Sources**: sources that must be loaded or federated first.
3. **Executive Overview.** The complexity (Low / Medium / High, with its score and
   breakdown) and the **Complexity Drivers** table, ranked by impact (🔴 high,
   🟠 medium, 🟡 low). In the example, Product Activation's top drivers are an
   EXCLUDE LOD used as a row header, a parameter-driven sheet swap, and a missing
   column. Read this table first if you only have a minute.
4. **Feature Inventory.** What the workbook contains: data sources, grouped
   relationships, data modeling (calculation families and parameters), the
   **Row-level Calculations, Groups, Bins & Sets** block, visualizations, and
   interactivity & filters. Use it to check the counts against the source file.
   It doesn't decide anything by itself.
5. **Automation Classification.** ✅ / ⚠️ / 🔧 per feature, then the Automation
   Summary with **Auto %** and **Auto with review %**, the headline rate (see
   [How the numbers are counted](#how-the-numbers-are-counted)). The **layer
   table** gives separate rates for the model, classified calcs, visuals, and
   display & gating calcs. A high calc rate with a low visual rate (or the
   reverse) shows where the manual work is.
6. **Automation Uplift with Reference Patterns.** The 🔧 families that a
   uc-semantics-patterns recipe can move to ⚠️, the recipe folder to use, and the
   revised rates. In the example, the `INDEX()` Top-N filter in Partner Campaign
   Performance maps to the `Ranking/` recipe (95.5% → 100.0%, +4.5pp, and the
   complexity can drop from High (8) to Medium (7)). "No matching pattern" means
   the baseline applies.
7. **Readiness Summary.** The action list:
   - **Primary blockers**: root 🔧 calcs by family.
   - **Data prerequisites** and **semantic-model remediation**: do these before
     you run `/importBI`.
   - **Dashboard-gating calculations**: calcs that decide which sheet or zone is
     shown (for example, a Cumulative / Distributive sheet swap). AI/BI has no
     sheet swap, so these need a layout decision.
   - **Visualization / interaction redesign**: the 🔧 visuals and interactions to
     rebuild by hand.
   - **Recommended next steps**, **Specific Risks** and **Validation Checks**: use
     the last two to compare the converted dashboard with the original workbook.

**🔧 Manual Adjustment Report.** It's grouped by calculation family. Each 🔧
**root calc** (a calc whose own formula blocks conversion) has a row with its data
source, workbook, the blocking construct, and the calcs it blocks (`Blocks`
column), followed by redesign suggestions where they apply. Plan the manual effort
by root: fixing the root also fixes its dependents. Gating calcs are listed here
too, even though they're not in the headline rate. The closing per-workbook
subtotals and *Consistency* line should match the 🔧 counts in the main report.
If they don't, rerun the assessment.

> [!TIP]
> In bulk runs, read the Per-Workbook Automation table and Outliers first, then
> open the Individual Reports of the files that stand out.

## How the numbers are counted

- **Auto %** = ✅ ÷ classified calcs (aggregate calcs, LODs, table calcs,
  cross-datasource ratios). **Auto with review %** = (✅ + ⚠️) ÷ classified calcs — the
  headline rate; ⚠️ items convert automatically but need review. Rates on fewer than
  10 items are marked `(small n)`.
- **Display & gating calcs** — color / shape / label / title calcs and visibility /
  zone / action flags — are reported separately and not in the headline rate.
  Gating calcs are still assessed for readiness.
- **Unused calcs** are excluded only when the file has worksheets and its data
  source isn't shared. For `.tds` / `.tdsx` files, model-only workbooks, and shared
  data sources they're shown as "not used in this file" and stay in the counts.
- **Root 🔧 calcs** are the manual effort units: a 🔧 calc blocked only because it
  references another 🔧 calc is listed under that root.
- **Calculation families** come from a fixed list (simple aggregations, FIXED and
  INCLUDE / EXCLUDE LODs, constant and dynamic LOOKUP, analytical and
  mark-positioning windows, cross-datasource ratios, row-level, display, gating), so
  they compare across files and runs.
- **Complexity** is a points score (root 🔧 calcs, calc volume and depth, sources and
  extracts, blends, LODs, table-calc types, actions and dynamic zone visibility,
  user filters, worksheet volume, advanced visuals, layer rates): 0–3 Low, 4–7
  Medium, 8+ High.

## Notes

- **Read-only.** The skill never converts, creates datasets, or creates widgets —
  this constraint applies to parallel subagents too.
- **`/importBI` is the source of truth.** Every ✅/⚠️/🔧 bucket and handling cell
  comes from the `/importBI` profile; anything it did not state is marked
  `Not stated by /importBI — verify` and classified 🔧 Manual.
- **Tableau only.** Power BI files use a separate framework
  (`pbi-migration-assessment`).
- Classification reflects what `/importBI` reports **today**; the Automation Uplift
  section shows the additional automation achievable with uc-semantics-patterns
  recipes (read live) on top of that baseline.
- `SKILL.md` is the authoritative specification; if this README diverges from it,
  `SKILL.md` wins.
