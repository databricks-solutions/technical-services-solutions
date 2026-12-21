# Genie Code Prompt Series: Build and Refine a SQL-to-SQL Migration Skill
Copy-paste prompts for a Genie Code session in the workspace. They build a custom skill for Genie Migrate from the team's answers, then refine it with real converter feedback **before** the full conversion runs.

| **Setup** | **Feedback loop ↻** | **Roll-out** |
| :-- | :-- | :-- |
| P0 Inventory ➜ P1 Interview ➜ P2 Generate (personal skill) | P3 Convert a logical unit ➜ P4 Action items → skill update. Repeat on a new logical unit until the exit criteria are met | P4b Promote to workspace ➜ full conversion ➜ P5 Maintain |

Replace `<...>` before sending. Send the prompts one at a time.

---

## P0 — Inventory existing skills
```
Show me all migration skills available to me: workspace skills
(Workspace/.assistant/skills/) and my personal skills (/Users/<me>/.assistant/skills/).
For each one, give: name, description, which conversion type it targets
(SQL→SQL or SQL→Notebook), and its rules in one line each.
Then tell me whether any of them would also load for a <SOURCE_DIALECT> → Databricks SQL conversion and could conflict with a new project skill. Don't change anything.
```

---

## P1 — Interview (collect project decisions)
```
I want to create a custom migration skill for Genie Migrate.
Scope: <SOURCE_DIALECT> → Databricks SQL (SQL target only).

Interview me to collect the project rules. Ask ONE block at a time, wait for my answer, and never assume a value — if I say "not sure", record it as an open question.
Blocks:
1. Scope: skill name (kebab-case), source dialect, which object types are in scope.
2. Source → target mapping: list every source database.schema in scope. For EACH
   one ask: target catalog, target schema, object name rule (prefix / suffix / none / explicit rename list), and whether its tables get liquid clustering.
   Also: the default target for objects with no schema.
3. Naming details: should references to other in-scope objects use their new target names, or keep original names (objects already exist in the target)?
   Any object-level renames?
   Check the mapping for name collisions (two sources → same target name).
   Confirm the mapping is 1:1 (one source object → one target object, same columns and grain). If I describe restructuring (split/merge tables, new grain, column renames, medallion re-layering), don't turn it into a rule: record it in a separate "modernization backlog" list.
4. Procedures: SQL SECURITY DEFINER or INVOKER, and why.
5. Tables: managed vs external; for the schemas with liquid clustering (block 2),
   CLUSTER BY AUTO vs explicit keys; comment/property standards.
6. Customer-specific constructs: custom types, in-house functions (and their Databricks replacements), deprecated objects to drop, environment literals (server names, paths) to remove or parameterize.
7. Review policy: which known differences are accepted and converted silently; which must always be flagged; the flag marker text (default: -- MIGRATION-REVIEW:).
8. Out of scope: constructs to stub and flag instead of rewriting
   (e.g. linked servers, dynamic SQL).

Do NOT ask about standard dialect translation (common types/functions/syntax) — the built-in converter handles that. At the end, show a summary table of all answers, the modernization backlog, and open questions.
```

---

## P2 — Generate the skill
```
Using my interview answers, create /Users/<me>/.assistant/skills/<skill-name>/SKILL.md
(a personal skill while we iterate; we'll promote it to the workspace later).

Requirements:
- Frontmatter with `name` and a `description` that states the scope
  "<SOURCE_DIALECT> to Databricks SQL, SQL target only — not for Notebook/PySpark targets".
- Sections in this order:
  When to use this skill · Scope & precedence (applied on top of the built-in migration skill; this skill wins on conflict; rules are cumulative)
  A. Mapping & naming
  B. Object conventions
  C. Customer-specific constructs
  D. Review policy (D.1 convert silently / D.2 always flag)
  E. Out of scope — stub and flag
  F. Self-check table
  Changelog.
- Every rule is short, testable in the output, and has a before/after SQL example.
- Section A is driven by ONE mapping table, one row per source schema:
  Source database.schema | Target catalog | Target schema | Object name rule | Liquid clustering. Add the reference policy and explicit renames as separate sub-rules, each with an example.
- Add a line: "If the output violates a rule in section A, the conversion is wrong — fix it."
- No secrets, hostnames, or personal data.
- Version 0.1.0, changelog entry "Initial rules".
- Leave open questions out of the rules and list them back to me.
Show me the file content before saving, and save only after I confirm.
```

---

## P3–P4 — Converter feedback and action items
Load a whole logical unit (pipeline, project, or (sub)domain) into the Genie Migrate project and start the conversion with "Convert selected". When it finishes, send:

```
Review all notes, blockers, and to-dos in files with the "action items" and "converted with notes" statuses in the current migration project. Find recurring patterns and create a report with conversion guidance, including custom-skill recommendations.

Then turn the report into a numbered action list. Classify each finding as exactly one of:
- ADD RULE / ADJUST RULE: a project decision or a repeated correction → write the
  rule text plus a before/after example, and name the section it goes in;
- ACCEPT: an accepted behavioral difference → add to D.1 (convert silently);
- FLAG: needs a human every time → add to D.2;
- OUT OF SCOPE / SOURCE FIX: not a skill problem (bad source, architecture decision).

Rules:
- Only propose ADD/ADJUST for issues seen more than once, or for project decisions.
- Don't add rules for standard dialect translation unless the converter got it wrong in this run.
- Prefer editing an existing rule over adding a new one; flag any rule that conflicts with another.

Show the action list and the <skill-name> SKILL.md diff. After I approve, update the skill,
bump the minor version, and add a changelog row with the trigger
("Iteration <n>: <finding>").
```

### Loop gate: repeat P3 → P4 until the exit criteria are met
**Exit criteria, on a logical unit that wasn't used to write the rules:**

