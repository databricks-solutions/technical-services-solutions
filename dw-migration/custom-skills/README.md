# Custom Skills for Genie Migrate — Prompts, Template, Examples

Reusable starting points for **custom migration skills** in
[Genie Migrate](https://docs.databricks.com/aws/en/migration/genie-migrate/).
A custom skill is a single `SKILL.md` that encodes *your project's* conversion
standards (catalog mapping, naming, security, in-house functions, review policy),
so every converted file follows them, whichever subagent converted it.

## What's here

| File | What it is | Use it to |
|------|------------|-----------|
| `genie-code-skill-builder.md` | Prompt series P0–P5 (+ one-shot variant) for a Genie Code session | Interview the team, generate the skill, refine it from converter feedback, promote and maintain it |
| `SKILL-template.md` | One template with `{{PLACEHOLDERS}}` for both targets: shared sections A and C–E, plus a SQL-target and a Notebook-target variant of section B (and of some F checks) | Fill in by hand, or let the prompts fill it in |
| `example-tsql-to-dbsql.SKILL.md` | Filled-in, illustrative T-SQL → Databricks SQL skill | See what a small first iteration looks like |
| `example-tsql-to-pyspark.SKILL.md` | Filled-in, illustrative T-SQL → Databricks notebook (PySpark) skill, same fictional estate | Compare what changes for a notebook target |

## One skill per conversion type

The rules a skill needs depend on the target. Build **one skill per conversion
type**, and state the scope in its `description` so the converter loads the right one.

| Conversion type | Source → Target | What the rules focus on | Template variant |
|-----------------|-----------------|-------------------------|------------------|
| SQL → SQL | T-SQL, Oracle, Snowflake, Redshift, BigQuery, Teradata → Databricks SQL | Per-schema mapping & naming, procedure security, tables & clustering, views, functions, customer constructs, review policy | `[SQL target]` — section B-SQL |
| SQL → Notebook | Same sources → Databricks notebooks (DataFrame API + `spark.sql`) | Same mapping, naming, constructs, and review policy, **plus** procedure → notebook, parameters, style, layout, rerun-safe writes, control flow, errors, compute & orchestration | `[Notebook target]` — section B-NB |

## Prerequisites

- A Databricks workspace with Genie Migrate and Genie Code enabled, and a
  migration project with the source code loaded.
- Write access to your user folder (`/Users/<you>/`) for the personal skill.
  Promoting it to `Workspace/.assistant/skills/` needs write access there, which
  is usually a workspace admin task.

## How to use

1. **Inventory** existing skills so a new one doesn't conflict (P0).
2. **Build** the skill: run the P1 interview and P2 generation in Genie Code, or
   fill in `SKILL-template.md` yourself. Keep only the section-B variant for your target.
3. **Save it as a personal skill** while you iterate:
   `/Users/<you>/.assistant/skills/<skill-name>/SKILL.md`. The file must be named
   `SKILL.md`, so rename the template or an example when you copy it.
4. **Convert a whole logical unit** (pipeline, project, or (sub)domain), not a
   hand-picked sample. Turn the converter's notes, action items, and your manual
   edits into rules (P3–P4). Rerun the affected files.
5. **Exit criteria:** a logical unit that wasn't used to write the rules comes back
   with no rule violations, no new action items, and every remaining flag on the
   always-flag or out-of-scope list.
6. **Promote** to `Workspace/.assistant/skills/<skill-name>/SKILL.md`, delete the
   personal copy (P4b), and convert the rest of the project. Back the folder with
   Git and treat skill changes like code.
7. **Maintain:** prune rules that never fire or that duplicate default behavior (P5).

Genie Code picks up the skill on the next conversion; ask it which skills it applied to confirm.

## What belongs in a custom skill — and what doesn't

**Put in:** project decisions (source → target mapping per schema, naming,
reference policy, security mode, clustering), customer-specific constructs
(custom types, in-house functions, deprecated objects, environment literals),
corrections the converter got wrong **more than once**, and an explicit review
policy (convert silently vs always flag).

**Leave out:** standard dialect translation (the built-in migration skill handles
it), restructuring (split/merge tables, new grain, re-layering — keep the mapping
1:1 and send these to a modernization backlog), rules you can't check in the
output, and secrets, hostnames, customer names, or personal data — workspace
skills are visible to everyone in the workspace.

## Validation is separate

During the conversion loop, the converter checks that the code runs on Databricks
and passes semantic checks; it doesn't validate against real data. After
conversion, compare results on equivalent test data: row counts, hash or `EXCEPT`
comparisons, procedure / notebook outputs for the same inputs. For notebooks,
also rerun to confirm writes are idempotent.