1. no A/B rule violations;
2. no new ADD/ADJUST action items;
3. every file converted with notes, with action items, or failed is explained by a D.2 or E item.

Then promote the skill and scale up.

---

## P4b — Promote to the workspace
```
<skill-name> meets the exit criteria. Copy /Users/<me>/.assistant/skills/<skill-name>/
to Workspace/.assistant/skills/<skill-name>/ unchanged, then delete my personal copy.
Before copying, check that Workspace/.assistant/skills/ has no skill with an overlapping scope, and that the description limits the skill to this project and to SQL target conversions. Show me the result and the final list of migration skills.
```

Then convert the rest of the project, one logical unit at a time. Converting from a personal skill at scale means teammates get different output, so don't skip this step.

---

## P5 — Maintain
```
Review <skill-name>: list rules that never triggered in the last <N> runs, rules that duplicate standard converter behavior, and rules that conflict.
Propose removals or merges as a diff with a changelog row. Don't save until I confirm.
```

Also keep a copy of the skill in your Git repo and treat changes like code (review + version).

---

## One-shot variant: P0–P2 in one prompt (experienced users)
```
Create a custom Genie Migrate skill for my project. Work in three steps and wait for my confirmation before saving.

1. Inventory: list the migration skills in Workspace/.assistant/skills/ and /Users/<me>/.assistant/skills/. Tell me which could also load for a <SOURCE_DIALECT> → Databricks SQL conversion and conflict with this skill. Don't change anything.

2. Draft /Users/<me>/.assistant/skills/<skill-name>/SKILL.md (a personal skill while we iterate; we'll promote it to the workspace later) from these project rules. Never assume a value: anything blank or marked "not sure" becomes an open question, not a rule.
Scope: <SOURCE_DIALECT> → Databricks SQL (SQL target only; not for Notebook/PySpark). Object types: <tables, views, procedures, ...>
A. Source → target mapping (one row per source schema):
   <src db.schema> → <catalog>.<schema>; name rule <prefix x | suffix x | none | rename list>; liquid clustering <yes | no>
   <src db.schema> → ...
   default (no schema) → <catalog>.<schema>
   References to other in-scope objects: <new target names | original names>
   Explicit renames: <src → tgt, ...>
B. Procedures: SQL SECURITY <DEFINER | INVOKER>, because <reason>
   Tables: <managed | external>; CLUSTER BY <AUTO | explicit keys>; comment/property standards: <...>
C. Custom types: <src → tgt, ...>; in-house functions: <src → Databricks replacement, ...>
   Deprecated objects to drop: <list>; environment literals to remove or parameterize: <list>
D. Convert silently: <list>; always flag with "-- MIGRATION-REVIEW:": <list>
E. Stub and flag: <list, e.g. linked servers, dynamic SQL>

Requirements:
- Frontmatter: name, and a description that states the scope and when NOT to load the skill.
- Sections in this order: When to use · Scope & precedence (applied on top of the built-in migration skill; this skill wins on conflict; rules are cumulative) · A. Mapping & naming (one mapping table, one row per source schema) · B. Object conventions · C. Customer-specific constructs · D. Review policy (D.1 convert silently / D.2 always flag) · E. Out of scope · F. Self-check table · Changelog (v0.1.0, "Initial rules").
- Every rule is short, testable in the output, and has a before/after SQL example. Add: "If the output violates a rule in section A, the conversion is wrong — fix it."
- Check the mapping for name collisions and confirm it is 1:1. Put any restructuring (split/merge tables, new grain, column renames, medallion re-layering) on a separate modernization backlog, not in the rules.
- Don't restate standard dialect translation. No secrets, hostnames, or personal data.

3. Show me the file, the open questions, and the modernization backlog. Save only after I confirm.
```

After you save the skill, convert a logical unit and continue with P3–P4, P4b, and P5.

---

## Variant: SQL → Notebook (PySpark) target

The prompts above build a **SQL → Databricks SQL** skill. For a notebook target,
build a **separate** skill with the same P0–P5 flow and these changes:

- **Everywhere:** replace the target `Databricks SQL (SQL target only)` with
  `Databricks notebooks (PySpark target only)`, "not for Notebook/PySpark targets" with
  "not for Databricks SQL targets", and the flag marker with `# MIGRATION-REVIEW:`.
- **P1:** drop block 4 (`SQL SECURITY`) and replace block 5 with this block:

```
5. Notebook conventions:
   - Procedure → notebook naming (same name rule as the tables?), shared helper module path.
   - Parameters: widgets and/or job parameters; defaults and types.
   - Style: DataFrame API vs spark.sql — the one rule the team wants.
   - Writes: overwrite vs MERGE policy (every write must be rerun-safe), how to create
     target tables, liquid clustering per mapping row.
   - Control flow: how cursors, WHILE loops, and temp tables are rewritten; is any
     collect() / toPandas() allowed?
   - Errors and logging: TRY/CATCH and PRINT handling.
   - Compute (serverless or classic) and how notebooks map to Lakeflow Jobs tasks.
```

- **P2:** name section B "Notebook conventions" (procedure → notebook, parameters,
  style, layout, rerun-safe writes, control flow, errors, code style, compute &
  orchestration) and add the matching checks to F. This is the `[Notebook target]`
  variant (section B-NB) of `SKILL-template.md`. Before/after examples are
  <SOURCE_DIALECT> → PySpark cells.
- **P3:** also check that converted notebooks rerun cleanly (no duplicate rows, no
  schema drift) and run with non-default parameter values.

See `example-tsql-to-pyspark.SKILL.md` for a filled-in result, and
`example-tsql-to-dbsql.SKILL.md` for the SQL-target skill of the same estate.
