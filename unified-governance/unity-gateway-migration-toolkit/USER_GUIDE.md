# Unity Gateway Migration Toolkit: User Guide

Version 0.11.0 (prototype)

> Prototype from Databricks Shared Technical Services, provided as is. Planning and scans only read. Writes happen only when you start them. Review every result before you act on it.

## Contents

- [Start here](#start-here)
- [1. Install](#1-install)
  - [Before you start](#before-you-start)
  - [Install the toolkit](#install-the-toolkit)
  - [Update and upgrade](#update-and-upgrade)
  - [Upgrade notes: 0.10.3 to 0.11.0](#upgrade-notes-0103-to-0110)
  - [Upgrade notes: 0.10.2 to 0.10.3](#upgrade-notes-0102-to-0103)
  - [Upgrade notes: 0.10.1 to 0.10.2](#upgrade-notes-0101-to-0102)
  - [Upgrade notes: 0.10.0 to 0.10.1](#upgrade-notes-0100-to-0101)
  - [Upgrade notes: 0.9.0 to 0.10.0](#upgrade-notes-090-to-0100)
  - [Other install methods](#other-install-methods)
- [2. First run](#2-first-run)
- [3. Migrate](#3-migrate)
  - [Pick your wave](#pick-your-wave)
  - [Scan the workspace](#scan-the-workspace)
  - [Read readiness](#read-readiness)
  - [Fix the callers](#fix-the-callers)
  - [Create services for external and PT endpoints](#create-services-for-external-and-pt-endpoints)
- [4. Verify and cut over](#4-verify-and-cut-over)
  - [Step 1: Check legacy traffic](#step-1-check-legacy-traffic)
  - [Step 2: Turn on usage tracking](#step-2-turn-on-usage-tracking)
  - [Step 3: Pause one legacy endpoint](#step-3-pause-one-legacy-endpoint)
  - [Step 4: Test call](#step-4-test-call)
  - [Step 5: Check Unity Gateway traffic](#step-5-check-unity-gateway-traffic)
- [5. Enforce](#5-enforce)
- [6. Uninstall and cleanup](#6-uninstall-and-cleanup)
- [7. Command line and bundle](#7-command-line-and-bundle)
- [8. Reference](#8-reference)
  - [Deadline override](#deadline-override)
  - [Installer settings](#installer-settings)
  - [Blockers and warnings](#blockers-and-warnings)
  - [Caller types](#caller-types)
  - [Typed confirmation words](#typed-confirmation-words)
  - [Result actions](#result-actions)
  - [Run statuses](#run-statuses)
  - [Report files](#report-files)
  - [Workspace-bound v2 endpoints](#workspace-bound-v2-endpoints)
  - [Progress and exports](#progress-and-exports)
  - [Runbook mapping](#runbook-mapping)
  - [Safety and data handling](#safety-and-data-handling)
- [9. Troubleshooting](#9-troubleshooting)
- [10. Limitations](#10-limitations)
- [11. FAQ](#11-faq)

---

## Start here

The toolkit moves your workspace off legacy model serving endpoints. It finds every legacy endpoint, its traffic, its callers and the code that calls it, and proposes each code change. It never edits code. It creates Unity Gateway services for external model and Provisioned Throughput (PT) endpoints, checks traffic, pauses and resumes endpoints, sends test calls, and tells you when a workspace can turn on Enforce Unity Gateway.

It runs inside your workspace: an installer notebook, a Databricks app and three Lakeflow jobs. **Who it's for:** customer workspace and account admins, and Databricks field engineers, who must finish before the deadline.

### The deadline

**Every legacy endpoint stops accepting requests on March 30, 2027.** That covers v1 serving endpoints and v2 workspace-bound endpoints: pay-per-token (`databricks-*`), embedding, PT and external model endpoints. The date is confirmed as of November 1, 2026.

- Custom model and feature serving endpoints aren't affected. Government cloud workspaces can have different dates: ask your account team.
- The date sets the countdown and wording in the app and reports. It doesn't change any readiness result.
- Overriding the date changes only the toolkit's countdown and job parameters. It doesn't change when the platform stops the endpoints.

To change the date the toolkit counts down to, see [Deadline override](#deadline-override).

### The five steps

1. **Install** (about 5 minutes). See [Install the toolkit](#install-the-toolkit).
2. **Scan and read readiness.** See [Scan the workspace](#scan-the-workspace) and [Read readiness](#read-readiness).
3. **Move the callers and create services.** Owners apply code fixes. You create services for external and PT endpoints, dry run first. See [Fix the callers](#fix-the-callers).
4. **Verify and cut over.** Check traffic, pause one endpoint at a time, and send test calls. See [section 4](#4-verify-and-cut-over).
5. **Enforce, then clean up.** Enforce when the checklist passes. Uninstall when you no longer need the toolkit. See [section 5](#5-enforce) and [section 6](#6-uninstall-and-cleanup).

### What it changes

- Planning and scans only read. Scans store results, including matched code lines, in the results schema.
- Apply creates services and grants, only when you execute. Rollback deletes what one apply run created.
- Cut-over steps change a legacy endpoint only when you run them: tracking, pause (rate limit 0), resume, and billable test calls.
- It never edits code, deletes a legacy endpoint or turns on Enforce. Every execute needs a dry run of the same selection, from the last 24 hours, and a typed word. Each dry run allows one execute: after an execute, run a new dry run. The jobs check this too, so starting a job directly doesn't skip the dry run. Run times are written and compared in UTC, whatever the job's or warehouse's time zone.
- Run details and exports are visible to the person who started the run, operators and workspace admins. Run lists and the Overview are open to every app user.

### Terms used here

A **legacy endpoint** is a v1 serving endpoint (`/serving-endpoints/<name>/invocations`) or a workspace-bound v2 AI Gateway endpoint ([details](#workspace-bound-v2-endpoints)). A **model service** is the Unity Gateway service callers use, named `catalog.schema.name`. A **provider service** holds an external provider's credentials.

---

## 1. Install

### Before you start

The short version, with what the install creates, is in [INSTALL.md](INSTALL.md).

| Task | What you need |
|---|---|
| Install | Permission to create Databricks Apps and jobs (usually a workspace admin), `USE CATALOG` and `CREATE SCHEMA` on the catalog you pick (the toolkit creates its results schema and the schema for new model services there), and `CAN USE` on a SQL warehouse |
| Traffic and account view | `SELECT` on `system.serving.endpoint_usage`, `system.serving.served_entities`, `system.ai_gateway.usage` and `system.access.workspaces_latest`. By default only account admins can query them |
| Scan | Read access to the endpoints and to the folders, jobs, queries, dashboards, apps and pipelines you scan |
| Apply | `USE CATALOG`, `USE SCHEMA` and `CREATE SERVICE` on the schema for new model services (the installer creates it and grants this to the jobs' service principal when it can), `MANAGE` or ownership to grant, and read access to each secret in the map |
| Cut over | Operators start runs. The job identity needs `EXECUTE` on each service it tests, plus `USE CATALOG` and `USE SCHEMA`. Pause and tracking changes need permission to update the endpoint |

**Identity.** For one workspace, a workspace admin is enough. For an account, use one service principal with account admin (for system tables), assigned to each workspace you deep-scan, with `DATABRICKS_CLIENT_ID` and `DATABRICKS_CLIENT_SECRET` set. Scan only workspaces you are authorized to review.

### Install the toolkit

The installer notebook is the only file you import. It creates everything inside the workspace in about 5 minutes.

1. Download `unity-gateway-migration-toolkit.zip` from the [release page](https://github.com/databricks-solutions/technical-services-solutions/releases/tag/unity-gateway-migration-toolkit-latest) and unzip it. In the workspace, go to your home folder, choose **Import**, and import `INSTALL_unity_gateway_migration_toolkit_0_11_0.py` from the zip's top folder.
2. Open the notebook and click **Run all**. The first run previews the checklist and plan without changes. The preview output is under the **Checklist and plan** heading, further down; the small cell after it says `Notebook exited`. Review it, then set `preview=False` in `install(...)` and click **Run all** again to install. The usual defaults are `catalog=None`, `warehouse=None` and `target_schema=None`; the last creates `<catalog>.ug_migrated`. Use a named argument to override one.

**The two schemas.** The toolkit keeps its results in `<catalog>.ug_migration`, and Apply creates model services in `<catalog>.ug_migrated`. Callers address a service by its full name (`<catalog>.ug_migrated.<service>`), so the second schema's name ends up in your code: pick it before your first Apply. To use a schema you already have, set `target_schema="catalog.schema"`. To create it yourself, set `create_target=False`; the SQL is printed. If the installer can't create it, the install still finishes: scans work, and Apply shows the SQL and waits until the schema exists.

**One checklist first.** Preview checks Apps, the catalog and schemas, the warehouse, the run-as service principal, other installs, the install folder, running jobs and the version, and prints `OK`, `FIX` and `NOTE`. Preview never starts a warehouse, creates a schema, or runs the four system-table checks when the warehouse is stopped: it says those checks run after confirmation. Each FIX item has the exact `GRANT` or the screen to open. The plan lists what the install creates or updates.

**At the end** it prints the app link (**Compute > Apps > ug-migration-toolkit**), the job links and whether the first snapshot started, the schema for new model services, that the weekly snapshot is paused, and whether Unity Catalog secret mapping is on.

**Optional settings.** `help(install)` lists the advanced keyword arguments: app name, operators, the jobs' service principal, central mode, secret mapping and more ([Installer settings](#installer-settings)). Most installs leave them `None`, which keeps the current setting or documented default.

**Who the jobs run as.** You, unless you set `run_as` to a service principal's name or application ID (a name is looked up in this workspace and must match one service principal). Then all three jobs run as that service principal. You need its **Service principal: User** role (Settings > Identity and access > Service principals > the service principal > Permissions; creating the service principal only gives you Manager, and workspace admin isn't enough: the installer checks this before it changes anything). It needs the **Workspace access** entitlement (directly or through a group; the checklist adds a NOTE when it can't find it, because without it the first snapshot fails with "does not have access to Databricks Workspace"), and the system table, results schema and target schema access in [Before you start](#before-you-start). The installer gives it CAN MANAGE on the install folder, and `USE CATALOG`, `USE SCHEMA` and `CREATE SERVICE` on the schema for new model services (if you can't grant them, it prints the statements). Only the people in `operators` can start jobs from the app (default: you).

**The first snapshot is account-wide.** It reads account-wide system tables, so it covers every workspace in the account, not only this one. The installer says so before it starts the snapshot.

### Central mode (optional): one install for many workspaces

By default each workspace has its own install. In central mode, one install (the hub) also works on other workspaces in the account: it scans them (inventory, code, readiness, legacy traffic) and makes changes there (apply, rollback, pause, resume, usage tracking, test calls, guardrail checks). Pick the workspace in the header; Apply uses that workspace's scans and creates the services there, and every change runs there, signed in as the service principal. Every confirm dialog names the workspace, and the run lists show it. A rollback or a resume always acts on the workspace of the run it undoes. One run at a time across all workspaces.

To turn it on, run the installer with:

1. `run_as` set to the service principal's name or application ID (you need its Service principal: User role, see [Who the jobs run as](#1-install)).
2. `central_workspaces` set to the workspace IDs to manage, as a list or comma-separated string.
3. `central_secret` set to the `scope/key` of a Databricks secret that holds a **Databricks OAuth secret** of that service principal, not an Entra ID (Azure) client secret. Generate it in Settings > Identity and access > Service principals > the service principal > **Secrets**, then store it and let the service principal read the scope:

   ```
   databricks secrets create-scope ugmig
   databricks secrets put-secret ugmig sp_secret
   databricks secrets put-acl ugmig <application ID> READ
   ```

   The checklist checks that the scope and key exist and that the service principal can read them.

**Network policies (required).** The toolkit's jobs run on serverless compute. Databricks lets serverless compute in one workspace call another workspace only when cross-workspace network policies allow it on both sides. An account admin:

1. Enables the **Cross Workspace Network Policy** preview for the account (account console, **Previews**).
2. **Ingress, on each managed workspace:** in Security > Networking > Context-based ingress & egress, on the policy attached to that workspace, clears **Compatibility mode** on the **Ingress** tab, selects **Restrict access to specific source workspaces** and allows the hub's workspace ID. "Allow access from all public IPs" and "all private endpoints" don't cover cross-workspace traffic. A policy named default-policy applies to every workspace without its own policy, so a dedicated policy for the managed workspace is safer than editing it.
3. **Egress, on the hub:** nothing to do when its policy allows access to all destinations. When egress is restricted, adds each managed workspace under **Allowed Databricks workspace destinations**.

Changes aren't instant: give them a few minutes before you scan again. In the egress policy's dry run mode, violations are logged but not blocked. Without them, scans and changes in the other workspaces fail with "Cert validation failed. Workspace comparison, snp system trusted, and snp trusted workload checks did not pass" (the job explains this). It isn't a credentials problem. See [cross-workspace access](https://learn.microsoft.com/en-us/azure/databricks/security/network/front-end/cross-workspace-access) (Beta). If you can't change the policies:

- **Install the toolkit in each workspace** instead of using central mode, or
- **Run the scan and apply jobs on classic compute**, which these policies don't govern. In Jobs, open **[app] Unity Gateway migration workspace scan** and **[app] Unity Gateway migration apply**, and change each task's compute from serverless to a job cluster (Standard access mode, Databricks Runtime 15.4 LTS or later, one small node). The cluster needs network access to the other workspaces. Running the installer again puts the jobs back on serverless, so redo it after each update.

Then add the service principal to each listed workspace as a workspace admin (an account admin can do it from the account console, or each workspace's admin by application ID). In each workspace it needs what the jobs need there: workspace admin (scan, pause, resume, tracking), `USE CATALOG`, `USE SCHEMA` and `CREATE SERVICE` on the target schema, `EXECUTE` on the services it tests, and READ on the secret scopes when it creates Unity Catalog secrets from workspace secrets (it reads that workspace's scopes).

Workspaces on the same metastore share Unity Catalog names: give each workspace its own target schema (for example `ai_gateway.migrated_<workspace>`) to avoid collisions.

- The scan job signs in to each workspace as that service principal. The app never sees the secret.
- The workspace URL comes from `system.access.workspaces_latest`, never from the app, and the job checks it answers as the expected workspace.
- A **Workspace** picker appears in the app header. Scans, Apply and Verify & cut over follow it.
- Scans of another workspace don't include Unity Catalog function and view definitions (they're per metastore), so their status can't go above `READY_WITH_WARNINGS`. Traffic comes from the account-wide system tables; a workspace in another region than the hub may show none.
- **Security:** this service principal can read every listed workspace. Keep the list short, give it only the access the scan needs, and rotate its secret like any credential.

### Update and upgrade

Import the newer installer and use the same `install(...)` call. Preview the update, then set `preview=False` to apply it. `None` reuses every current setting: catalog and schemas, install folder, warehouse, operators, the jobs' service principal, the schema for new model services, secret mapping, deadline and central mode. An install from 0.10 or earlier didn't record its operators, so its first update asks for them once (set `operators`, then Run all again). Results history is kept, and the weekly snapshot keeps its paused or unpaused state. A downgrade is refused unless `allow_downgrade=True`.

- **From 0.8.0** (app `unity-gateway-migration`): the default name is now `ug-migration-toolkit`. When it's the only install in the workspace, the installer updates it in place with no arguments (or set `app_name="unity-gateway-migration"`). To move to the new name, uninstall first (an app can't be renamed), then install.
- **From 0.7.0** (app `ug-migration`): the same two choices apply.
- **Bundle:** the app is now `ug-migration-bundle`. Run `databricks bundle plan` first. It creates a new app, so delete the old one by hand.
- **Since 0.7.0:** grants are off by default, Execute needs a matching dry run, and scans older than 14 days and endpoints with legacy guardrails need confirmation or an acknowledgement. Account wave 0 is now `0: no legacy traffic`.

#### Upgrade notes: 0.10.3 to 0.11.0

The install is simpler. The results tables, jobs and app don't change shape; run the new installer to update.

- **Python settings.** `install(...)` replaces the install widget panel. `help(install)` documents advanced keyword arguments. Notebook jobs keep the parameter names of 0.10 (`results_catalog`, `run_as`, ...) and also take the new numbered names (see [Installer settings](#installer-settings)), and jobs execute with `preview=False` so automation doesn't stop at preview.
- **The first interactive Run all previews.** It shows the checklist and plan under **Checklist and plan** (the next cell says `Notebook exited`), without starting a warehouse, creating a schema, deploying files, granting access, or starting the snapshot. Set `preview=False` after review.
- **Central mode setup.** `run_as` also takes the service principal's name. The checklist checks `central_secret` (scope, key, and the service principal's READ), says it must be a Databricks OAuth secret, and reminds you of the cross-workspace network policies. A scan or change that Databricks refuses for cross-workspace network policy, or for a secret that isn't a Databricks OAuth secret, now says so and how to fix it.
- **Uninstall is its own notebook,** `UNINSTALL_unity_gateway_migration_toolkit_0_11_0.py`, with `preview` as its default. The install notebook has no uninstall options any more.
- **The schema for new model services is created for you,** as `<catalog>.ug_migrated` in the catalog you pick, unless you set `target_schema` to another one. The scan form and Apply prefill it from the install. **Existing installs keep their target** (until now always `ai_gateway.migrated`), with one exception: if the `ai_gateway` catalog doesn't exist and no apply run of this install created services there, no service can be in it, so the update uses `<catalog>.ug_migrated` instead and says so. Otherwise an update never moves the target: if the schema no longer exists, it creates it again in the same place (unless `create_target=False`). Set `target_schema` to use another one.
- **Updates keep every setting.** `None` now keeps the warehouse, operators, run-as service principal, secret mapping, deadline and central mode the install already uses. Before, blank widgets reset them (for example, the jobs went back to running as you). **Operators, once:** 0.10 didn't record them and Databricks doesn't return them, so the first update to 0.11.0 stops with a FIX that asks for `operators`. Later updates keep them.
- **One checklist** before anything changes, then the list of what the install creates or updates.
- **Remove apply logs deletes only the toolkit's logs.** Up to 0.10.4, uninstall with remove logs = yes deleted every `.jsonl` file in `apply_logs`. Now it deletes only `<apply_id>.jsonl` files and the marker. Where it prints rollback commands, it also names the runs that have no apply log, which it can't print a command for.
- **Read access to the results for everyone who uses the app.** Whoever the jobs run as owns the results tables they create, and owning the catalog or schema doesn't give read access to tables someone else owns, so the app (which reads as the signed-in user) could fail with "does not have SELECT on Table ...". The installer now grants `USE CATALOG` on the results catalog and `USE SCHEMA, SELECT` on the results schema to you and the operators, except the identity the jobs run as (it owns the tables). With `run_as` set, that is you and every operator; without it, the jobs run as you, so the other operators. When a service principal runs the installer, only the operators. Each operator must be a user email or a service principal application ID. If a grant fails (you don't own the catalog or schema), it prints the statement for an admin. Removing an operator later doesn't revoke the grant.
- **Access to the services Apply creates, for the same reason.** The service principal also owns the model services and provider services the apply job creates, so the person who ran Apply couldn't list or call them. Apply now grants `EXECUTE` on each model service it creates, or finds in place with the same configuration (including one another person's run created), to the person who asked for the run, when the job runs as someone else (always in central mode, where Apply acts as the service principal in the other workspace). Only `EXECUTE`, only those services, and only to a user or a service principal, never a group. No grant is made when the configuration check fails, or when the job can't tell which identity it runs as (the results say so). The dry run lists it as `would_grant` (or `already_granted`), the results show it like other grants, and a rollback that deletes the service takes the grant with it. A rollback that keeps the service because another run still uses it keeps the grant too, and still counts as done. If the grant fails, the service stays and the row says `needs_attention`. Calling the service also needs `USE CATALOG` and `USE SCHEMA` on its catalog and schema, which you usually have on a target schema you chose.

#### Upgrade notes: 0.10.2 to 0.10.3

Scan again. The results tables don't change. The apply job gains a `rollback_dry_run` mode, and a rollback now needs one first; the installer or bundle updates the job.

- **Short endpoint names.** An endpoint with a short or common name (`llm`, `chat`, `test`, or under 6 characters) is now found inside a `serving_endpoints.query(...)` or MLflow `predict(...)` call. Before, such a call was missed, and an endpoint with no traffic could be listed as one to close.
- **Rollback has a dry run in the app, and deletes only what it listed.** **Roll back: dry run** lists what would be deleted; the rollback itself follows it and deletes only those objects (the app, the job and uninstall; the command-line rollback keeps its own dry run, without `--execute`, and reads the workspace when it runs). Anything else, even something that became deletable since the dry run (another run was rolled back in between, or `force` is on), is kept and the result says "not in the rollback dry run". A rollback started without a matching rollback dry run is refused by the app and by the job, and both runs need `requested_by`. **Uninstall** with "roll back services" runs the rollback dry run first, then the rollback.
- **Uninstall fixes.** A run that kept only objects another run uses (a shared provider or secret) now counts as rolled back, the same as in the app; before, the uninstall counted only fully successful rollbacks and stopped on such a run for good ("no progress"). Running uninstall again after it stopped the app no longer fails on the already-stopped app; an app that is still starting makes it stop with a message before anything changes.
- **Supervisor Agents that depend on AI Search block Enforce.** A Supervisor with a `vector_search_index` tool, a `serving_endpoint` tool that is a Knowledge Assistant's endpoint, or a `supervisor_agent` tool pointing at a Supervisor that depends on AI Search (nested ones are followed) is an `agent_bricks_vector_search` blocker, like one with a `knowledge_assistant` tool. The scan reads the tools' raw JSON, because the SDK's typed tool drops the specs of those tool types.
- **Call context for short names.** A short or common name now counts inside the arguments of an open `serving_endpoints.query(...)` or `serving_endpoints_data_plane.query(...)` call (also through an alias such as `se = w.serving_endpoints` or `se = WorkspaceClient().serving_endpoints`) or of a `predict(...)` call in a file that mentions `get_deploy_client`. Parentheses inside strings and comments don't end the call, and a call can be 4,000 characters long. Scanning a large file with thousands of such names takes well under a second.
- **Knowledge Assistants block Enforce.** Every Knowledge Assistant is now an `agent_bricks_vector_search` blocker, not only one with an AI Search index source: a files or volume source syncs into the assistant's own AI Search index, and Agent Bricks agents that depend on AI Search don't work with Enforce on. So is every Supervisor Agent with a Knowledge Assistant tool. 0.10.2 gave a files-source assistant only a warning.
- **Volumes and DBFS.** Readiness now says that files in Unity Catalog volumes and DBFS aren't searched (a note, `volumes_dbfs`).

#### Upgrade notes: 0.10.1 to 0.10.2

Scan again. Tables and jobs don't change.

- **Agent endpoints** aren't retired, so they are now out of scope (no change for their callers) with an `agent_endpoint` warning about the LLM calls inside them, instead of an `agent` blocker. `dormant_agent_endpoint` is folded into it. Knowledge Assistant and Supervisor Agent endpoints get `agent_bricks_endpoint`, which points to Genie Agents.
- **AI Search** advice says what's known: no date for Unity Gateway embedding services, an index has to be recreated to change its embedding endpoint, and an index on a `databricks-*` embedding stops at the deadline even with Enforce off.
- **Agent traffic.** Agent endpoints can't turn on usage tracking, so their findings say traffic unknown instead of "no requests".
- **Agent model code.** Calls inside `ResponsesAgent`, `ChatAgent` and `ChatModel` classes (the classes `agents.deploy` serves) now get the same model-code note as `PythonModel` classes: they run inside the agent's endpoint, so re-log it with explicit credentials.
- **The toolkit's own app** (source folder and its service principal's deployment copies) is no longer scanned. An app counts as the toolkit's only when its description starts with "Unity Gateway Migration Toolkit" *and* its source is bound to it: the install marker next to `files/app` names the app (installer), or the source is the toolkit's bundle root (`.bundle/unity-gateway-migration-toolkit/...` with its `databricks.yml`). Skipping it is a note, not a coverage gap, and the note names each skipped app and folder. A folder that holds toolkit files but isn't used by such an app is still skipped, as a coverage gap that names the folder: check it by hand.
- **Apply** now creates a model service for an external model endpoint that forwards to a `databricks-*` endpoint: a pay-per-token destination on the same model, keeping the rate limits and inference table. No provider service is needed. It does so only when the `system.ai` UC model is confirmed in the `system.ai` model list; otherwise the plan is manual (`unconfirmed_model`).
- **Agents' inner calls block.** `custom_endpoint_inner_call` (requests from a `System Service Principal`) is now a blocker when the endpoint is one Enforce stops (`databricks-*`, or an external model that forwards to one). An agent's model code is often a logged model the code scan can't read, so its traffic is what shows the break.

#### Upgrade notes: 0.10.0 to 0.10.1

Scan again: 0.10.1 finds more calls and fewer false ones. Tables and jobs don't change.

- **Calls with a variable endpoint name.** `get_open_ai_client()`, `serving_endpoints.query(name=<variable>)`, the MLflow deployments client, `ChatDatabricks(endpoint=<variable>)` and `endpoints:/{...}` URIs are now `unresolved_endpoint_call` blockers. These clients are bound to `/serving-endpoints`, so changing only the name gives a 404.
- **Calls to custom model endpoints** are now `custom_endpoint_call` (no change) instead of a move, and are no longer warnings. A `serving_endpoints.query` call with a variable name and tabular input (`dataframe_records`, `dataframe_split`, `instances` or `inputs`) is a `tabular_endpoint_call` warning: usually a custom model, but the scan can't name it.
- **External models that forward to a `databricks-*` endpoint** (provider `databricks-model-serving`) are now an `external_model_on_ppt` blocker: Enforce stops the endpoint they forward to.
- **Custom agents.** Calls inside MLflow model code (a `PythonModel` class) name the custom endpoint that serves the model and say how to re-log it. `System Service Principal` callers of a pay-per-token endpoint get a `custom_endpoint_inner_call` warning. Usage tracking can now be turned on for custom model endpoints (never paused), only for endpoints the scan lists as trackable.
- **Enforce status.** READINESS.md and `readiness.json` (`enforce`) show whether Enforce Unity Gateway is on.
- **Fewer warnings.** Pay-per-token endpoints with no traffic and no known callers are one `confirm_infrequent_callers` warning instead of one each.

#### Upgrade notes: 0.9.0 to 0.10.0

- **Deadline and waves.** One date now applies to every legacy endpoint, and the separate v2 date is gone. `v2 first` is now `v2 traffic`, with no urgency of its own.
- **Caller split.** Snapshot tables gain `customer_requests`, `platform_requests` and `coding_agent_requests`. Blocking counts use customer-owned requests only.
- **Findings and scans.** New blocker and warning types are listed in [Blockers and warnings](#blockers-and-warnings). Scan again, because 0.9.0 scans don't have workspace-bound v2 endpoints.
- **Verify and cut over** is a new tab. Rollback in Apply refuses a pause run: use **Resume**.
- **Jobs and tables.** The apply job gets `operation`, `api_type`, `prompt` and `services`. The snapshot and scan jobs get `deadline`. `ug_migration_applies` gains `operation`, `services` and `api_type`; a blank `operation` means apply.

### Other install methods

- **Local (laptop or CI).** Run `pip install "databricks-sdk>=0.158.0" requests`, then `python ug_migration_planner.py --help`. You need Python 3.10 or later, a CLI profile and a SQL warehouse.
- **Notebooks.** Upload `ug_migration_*.py` and `notebook/` to a workspace folder, keeping the layout.
- **Bundle.** See [Bundle](#bundle).

Use one install method per workspace. For a second install side by side, set `app_name` and `second_install=True`. A second install shows a **Second install: <app name>** badge in the app header, so it's hard to confuse with the main one.

---

## 2. First run

![Overview before the first snapshot, with three steps: refresh, scan, then dry run and apply](docs/screenshots/overview-first-run.png)

*The Overview before the first snapshot finishes. It lists the three steps in order.*

1. **Wait for the first snapshot.** The Overview fills in within a few minutes. If it didn't start, click **Refresh snapshot** (operators only).
2. **Check the schema for new model services.** The installer creates it (`<catalog>.ug_migrated` by default). If its checklist has a NOTE for it, create it before your first Apply: the installer prints the exact statements for the jobs' identity, which look like this. Apply itself never creates schemas.

   ```sql
   CREATE SCHEMA IF NOT EXISTS `main`.`ug_migrated`;
   GRANT USE CATALOG ON CATALOG `main` TO `<jobs identity>`;
   GRANT USE SCHEMA, CREATE SERVICE ON SCHEMA `main`.`ug_migrated` TO `<jobs identity>`;
   ```

3. **Open Scans and click Start scan.** Continue with [Migrate](#3-migrate).

The Overview shows every workspace with legacy endpoints or Unity Gateway traffic, with its wave and readiness. It reads only complete snapshots, so a failed run never shows as zero traffic.

**Weekly snapshot.** The snapshot runs Mondays at 06:00 UTC and is **paused by default**. To run it weekly, open **Jobs > [your app name] Unity Gateway migration snapshot** and unpause its schedule. A bundle redeploy pauses it again.

**Give others access.** Users read results as themselves, so they need `USE CATALOG` on the results catalog, `USE SCHEMA` and `SELECT` on the results schema, and **CAN USE** on the app and the warehouse. Keep the results schema to the migration team, because scans store matched code lines.

---

## 3. Migrate

Move callers in this order: coding agents and simple SDK callers first, then apps, then `ai_query` jobs, then AI Search and agents last.

### Pick your wave

On a multi-workspace account, start on the Overview. Each workspace gets one wave, and the first matching rule wins.

![Account overview with headline counts, the deadline countdown, a trend chart and workspaces by wave](docs/screenshots/overview.png)

*The account overview: headline counts, legacy tokens, v2 calls already failing, days to the deadline, the legacy and Unity Gateway trend, and waves.*

| Wave | Rule | Next step |
|---|---|---|
| `not running` | Status isn't RUNNING. Not counted | None |
| `no endpoint data` | Running, with no endpoint, usage or AI Gateway rows | Scan the workspace |
| `2: high volume` | 10,000 or more legacy requests (v1 and v2) | Plan per workload with owners |
| `v2 traffic` | Any v2 requests below the high-volume line | Move these callers with the rest |
| `1: small` | 1 to 9,999 v1 requests, and no v2 requests | Migrate with owners |
| `no legacy endpoints (custom ML only)` | Only custom ML or feature serving endpoints | Scan it: notebooks can still call legacy endpoints |
| `1: cleanup` | No v1 traffic, but external, PT or other legacy endpoints exist | Confirm with owners, then retire or apply |
| `0: traffic unknown` | Live legacy endpoints with no usage rows in 365 days | Scan the workspace |
| `0: no legacy traffic` | No v1 or v2 requests in the window, and no unknown endpoints | Not ready by itself. Scan the workspace |

A wave-0 workspace shows "Ready to enforce (scan passed)" only with a passing scan (READY or READY_WITH_WARNINGS) inside the traffic window.

### Scan the workspace

![Start a scan form with traffic window, folders, target catalog and schema, and scan history](docs/screenshots/scans-new.png)

*Start a scan: set the traffic window and the target, then click Start scan.*

On **Scans**, fill in **Start a scan**:

- **Traffic window (days)**, default 30.
- **Scan folders (optional)**, which replace `/Users`, `/Shared` and `/Repos`. A narrower list makes the scan incomplete.
- **Advanced: target schema for the proposed names** (optional): the catalog and schema the scan uses to name the proposed services, prefilled with the install's schema for new model services. You choose the real target in Apply, and can change it there without a new scan.

Click **Start scan**. The app scans only its own workspace, in about 3 minutes for 3,600 notebooks and files. Code outside the workspace needs the CLI `--local-path` option. Without it, the status can't go above READY_WITH_WARNINGS.

### Read readiness

![Readiness tab of a scan, with the status banner, blockers and warnings](docs/screenshots/scan-readiness.png)

*The Readiness tab: the status, each blocker with its next step, and the warnings.*

| Status | Meaning | Next step |
|---|---|---|
| `READY` | No blockers, a complete scan, and no legacy requests in the window (30 days by default) | Confirm unused endpoints with owners, then complete the Enforce checklist |
| `READY_WITH_WARNINGS` | No blockers, but warnings remain | Review each warning, fix or accept it, then scan again |
| `BLOCKED` | Enforcing now would break the listed calls | Fix each blocker, then scan again |
| `INCOMPLETE` | Nothing blocking was found, but part of the scan didn't run or traffic couldn't be confirmed | Fix the gap under "Incomplete scan", then scan again |

- **Blockers** name the endpoint or file and the action ([Blockers and warnings](#blockers-and-warnings)).
- **Warnings** break only if the code still runs. The most common is `legacy_traffic_kept_after_enforce`: an external or PT endpoint that keeps working after Enforce but retires on the deadline.
- **Incomplete scan** usually means no `SELECT` on the system tables, or a stopped warehouse.
- **Can be stopped now.** External model endpoints with no traffic, code references or dependents are listed with a command that sets their rate limit to 0 calls a minute. READINESS.md gives the undo. PT endpoints are never listed.

Zero requests in the window isn't proof that nothing calls an endpoint, so confirm with owners.

### Fix the callers

![Code fixes tab listing proposed line changes by file, old lines in red and new lines in green](docs/screenshots/scan-code-fixes.png)

*The Code fixes tab: old lines in red, proposed lines in green, each marked review.*

**Code fixes** on Scans (or `CODE_FIXES.md`) lists each proposed change by file, with the old line (`-`), the new line (`+`) and a `# note:` caveat. Every change has confidence `review`. Test each one in your source repo, then scan again. Manual edits are listed at the end.

- **Coding agents** (Claude Code, opencode, codex and similar): move each agent to Unity Gateway with `ucode`.
- **Your code, jobs and apps:** the owners fix it. The Callers export on Scans lists who calls each endpoint.
- **Databricks-managed callers** (Genie Agents, Agent Bricks, AI Search): you can't change them. Confirm with your account team how they move.

Caveats that matter:

- `ai_query` on Unity Gateway gets usage tracking only. Rate limits, fallbacks, inference tables and service policies don't apply.
- When you change a URL, move the token from the `all-apis` scope to `ai-gateway`. An `ai-gateway` token on a legacy URL returns 403.
- Changing `/invocations` to `/chat/completions` changes the body to OpenAI format, with the model service as `model`.
- Never move a Responses client to Chat Completions. A change of API type needs application-level testing first.
- Some clients only call `/serving-endpoints`, so changing only the endpoint name gives a 404: `w.serving_endpoints.get_open_ai_client()`, `w.serving_endpoints.query`, the MLflow deployments client, and `ChatDatabricks` without `use_ai_gateway=True`. Change the client, as each finding says.
- Calls to custom model endpoints (your own ML models) need no change. They stay on `/serving-endpoints`, and Enforce doesn't affect them.
- A custom agent that calls an LLM from its model code fails on Unity Gateway with automatic authentication (a misleading `NotFound`). Re-log it with explicit credentials, or move it to a Databricks App. On a custom model endpoint, then turn on its usage tracking. Agent endpoints (`agents.deploy`, Agent Bricks) can't turn it on, so their requests aren't in the usage tables: check the agent's inference table or MLflow traces.
- **Credentials for `/ai-gateway/`:** use service principal OAuth (M2M) first, and a PAT with the `ai-gateway` scope only as a fallback. Keep either one in a secret scope and pass it as a `{{secrets/<scope>/<key>}}` reference (for example in a serving endpoint's `environment_vars`). Never paste a literal secret value.

**Workspace-bound v2 endpoints.** Keep the route and change only the model name, from the flat name to the three-part `system.ai` name in the plan (the `target` in CODE_FIXES.md):

```python
# Before: v2 workspace endpoint. Flat name on the gateway route.
client.responses.create(model="<flat-name>", input="...")

# After: same client, same route, three-part model service name.
client.responses.create(model="system.ai.<model-name>", input="...")
```

The target must support the route's API type (its `supported_api_types`). If it doesn't, the reference is `manual`. Check the change with a [test call](#step-4-test-call) before you move production traffic.

**Tell the owners.** Send each owner this note, with the placeholders filled in:

> Subject: `<endpoint>` is moving to Unity Gateway
>
> Please move your calls to `<catalog.schema.service>` (see CODE_FIXES.md, section `<asset>`). Your identity needs `EXECUTE` on it, plus `USE CATALOG` and `USE SCHEMA` on its catalog and schema. Rate limits, guardrails and inference tables don't carry over, so tell us if you depend on them. Reply when deployed so we can check traffic. The legacy endpoint retires on the [migration deadline](#the-deadline).

### Create services for external and PT endpoints

Apply creates provider services, model services and grants for **external model** and **Provisioned Throughput (PT)** endpoints, next to the legacy endpoints, which keep serving until their callers change. Apply never changes a legacy endpoint or turns on Enforce. Two steps in [Verify & cut over](#4-verify-and-cut-over) do change a legacy endpoint when you run them: turning on usage tracking, and pausing (resume restores the saved settings). `databricks-*` endpoints need nothing, because their `system.ai` services exist.

| Object | Created from | Details |
|---|---|---|
| Provider service | External model endpoints | One per provider and credential. Name `<provider>_<scope>_<key>` |
| Model service | Each external or PT endpoint | Destinations and traffic split (must total 100). Fallback becomes the ordered fallback (at most 5). A new `<prefix>_ug_payload` inference table if the legacy one was on |
| Grants | Endpoint permissions | `CAN_QUERY` becomes `EXECUTE`. `CAN_MANAGE` becomes `EXECUTE` and `MANAGE`. `CAN_VIEW` grants nothing |

- **Existing objects** are reused only if they carry the toolkit's mark and have the planned config. Otherwise they're `manual` and get no grants.
- **Supported providers:** OpenAI, Azure OpenAI (API key) and Anthropic. Others are `manual`. Custom ML models and agents are out of scope.
- **Checks before creating:** traffic totals 100; at most 10 primary and 5 fallback destinations; each rate limit translates (toolkit caps: 20 per model service, 5 group-specific). Secrets are checked without reading their values.
- **Guardrails** aren't carried over. An endpoint with them is blocked until you set service policies and acknowledge it (`--ack-guardrails`, or the app's checkbox). Rate limits on `system.ai` targets are reported, not copied.

#### Before you apply

1. **Target schema.** Choose it in the **Target schema for the new services** panel: it's prefilled from the scan (default: the install's schema for new model services, `<catalog>.ug_migrated` for installs from 0.11.0, `ai_gateway.migrated` before), and you can change it without a new scan. The proposed service names follow what you type. Create the schema first: the apply identity needs `USE CATALOG`, `USE SCHEMA` and `CREATE SERVICE` on it. A dry run for one target doesn't unlock an execute for another.
2. **Secrets.** Each new provider service needs its API key. Under **Provider API keys** choose one of:
   - **Reference Unity Catalog secrets (recommended):** name an existing Unity Catalog secret that holds each key, for example `"llm/openai": "secrets/ai_gateway.migrated.openai_key"`. It must be in an allowed secret schema (not necessarily the target schema), and the apply identity must be able to read it.
   - **Create Unity Catalog secrets from the workspace secrets:** for endpoints that keep their key in a workspace secret (`{{secrets/scope/key}}`) and have no Unity Catalog secret yet. Pick a schema from the allowed secret schemas; the app proposes a name per secret (`<schema>.<scope>_<key>`), which you can change. The apply job reads each workspace secret with its own identity and stores the value in a new Unity Catalog secret, which the provider service then references. Values are never shown or logged. The dry run checks each workspace secret can be read (`would_create_secret`); execute creates them (`created_secret`). A secret that already exists under the chosen name is reused as is (`exists`; its value can't be compared, so check it holds the right key). Rollback deletes the secrets that run created, after the services that used them. Needs `secret_schemas`, and READ on each secret scope for the job identity.
   - **Copy the workspace secret values into the provider service:** puts the key value itself into the provider service. Needs `allow_secret_read=True`. Keep it off unless you need it.

   An endpoint with a plaintext key (not a secret) is `manual`: the API hides the value, so store it as a Unity Catalog secret first.
3. **Allowed secret schemas.** The schema of each secret must be in `secret_schemas`, or apply stops before any change.
4. **Grants** are off unless you tick **Copy legacy endpoint permissions as EXECUTE / MANAGE grants**. Workspace-local `admins` and `users` are skipped and flagged.

#### Dry run

![Apply page after a dry run, with endpoints offered, services each creates, and key settings](docs/screenshots/apply-planner.png)

*Apply after a dry run: the endpoints offered, what each creates, and the secret settings.*

1. Choose a scan. A scan older than 14 days needs ticking **Apply with this older scan anyway**.
2. Check the target. If the schema is missing or you lack `CREATE SERVICE`, the page shows the SQL and disables dry run and execute.
3. Choose endpoints (only external and PT endpoints are offered) and enter provider keys, one row per workspace secret (`scope/key`).
4. Set options. An endpoint with AI Gateway guardrails blocks apply until you tick the acknowledgement. The plan note, the checkbox and the Execute dialog say what callers lose, for example: *This endpoint blocks requests that contain PII today (input PII → BLOCK). The new service won't: those requests will reach the model. Re-create the protection on the service or in your callers before moving them.* Check it afterwards with the [guardrail check](#guardrail-check).
5. Click **Dry run**. It runs as a job and creates nothing.

`would_*` rows say what execute would do. `manual` rows need a person: fix the input, then dry run again.

#### Execute

![Execute dialog asking the user to type EXECUTE before creating services](docs/screenshots/apply-confirm.png)

*The execute dialog: type EXECUTE, then click the button that names what will be created.*

Execute needs a successful dry run of the **same** selection and options, from the last 24 hours. A dry run that ends **Needs attention** (some rows `manual`) doesn't unlock Execute: the page names the endpoints that need a person, and **Deselect** removes them from the selection. Dry run the rest again, and fix the others separately. Click **Execute**, then type `EXECUTE`. **Check the new services after creating them** is on by default. It reads each service back but makes no inference call, so run a [test call](#step-4-test-call) to prove a request works.

The run ends `SUCCEEDED`, or `NEEDS_ATTENTION` if any item needs a look ([Result actions](#result-actions)). Fix the cause and run again. Existing objects are skipped.

**Not carried over.** Each service lists the legacy settings it doesn't get: guardrails, rate limits, inference tables, usage tracking, tags, route optimization, budget and usage policies, endpoint permissions and other AI Gateway settings. Set the ones you need on the service by hand. An endpoint that splits traffic across several served entities with fallback on is `manual`, because the fallback can't be carried over.

#### Roll back

Click **Roll back: dry run**. It lists what rollback would delete, including provider services, and deletes nothing. On its results, click **Delete these objects** and type `ROLLBACK`. In the app, the apply job and uninstall, the rollback deletes only the objects its dry run listed: it reads the workspace again, and anything that wasn't listed (for example an object another run was using when you ran the dry run, and that run has been rolled back since) is kept, and the result says so. Run a new rollback dry run to see it. The rollback must follow a finished rollback dry run of the same execute run, started by you in the last 24 hours, and each rollback dry run is good for one rollback. The job also needs `requested_by` on both runs and compares them; that is a check that the dry run is yours, not an authorization control (who may start the job is its permissions). If the dry run has nothing to delete, **Record the rollback** runs it anyway, so the execute run counts as rolled back where everything left is gone, used by another run, or older than the run. A dry run that keeps some objects (another run uses them, they existed before, or they changed since apply) shows **Needs attention**; it still unlocks the rollback of what it would delete. A dry run with any other problem (an object it couldn't read, or "no created objects found") doesn't: the page says why, and you run it again after fixing the cause. Each execute run can be rolled back once. A rollback that only keeps objects that existed before the apply run (reused, without the toolkit's mark) still counts as rolled back. Rollback deletes only the objects that run created, and only while they still carry the toolkit's mark. It never revokes grants: a deleted service takes its grants with it, and a kept service keeps them, listed as `kept` grant rows so you can revoke them by hand. A provider is deleted only after rollback checks every catalog and schema it can see for services that still use it. If it can't check, it keeps the provider.

**Rolling back after callers have moved breaks their traffic**, because it deletes the services they call. Move the callers back first, or accept the outage. A pause run isn't rolled back here. Resume it in [step 3](#step-3-pause-one-legacy-endpoint).

---

## 4. Verify and cut over

This tab runs the verify and cut-over steps for one scan. It complements the official migration runbook notebook and covers the same steps ([Runbook mapping](#runbook-mapping)). Operators start runs, and every change is a dry run first, then an execute with a typed word. Runs use the apply job, so one runs at a time.

The **Cut-over status** strip at the top has one tile per step (legacy traffic, usage tracking, pause, test call, Unity Gateway usage, Enforce) plus **Runs**. Each tile shows whether the step is done, needs action, hasn't started or is unknown, and a **What to do next** line says where to go. Click a tile to open that step; only one step shows at a time, and the address keeps it (for example `#cutover/pause`), so you can share a link to it. Switching steps keeps a running dry run going.

### Step 1: Check legacy traffic

![Verify and cut over tab with the cut-over status strip and the legacy traffic step](docs/screenshots/cutover-traffic.png)

*The cut-over status strip with its next step, and step 1: legacy traffic for the chosen window (tokens, and a v2 endpoint whose calls are failing).*

- Pick a window (24 hours, 7 days or 30 days), then **Check again**.
- The table lists every legacy endpoint in the plan, v1 and v2, with requests, tokens (input and output), last request, and callers by requester and caller type. Custom model and agent endpoints aren't listed. A v2 endpoint whose calls mostly fail shows **Failing** and its failed count: v2 is already off there, so its callers get errors now.
- **Zero requests for the whole window is the check before you pause anything.** Usage can lag a few hours, so use 7 or 30 days, not 24 hours.

### Step 2: Turn on usage tracking

Tracking records each call in the system tables, so step 1 can see the traffic. It changes only that setting. Choose endpoints, dry run, then type `ENABLE`.

- Not offered: `databricks-*` endpoints (Databricks sets their tracking), v2 workspace endpoints, and agent endpoints (`agent/v1` tasks such as Agent Bricks, which don't support it).
- Custom model endpoints are offered for tracking only, never for pause. Turn it on for a custom agent that calls an LLM: without it, the agent's callers are missing from usage.
- Only endpoints the chosen scan lists as trackable are accepted, by the app and by the job. For an endpoint created after the scan, scan again first.
- An endpoint that already has tracking on is left alone. The app has no undo: tracking stays on.

### Step 3: Pause one legacy endpoint

![Cut-over status strip and the test call step with a call that answered HTTP 200](docs/screenshots/cutover-pause-test.png)

*After a pause (tile 3 done), step 4: a test call that returned HTTP 200.*

Pausing sets the endpoint's rate limit to 0 calls a minute and keeps its other settings. Callers still on it get errors until it's resumed. User-level limits stay. Pause one endpoint per run. The list offers the scan's external model and `databricks-*` endpoints. It doesn't offer v2 workspace endpoints, or PT endpoints: a model service migrated from a PT endpoint routes through it, so pausing it would also cut off callers who already moved (the job refuses them too). PT endpoints retire with the legacy deadline.

- **Dry run** shows the endpoint's requests in the window. If there were requests, tick **I understand callers still on this endpoint will get errors until it's resumed** first. The app and the job both check traffic: with requests in the window (the job also checks the last 24 hours) the pause needs that tick, and if traffic can't be read, the pause is refused. System tables lag, so no traffic isn't proof that no one calls it. The tick is part of the dry run, so changing it needs a new dry run. Recent legacy requests that can't be matched to an endpoint (no `system.serving.served_entities` row) count as possible traffic on it, so they need the tick too.
- **Execute** by typing `PAUSE`. The dialog names the endpoint it will pause. The toolkit saves the previous settings before it writes, then reads the endpoint back and records `paused`. If it can't read the endpoint first, it refuses. If the write or the read-back fails, the saved settings still let you resume.
- **Refused** (nothing changes): custom model, agent or unknown endpoints; embedding endpoints (name, task or served model contains `embed`, `bge` or `gte`); AI Search or Vector Search endpoints (name or tag contains `vector search` or `ai search`); endpoints with AI Gateway settings the toolkit doesn't re-send; and endpoints the API refuses.
- **Resume.** A pause run that executed shows **Resume** in the run history. Type `RESUME`. There's no dry run. Resume restores the previous settings and reads them back. An endpoint that had no AI Gateway settings is restored with usage tracking off, which is the same thing (the API doesn't accept an empty configuration). For a minute or so after resume, an occasional call can still fail while the change spreads. If they changed after the pause, the result is `kept`. The app has no force, so check that endpoint by hand.

### Step 4: Test call

A test call shows that a model service answers a request. It is **billable**: one small request per service.

- **Services.** Pick 1 to 10 model services as `catalog.schema.name`, or type a name the plan doesn't list. The list includes the services your apply runs created (in any target schema) and the `system.ai` services the plan uses. Planned services that weren't created yet are shown greyed out ("not created yet"); a typed name that doesn't exist comes back as **Not created yet**.
- **API type.** **Auto** (the default) tests each service on its own type: chat completions, else Responses, else embeddings, so one run can mix chat and embedding services. Or pick Chat completions (`mlflow/v1/chat/completions`), Responses (`openai/v1/responses`) or Embeddings (`mlflow/v1/embeddings`) to match what your callers use.
- **Prompt.** One line, up to 200 characters. The default is `Reply with: ok`.
- **Dry run** sends no requests. It checks that each service exists and lists its API types. Results: `would_test`, `test_failed` or `refused`.
- **Execute** by typing `TEST`. It sends one request per service, with a 120-second timeout and no retry. Results show the HTTP status, request ID, latency and a reply excerpt (at most 200 characters). Auth headers and tokens are never recorded.
- **Identity.** The call runs as the apply job's identity (you, or the run-as service principal), not as the person who clicks. The Test step and the About page show which one. It needs `EXECUTE` on each service plus `USE CATALOG` and `USE SCHEMA`.
- **Check usage** looks up a request ID in `system.ai_gateway.usage`. It takes 20 to 30 minutes, so an empty result right after the call is expected.

#### Guardrail check

For migrated endpoints that had guardrails. It sends the same harmless requests to the legacy endpoint and its new service: a control with no personal data, and one with a fake email address (`jane.doe@example.com`) when the endpoint has an input PII guardrail. That's 2 to 4 small billable requests per endpoint; nothing is changed.

- **Results:** **Protection lost** (the legacy endpoint blocks it, the new service lets it through), **Still protected**, **Not applicable**, or **Check failed** (the control request didn't succeed on both).
- Replies are stored as short excerpts with email addresses masked. Safety, keyword and topic guardrails are listed, not probed.
- Dry run first, then type `CHECK`. A paused legacy endpoint can't be compared, so resume it first. At most 10 endpoints per run.

### Step 5: Check Unity Gateway traffic

Requests through Unity Gateway per service, workspace, requester, API type and destination: requests, tokens, latency, errors and last request. Choose the window and, optionally, one service. **Export CSV** downloads the same rows. Usage can lag 20 to 30 minutes.

---

## 5. Enforce

![Cut-over status strip and the Enforce checklist, both checks not yet done](docs/screenshots/cutover-usage-enforce.png)

*The status strip and the step 6 Enforce checklist. In this example both checks read Not yet, so the workspace isn't ready to enforce.*

Step 6 of the tab is the Enforce checklist. Both checks must show **Done**:

1. **The latest scan passes.** Its status is `READY`, or `READY_WITH_WARNINGS` with each warning reviewed and accepted. It was scanned within 14 days.
2. **No legacy requests in the scan's window** (30 days by default). Callers still sending requests are listed in step 1.

Then turn Enforce on in **Settings > Advanced > Enforce Unity Gateway**. When it's on:

- Calls to legacy `databricks-*` pay-per-token endpoints fail with `PERMISSION_DENIED` (HTTP 403). Existing callers are not redirected, so move their code first.
- New external model and PT endpoints can only be created through Unity Gateway.
- Existing external model and PT endpoints stay queryable until the deadline, so move their callers too. A PT endpoint behind a Unity Gateway model service keeps serving after the deadline: only its direct callers must move.

To undo it, turn the setting off in the same place. Legacy pay-per-token calls work again.

---

## 6. Uninstall and cleanup

Before you uninstall, decide which Unity Gateway services to keep, usually the ones your callers use now. Uninstall removes the toolkit, not the services, unless you choose it.

Uninstall has its own notebook in the zip: import `UNINSTALL_unity_gateway_migration_toolkit_0_11_0.py`. **2. App name** can stay blank when the workspace has one toolkit install.

1. Leave **1. Action** at `preview` and Run all. It prints what would be removed and kept, then `Notebook exited` in the next cell. Nothing changes.
2. Set **1. Action** to `remove` and Run all again.

Three widgets, all `no` by default, choose what else goes:

- **4. Remove results tables.** `no` keeps the six `ug_migration_*` tables. `yes` drops them, and the schema if the toolkit made it and it's empty.
- **5. Remove apply logs.** `no` keeps `<install folder>/apply_logs`, so kept services can be rolled back later. `yes` deletes only the toolkit's own `<apply_id>.jsonl` files and its marker there; any other file stays, and so does the folder then. It's refused while services are kept (3 = `no`), since they need the logs to be rolled back.
- **3. Roll back services created by apply.** `no` keeps the Unity Gateway services. `yes` rolls back every execute run still in place, before anything else is removed. For each run it first starts a rollback dry run, then the rollback that follows it (both with your user as `requested_by`). A run whose dry run fails, or has problems besides kept objects, stops the uninstall with its id and the reason.

**Always removed:** the app and its three jobs. **Removed when the install marker names this app:** the toolkit files, the snapshot output and the marker. Without such a marker, nothing in the install folder is deleted, except the apply logs by a [later cleanup](#6-uninstall-and-cleanup) with **5. Remove apply logs** = `yes`. **Never removed:** a schema that holds model services. With **4. Remove results tables** = `yes`, the schema for new model services goes too, but only if this install created it, it's empty and no other install uses it. **6. Results schema** is only needed when the run asks for it (an install whose jobs don't record it).

**Refused, with nothing changed:** an app name that matches no install; a results schema or files shared with another install; removing apply logs while services are kept; dropping tables while an apply run with services in place has no apply log, or isn't this install's; a job with a run in progress; an app that isn't a toolkit app or was deployed by the bundle (set **7. Also remove an app the installer didn't make** to `yes`, or run `databricks bundle destroy`). **Allowed with a warning:** dropping tables while services are kept. The run prints the CLI rollback command for each apply run.

**A rollback that can't finish** stops the uninstall before anything else is removed. Wait for the run to finish (in Jobs), then run uninstall again. The app is left stopped.

**Results kept after uninstall.** To remove kept results later, run it again with **1. Action** = `remove`, **4. Remove results tables** = `yes` and **6. Results schema** set to that schema (and **2. App name** if the install didn't use the default name): it drops the six tables, the schema, and the schema for new model services if this install created it, it holds no services and no other install uses it. With **5. Remove apply logs** = `yes` it also removes the logs (only the toolkit's `<apply_id>.jsonl` files and its marker there) and then the install folder, if it's empty, if no kept services need them and the apply history is still readable. It looks for them only in the default install folder: if the install used another one (`install_folder`), delete its `apply_logs` by hand. Services still in place are kept, as in a normal uninstall: it prints their rollback commands, and it stops with nothing changed when a run has no apply log, when it can't read the apply history (for example without `SELECT` on its tables: ask their owner), or with **3. Roll back services** = `yes` (the apply job went with the app, so roll them back with the command line first).

**Services kept after uninstall** keep serving the callers that moved to them. Remove them later with [Rollback after uninstall](#rollback-after-uninstall).

---

## 7. Command line and bundle

Everything except the verify and cut-over steps also runs from the command line or as a bundle, for CI, account deep scans, local code folders and Terraform. All modules need a CLI profile and a SQL warehouse. Put `--profile` before the subcommand.

### Workspace planner

`ug_migration_planner.py` analyzes one workspace in depth, read-only.

```bash
python ug_migration_planner.py --profile <profile> --warehouse-id <id> --out ./out --days 30
python ug_migration_planner.py --profile <profile> --warehouse-id <id> --out ./out --local-path ~/src/rag-app
```

| Option | Default | Meaning |
|---|---|---|
| `--target-catalog`, `--target-schema` | `ai_gateway`, `migrated` | Where proposed services live. Use the same values as apply |
| `--scan-root <path>` | `/Users`, `/Shared`, `/Repos` | Folders to scan (repeatable). Replaces the defaults, so a narrowed list is incomplete |
| `--local-path <folder>` | none | Also scan local folders such as cloned repos (repeatable) |
| `--skip-scan` | off | Inventory, traffic and plan only |
| `--max-objects` | 20000 | Cap on notebooks and files listed, per scan root |
| `--threads`, `--workspace-id`, `--days` | 16, auto, 30 | Parallel calls, workspace ID override, traffic window |
| `--ack-guardrails` | off | Accept that legacy guardrails aren't carried over |
| `--deadline YYYY-MM-DD` | [the deadline](#the-deadline) | The deadline used in this run's reports |

The planner detects the patterns that CODE_FIXES.md covers, including `ai_query` on `databricks-*` models, `/serving-endpoints` URLs, the v2 flat-name pattern and `ChatDatabricks` clients.

### Account view

`ug_migration_account.py` covers every workspace in the account, from account-level system tables. `--workspace` picks workspaces to deep-scan and doesn't filter the view.

```bash
python ug_migration_account.py --profile <profile> --warehouse-id <id> --out ./account_out --days 30
```

| Option | Default | Meaning |
|---|---|---|
| `--days` | 30 | Traffic window |
| `--deep-scan N` | off | Run the workspace planner on the N busiest workspaces |
| `--wave <prefix>` | off | Deep-scan one wave (`0`, `1`, `2`, `v2`). With `--deep-scan N`, the N busiest in that wave |
| `--workspace <id>` | off | Deep-scan specific workspaces (repeatable) |
| `--deep-warehouse-id` | none | SQL warehouse inside the scanned workspaces. Without it their traffic is reported as not confirmed |
| `--target-catalog`, `--target-schema` | `ai_gateway`, `migrated` | Proposed target. Deep scans use `<schema>_<workspace_id>` |
| `--deadline YYYY-MM-DD` | [the deadline](#the-deadline) | The deadline shown in the summary, for this run |
| `--snapshot-table` | off | Append results to `<catalog.schema.prefix>_workspaces` and `_endpoints` (the only write) |

**Outputs:** `ACCOUNT_SUMMARY.md` (headline counts, tokens, endpoints by kind, waves, busiest workspaces, workspace signals with a "v2 failing" mark, name collisions), three CSV files, and with a deep scan `workspaces/<id>/` and `deep_scans.json`.

**Deep-scan authentication** tries, in order: the host of `--profile`; any CLI profile with that host; a service principal from `DATABRICKS_CLIENT_ID` and `DATABRICKS_CLIENT_SECRET`; a CLI login for that host. Failures go to `deep_scans.json` and don't stop the run.

### Apply from the command line

`ug_migration_apply.py` runs the same apply and rollback operations as the Apply tab.

```bash
# Dry run (default): nothing changes
python ug_migration_apply.py --profile <p> apply --endpoints ep1,ep2 \
  --target-catalog ai_gateway --target-schema migrated \
  --allowed-secret-schemas ai_gateway.migrated \
  --uc-secret-map '{"llm/openai": "secrets/ai_gateway.migrated.openai_key"}'

# Create one wave, logging every object for rollback; then read it back
python ug_migration_apply.py --profile <p> apply --endpoints ep1,ep2 ... --execute --smoke --log wave1_log.jsonl
```

The command line doesn't check for an earlier dry run: `--execute` is an explicit terminal command. Run the same command without `--execute` first and read its output. The app and the jobs always require a dry run.

| Option (apply) | Meaning |
|---|---|
| `--endpoints a,b` or `--all` | One wave, or all external and PT endpoints |
| `--target-catalog`, `--target-schema` | Required. The schema must exist |
| `--uc-secret-map` | JSON from `"scope/key"` to `"secrets/catalog.schema.name"`. Needs `--allowed-secret-schemas` |
| `--create-uc-secrets` | Create the Unity Catalog secrets named in `--uc-secret-map` from the workspace secrets (the values are read, never printed) |
| `--allow-secret-read` and `--allow-secret-read-enabled` | Copy secret values into the provider service at execute. Never printed or logged |
| `--ack-guardrails`, `--no-grants` | Accept that guardrails aren't carried over; skip grants (the CLI copies them by default) |
| `--smoke` | After `--execute`, read each created service back (no inference) |
| `--log` | JSON-lines log for rollback (default `apply_log.jsonl`) |

**Exit code:** 0 when everything succeeded or was skipped. 2 when an item needs attention or the run was refused (`Refused: ...`). **Concurrency:** the CLI refuses to start while another unfinished run uses the same folder, if it started less than 12 hours ago.

**Rollback** deletes only what the run's log shows it created, and only while the object still carries the toolkit's mark. A changed object is kept unless you pass `--force`. Each log rolls back once. Run the dry run first.

```bash
python ug_migration_apply.py --profile <p> rollback --log FILE                     # dry run
python ug_migration_apply.py --profile <p> rollback --log FILE --execute
python ug_migration_apply.py --profile <p> rollback --log FILE --execute --force    # also deletes changed objects
```

#### Rollback after uninstall

If uninstall kept the services, it also kept `<install folder>/apply_logs/<apply_id>.jsonl` (unless **Remove apply logs** was `yes`), and it prints these commands for each run. Unzip the same download, export the log, and run the rollback from the unzipped folder. Add `--execute` once the dry run looks right.

```bash
databricks workspace export "/Workspace/Users/<you>/ug-migration-toolkit/apply_logs/<apply_id>.jsonl" --file <apply_id>.jsonl --profile PROFILE
python ug_migration_apply.py --profile PROFILE rollback --log <apply_id>.jsonl
```

### Terraform

```bash
python ug_migration_apply.py --profile <p> terraform --endpoints ep1,ep2 \
  --target-catalog ai_gateway --target-schema migrated --out ug_migration.tf
terraform init && terraform plan
```

The output writes provider services, model services and grants, and needs Databricks provider 1.124.0 or later. Secrets become `sensitive` variables, which Terraform stores in state in plaintext, so protect the state or use `--uc-secret-map`.

### Notebooks

The app starts `run_scan` and `run_apply`, and the snapshot job runs `run_account`. You can also run the notebooks from a workspace folder that keeps the `ug_migration_*.py` modules next to `notebook/`. Widget names match the CLI options. The app sets the scan and apply widgets, and `force` comes only from the command line.


### Bundle

`databricks.yml` deploys the app (default name `ug-migration-bundle`), a weekly snapshot job (deployed paused), and the scan and apply jobs the app starts.

```bash
databricks bundle validate -t dev --var warehouse_id=<id> --var snapshot_catalog=<c> --var snapshot_schema=<s>
databricks bundle deploy   -t dev --var ...
databricks bundle run ug_migration_snapshot -t dev --var ...   # first snapshot now
databricks bundle run ug_migration_app -t dev --var ...        # start the app
databricks bundle destroy  -t dev --var ...                    # remove app, jobs and files (not data)
```

| Variable | Meaning |
|---|---|
| `warehouse_id` | Warehouse the app reads results through |
| `snapshot_catalog`, `snapshot_schema` | Where results go (must exist) |
| `operators` | Users who can start runs. Dev defaults to you. Prod has no default, so pass `--var operators=...` |
| `app_name` | Default `ug-migration-bundle`. Must differ from an installer app in the same workspace |
| `secret_schemas`, `allow_secret_read_enabled` | Same meaning as the `secret_schemas` and `allow_secret_read` arguments to `install(...)` |
| `deadline` | The legacy deadline, `YYYY-MM-DD`. Default: [the deadline](#the-deadline) |

The bundle has no setting for the schema for new model services: its scan job defaults to `ai_gateway.migrated`. Pick another schema in the scan form or in Apply (the installer defaults to `<catalog>.ug_migrated`).

**Shared install (prod):** deploy while authenticated as a service principal with the [permissions](#before-you-start) above, so the jobs run as that principal. **Update:** unzip, run `databricks bundle plan`, then deploy with the same variables.

**Job tags.** Every toolkit job carries `tool = ug-migration-toolkit`, `Project = unity-gateway-migration-toolkit`, `app` and `role` (`snapshot`, `scan` or `apply`). They are labels only. To list the jobs:

```sql
SELECT job_id, name FROM system.lakeflow.jobs WHERE tags['Project'] = 'unity-gateway-migration-toolkit'
```

---

## 8. Reference

### Deadline override

| Where | How to set it | Scope |
|---|---|---|
| Installer | `deadline` argument to `install(...)` | Snapshot and scan jobs and the app. Run the installer again to change it; an update keeps it |
| Bundle | Variable `deadline`, for example `--var deadline=2027-06-01` | Snapshot and scan jobs and the app |
| CLI | `--deadline YYYY-MM-DD` on the planner and account view | That run only |
| Environment | `UGMIG_DEADLINE=YYYY-MM-DD` | The default for the CLIs and the app |
| Notebooks | `deadline` widget on `run_planner`, `run_account` and `run_scan` | That run. Blank means the default |

For the CLIs the order is `--deadline`, then `UGMIG_DEADLINE`, then the built-in date. The value must be an ISO date, or the run stops before any call.

### Installer settings

The settings cell calls `install(...)`. `None` keeps the current install's setting or the documented default. Notebook-job parameters, by their 0.11.0 names or the names up to 0.10.4 (see [Notebook jobs](#installer-settings) below), are used only when the corresponding argument is `None`. To clear a setting the install already has (back to its default), pass `"none"` (or `"off"`); an empty list or string keeps it, like `None`. The yes/no settings (`create_target`, `allow_secret_read`, `adopt_app`, `allow_downgrade`, `second_install`) take `True` or `False` (`"yes"`/`"no"`, `"true"`/`"false"` and `1`/`0` work too, in any case, and `"y"`/`"n"` too); any other value stops the run before anything changes, with a message that names the setting. For the name settings (`app_name`, `catalog`, `results_schema`, `install_folder`, `warehouse`), `"none"` and `"off"` mean the same as `None`.

**INSTALL notebook:**

| Argument | Default | Notes |
|---|---|---|
| `catalog` | workspace default catalog; on an update, the current one | The toolkit creates its results and model-service schemas here |
| `warehouse` | current warehouse, else the only running one, else the only warehouse | Name or ID. A stopped warehouse starts only after confirmation, and only when no FIX stops the run |
| `target_schema` | `<catalog>.ug_migrated`; on an update, the current target | `catalog.schema`. Created after confirmation unless `create_target=False` |
| `preview` | `True` interactively; `False` for notebook jobs | Preview makes no writes. Set `preview=False` to install or update |
| `app_name` | `ug-migration-toolkit`, or the only install here | 2-30 lowercase letters, digits or hyphens. Can't be renamed later |
| `operators` | you | Emails as a list or comma-separated string. Required when the installer runs as a service principal |
| `run_as` | you | Service principal name or application ID. See [Who the jobs run as](#1-install) |
| `create_target` | `None` (yes for a new install, else the saved choice) | `False`: you create it; the SQL is printed |
| `results_schema` | `ug_migration` (another app name: the name with `-` as `_`) | Results and history |
| `install_folder` | `/Workspace/Users/<you>/ug-migration-toolkit` | |
| `secret_schemas` | off | Allowed schemas for Apply, as a list or comma-separated string |
| `allow_secret_read` | `None` (no for a new install, else the saved choice) | Risk: Apply copies legacy secret values, in plain text, into the new services |
| `deadline` | `2027-03-30` | A bad date stops before any write |
| `central_workspaces` | off | Workspace IDs as a list or comma-separated string. See [Central mode](#central-mode-optional-one-install-for-many-workspaces) |
| `central_secret` | | `scope/key` of a Databricks secret holding a Databricks OAuth secret for `run_as` (not an Entra ID secret) |
| `adopt_app` | `False` | Also needed for an app or jobs the bundle deployed |
| `allow_downgrade` | `False` | |
| `second_install` | `False` | Needs its own app name, results schema and install folder |

**UNINSTALL notebook:**

| # | Name | Label | Default | Notes |
|---|---|---|---|---|
| 1 | `01_action` | Action | `preview` | `preview` changes nothing; `remove` removes |
| 2 | `02_app_name` | App name | the only install here | |
| 3 | `03_rollback_services` | Roll back services created by apply | `no` | See [Uninstall](#6-uninstall-and-cleanup) |
| 4 | `04_drop_data` | Remove results tables | `no` | And the schema, if the toolkit made it and it's empty |
| 5 | `05_remove_logs` | Remove apply logs | `no` | `no` keeps them, so kept services can be rolled back later |
| 6 | `06_results_schema` | Results schema | blank | `catalog.schema`, only if the run asks for it |
| 7 | `07_adopt_app` | Also remove an app the installer didn't make | `no` | An app deployed by the bundle, or a non-toolkit app with the same name |

**Notebook jobs.** A job that runs a notebook sets the same settings as job parameters, and always runs with `preview=False`. Each setting has a 0.11.0 name, and the names that installers up to 0.10.4 used keep working: the run prints which ones it read. A job that sets both names of one setting to different values stops, with nothing changed (values that mean the same, such as `no` and `false`, or one list in another order, don't count as different), and so does a yes/no parameter with another value. Point the job at the 0.11.0 notebook file first: up to 0.10.4 one notebook did both, so a job with `action` set to `uninstall: ...` must run the UNINSTALL notebook, and the INSTALL notebook stops if it gets one.

| Setting | 0.11.0 job parameter | Name up to 0.10.4 |
|---|---|---|
| `catalog` | `01_catalog` | `results_catalog` |
| `warehouse` | `02_warehouse` | `warehouse` |
| `target_schema` | `03_target` | (none) |
| `app_name` | `04_app_name` | `app_name` |
| `operators` | `05_operators` | `operators` |
| `run_as` | `06_run_as` | `run_as` |
| `create_target` | `07_create_target` | (none) |
| `results_schema` | `08_results_schema` | `results_schema` |
| `install_folder` | `09_install_folder` | `install_folder` |
| `secret_schemas` | `10_secret_schemas` | `secret_schemas` |
| `allow_secret_read` | `11_allow_secret_read` | `allow_secret_read` |
| `deadline` | `12_deadline` | `deadline` |
| `central_workspaces` | `13_central_workspaces` | `central_workspaces` |
| `central_secret` | `14_central_secret` | `central_secret` |
| `adopt_app` | `15_adopt_app` | `adopt_app` |
| `allow_downgrade` | `16_allow_downgrade` | `allow_downgrade` |
| `second_install` | `17_second_install` | `second_install` |
| Uninstall: action | `01_action` (`preview`, `remove`) | `action` (`uninstall: preview`, `uninstall: remove`) |
| Uninstall: app name, roll back, remove tables, remove logs, adopt | `02_app_name`, `03_rollback_services`, `04_drop_data`, `05_remove_logs`, `07_adopt_app` | `app_name`, `rollback_services`, `drop_data`, `remove_logs`, `adopt_app` |
| Uninstall: results schema | `06_results_schema` (`catalog.schema`) | `results_catalog` and `results_schema` (with only `results_catalog`, the `results_schema` default in that catalog) |

### Blockers and warnings

The `type` is the stable name in `readiness.json`. The label and action are what the reports and the app show. `<target>` is the Unity Gateway service that replaces the endpoint.

| `type` | Blocker or warning | Label | Action |
|---|---|---|---|
| `unity_gateway_unavailable` | Blocker | Unity Gateway isn't available in this workspace | Ask your account team to enable Unity Gateway for this workspace and account. Nothing can be migrated until it is |
| `v2_off_failing_calls` | Blocker | v2 calls are already failing in this workspace | v2 is off here: these callers get errors now. Move them to `<target>` first (keep the `/ai-gateway/` route, change the model) |
| `legacy_traffic` | Blocker | Callers still use a legacy endpoint | Move the callers to `<target>` before enforcing. Coding agents: use `ucode` |
| `pay_per_token_call` | Blocker | Code calls a Databricks pay-per-token endpoint | Switch the calls to `<target>`, then re-scan. If the endpoint also embeds for an AI Search index, switch only the direct calls and keep the endpoint |
| `v2_workspace_call` | Blocker | Code calls a v2 workspace endpoint | Set the model to `<target>`, keep the `/ai-gateway/` route, then re-scan |
| `vector_search` | Blocker | AI Search index embeds with a legacy endpoint | Keep the endpoint and don't enforce Unity Gateway yet. AI Search can't embed with a Unity Gateway service (no date announced), and an index can't switch its embedding endpoint: plan to recreate it once support arrives, or move it to self-managed embeddings. An index on a `databricks-*` embedding stops at the deadline even if Enforce is never turned on |
| `unresolved_endpoint_call` | Blocker | Code calls a serving endpoint the scan can't name | Find which endpoint the call reaches at run time. A legacy one: rewrite the client as the finding says (changing only the name gives a 404). A custom model or feature serving one: no change, and putting its name in the code or a config value lets the next scan confirm it |
| `tabular_endpoint_call` | Warning | Code sends tabular input to an endpoint the scan can't name | Usually a custom model endpoint, which needs no change. Confirm which endpoint it calls |
| `external_model_on_ppt` | Blocker | External model endpoint forwards to a pay-per-token endpoint | Move its callers to the `system.ai` model, or to the model service Apply creates (a pay-per-token destination on the same model, keeping rate limits and the inference table), before enforcing |
| `agent_bricks_vector_search` | Blocker | Agent Bricks agent uses AI Search | Every Knowledge Assistant (any source: a files or volume source syncs into the assistant's own AI Search index), and every Supervisor Agent with a Knowledge Assistant tool. Agent Bricks agents that depend on AI Search don't work with Enforce on, so keep Enforce off while they're in use, and plan the move to Genie Agents |
| `app_resource` | Blocker | App declares a legacy serving endpoint resource | Replace it with the Unity Gateway service, grant `EXECUTE`, call `/ai-gateway/` |
| `ai_query_custom` | Blocker | ai_query calls a model with no Unity Gateway service yet | Keep the call, or switch it to a `system.ai` model |
| `platform_managed_traffic` | Warning | Databricks-managed callers use this endpoint | You can't change these callers. Confirm with your account team |
| `legacy_traffic_kept_after_enforce` | Warning | Callers use an external or PT endpoint that outlives Enforce | Move them before the deadline |
| `local_folders_not_scanned` | Warning | Local folders were not scanned | Re-run with `--local-path`, or confirm no local code calls a legacy endpoint. Caps the status at `READY_WITH_WARNINGS` |
| `skipped_paths_not_scanned` | Warning | Some folders or file types were not scanned | Check the listed folders and file types for calls to legacy endpoints, or confirm they hold none (vendored packages and build output usually don't). Caps the status at `READY_WITH_WARNINGS` |
| `unattributed_legacy_traffic` | Warning | Legacy requests couldn't be matched to an endpoint | Some v1 requests have no `system.serving.served_entities` row, so the scan can't tell which endpoint they used. Check `SELECT` on `system.serving.served_entities` and confirm with the owners. Caps the status at `READY_WITH_WARNINGS` |
| `confirm_infrequent_callers` | Warning | Pay-per-token or v2 endpoint has no traffic and no known callers | Confirm monthly or quarterly jobs with owners. Pay-per-token endpoints come as one warning that lists them (built-in endpoints nobody calls need no action). v2 endpoints seen in the last year count, even with no traffic in the window |
| `custom_endpoint_inner_call` | Blocker on a `databricks-*` endpoint (or an external model that forwards to one), else Warning | A serving endpoint calls this endpoint from its model code | A `System Service Principal` caller is usually a custom agent's automatic authentication. Enforce stops `databricks-*` endpoints, so those calls fail once it's on. Re-log that agent with explicit credentials to call the model service. If it's a custom model endpoint, turn on its usage tracking (agent endpoints can't) |
| `no_traffic_in_window` | Warning | No requests in the window and usage tracking is off | Confirm with owners that no infrequent job calls it |
| `agent_endpoint` | Warning | Agent endpoint: the LLM calls inside it must move | The endpoint isn't retired and its callers need no change. Move the LLM calls inside it to `system.ai` or model services: Model Serving's automatic authentication can't call Unity Gateway services, so re-log the agent with explicit credentials, or move it to Databricks Apps. Agent endpoints can't turn on usage tracking, so their traffic is usually unknown: confirm with the owner that it is still used, or check its inference table or MLflow traces |
| `agent_bricks_endpoint` | Warning | Agent Bricks agent: a legacy offering, replaced by Genie Agents | A Knowledge Assistant or Supervisor Agent endpoint. No code to change: plan the move to Genie Agents. Knowledge Assistants, and Supervisor Agents that use one, also get an `agent_bricks_vector_search` blocker |

Code-reference warnings (for example `sdk_serving_query`) carry their fix in CODE_FIXES.md. Traffic from Databricks-managed callers only is a warning. Traffic that also has customer-owned callers is a `legacy_traffic` blocker. `v2_off_failing_calls` replaces the plain v2 blocker for an endpoint (its traffic and call sites are folded in, so nothing is counted twice). It needs at least 10 v2 requests in the window, and at least 95% of them failed (no status code, status 0, or status 501, which is what a turned-off v2 gateway returns; 403 and 404 aren't counted, because they usually come from the caller). The readiness blockers come in this order: `unity_gateway_unavailable`, `v2_off_failing_calls`, then the rest.

### Caller types

Every request has a caller class. **Customer-owned** is every class except `platform`, a Databricks system identity that is only a warning. Every other class blocks enforcement until its callers move.

| Class (`caller_class`) | Label in the app | Owner | What to do |
|---|---|---|---|
| `coding_agent` | Coding agent (Claude Code, opencode, codex, cursor, copilot, gemini-cli, aider) | Customer-owned | Move the agent to Unity Gateway with `ucode` |
| `no_client_info` | No client info (likely ai_query or batch: yours) | Customer-owned | Usually `ai_query` or batch inference. Check the listed users' jobs, notebooks and SQL |
| `sdk`, `llm_sdk`, `http` | Databricks SDK or MLflow; LLM SDK; HTTP client | Customer-owned | Fix the code |
| `service_principal` | Service principal (a UUID requester on v1) | Customer-owned | Find the job or app that runs as it |
| `user` | User (an email requester on v1) | Customer-owned | Find the user's jobs, notebooks and apps |
| `unknown` | Unknown | Customer-owned | Identify it. A new coding agent is `unknown` until its marker is added |
| `platform` | Databricks-managed (for example Genie Agents, Agent Bricks, AI Search) | Databricks | Warning only. Confirm with your account team how they move |

v2 rows are classed from their user agent and URL. v1 rows have no user agent, so they're classed by requester only. Treat `unknown` as customer-owned until it's identified.

### Typed confirmation words

Execute steps need the word exactly. Dry runs need no word.

| Step | Type | Notes |
|---|---|---|
| Apply, execute | `EXECUTE` | Needs a matching dry run of the same selection and options, from the last 24 hours |
| Apply, rollback | `ROLLBACK` | Once per execute run |
| Usage tracking | `ENABLE` | Needs a matching dry run from the last 24 hours |
| Pause a legacy endpoint | `PAUSE` | One endpoint per run. The dialog names it |
| Resume a paused endpoint | `RESUME` | From the pause run. No dry run |
| Test call | `TEST` | Billable: one request per service. Needs a matching dry run from the last 24 hours |
| Guardrail check | `CHECK` | Up to 4 billable requests per endpoint. Needs a matching dry run from the last 24 hours |

### Result actions

The `action` of each item in a run. The app's results export uses the same values.

| Action | Meaning | What to do |
|---|---|---|
| `would_*` (including `would_test`, `would_pause`, `would_resume`, `would_enable_tracking`) | Dry-run preview | Execute when the list is right |
| `created`, `created_secret`, `granted`, `updated`, `deleted`, `revoked`, `paused`, `resumed`, `tracking_enabled` | Done, and read back where relevant | Nothing |
| `would_create_secret` | Dry run: the workspace secret is readable and the Unity Catalog secret would be created | Execute |
| `protection_lost`, `check_failed` | Guardrail check: the new service lets through what the legacy endpoint blocks, or the control request failed | Re-create the protection, or check both sides answer |
| `still_protected`, `not_applicable`, `would_check` | Guardrail check results that need nothing | Nothing |
| `exists`, `already_granted`, `already_gone`, `ok`, `already_paused`, `already_resumed`, `already_enabled`, `skipped` (cut over) | Already in place or the target state, or out of scope; nothing written | Nothing |
| `mismatch` | Read-back differs from the plan | Read the issues, fix the cause, re-run |
| `manual` | Needs a person: unsupported provider, Entra auth, unmapped secret, PT endpoint whose model was deleted, plaintext key, or a conflicting existing object | Do it by hand, or fix the input and re-run |
| `error` | API error, with the message | Fix the cause, re-run |
| `needs_attention` | Service created, grants failed; the service stays | Fix the grant, re-run |
| `smoke_ok`, `smoke_failed` | Smoke check read-back result | Fix the service if it failed |
| `kept` (rollback) | Changed since apply, lost the toolkit's mark, used by another run, or a grant on a kept service (never revoked) | Read the reason. `--force` only if the change is safe to undo |
| `kept` (resume, cut over) | Settings changed since the pause, or settings the toolkit doesn't re-send | Check the endpoint by hand. The app has no force |
| `test_ok` (cut over) | The service answered HTTP 200 | Check usage with the request ID after 20 to 30 minutes |
| `test_failed` (cut over) | Not found or not visible to the job, HTTP error, or no response | Fix the name or the `EXECUTE` grant, then re-run |
| `refused` (cut over) | Declined before any change: unsupported API type, custom, agent or unknown endpoint, embedding or AI Search endpoint, endpoint not found, settings the toolkit doesn't re-send, or the API refused | Read the reason. Pick another service or API type, or keep the endpoint |

### Run statuses

`RUNNING` means the job is still going, and a killed run shows as `FAILED` once its job run ends. `SUCCEEDED` means every item succeeded, was already in place, or was skipped. `NEEDS_ATTENTION` means a problem action appears in [Result actions](#result-actions). `FAILED` means no result was recorded.

### Report files

What each report file contains, field by field, is in [HOW_TO_READ.md](HOW_TO_READ.md). Start with `READINESS.md` (whether you can enforce, and what blocks it) and `CODE_FIXES.md` (the proposed line changes).


### Workspace-bound v2 endpoints

A workspace-bound v2 endpoint is an AI Gateway (v2) endpoint that a workspace created through AI Gateway. It has no serving-endpoint object. Callers reach it on the `/ai-gateway/...` route with a flat model name, and its only trace is `system.ai_gateway.usage` (rows with a null `service_type`). The planner and account view find these there. Each gets its own plan row of kind `v2_workspace_endpoint`. The client fix is in [Fix the callers](#fix-the-callers). If v2 calls fail, for example with HTTP 501, v2 is already off for that workspace: move those callers first.

### Progress and exports

The Overview charts each snapshot, and each chart has a **View data** table.

| Page | Export menu |
|---|---|
| Overview | **Workspaces**, **All legacy endpoints** (not only the top 100), **Trend across snapshots** |
| Scans (one scan) | **Readiness report**, **Code fixes**, **Summary** (Markdown); **Endpoint plan**, **Callers**, **All references**, **Provider services** (CSV) |
| Apply (one run) | **Export results (CSV)** |
| Verify and cut over | **Export CSV** (Unity Gateway traffic); **Export results (CSV)** (one run) |

The run lists on Apply and Verify & cut over show the latest 5 runs by default (plus any that are running or open). **Executes and rollbacks** hides dry runs, and **All** shows every run with a filter. Rows start collapsed: long endpoint lists and results show one line. Click ▸ on a row to see all of it, or ▸ in the header for every row.

Exports read the results as you, stop at 200,000 rows, and set `X-Truncated: true` when cut off. While a file is prepared the button shows **Preparing export…**, then **Downloaded**; an error appears next to the button.

### Runbook mapping

The toolkit complements the official runbook notebook and its README: you can use either for these steps, or both. Cell numbers refer to that notebook.

| Runbook step | Where it is now |
|---|---|
| Part 1: services, example request, usage check (cells 8 to 14) | [Step 4](#step-4-test-call) |
| Part 2: inventory, ranking, and the target and provider services (cells 16 to 27) | Scans, [step 1](#step-1-check-legacy-traffic), the scan target, and Apply |
| Part 2: validate the target, translate rate limits, review the plan (cells 30 to 36) | Apply dry run, and the readiness report and plan |
| Part 2: apply and verify rate limits (cell 38) | Apply, execute. It reads each created service back |
| Part 2: optional service policies and budget (cells 39 to 44) | Not in the toolkit. Set them in the workspace or account console |
| Runbook README steps 1, 4 and 5: usage tracking, validate traffic, rate-limit to 0 | [Step 2](#step-2-turn-on-usage-tracking), [steps 1](#step-1-check-legacy-traffic) and [5](#step-5-check-unity-gateway-traffic), [step 3](#step-3-pause-one-legacy-endpoint) (pause, with resume) |
| Optional Part 3 (cells 46 and 47), runbook README step 6 | [Step 5](#step-5-check-unity-gateway-traffic). Enforce is in [section 5](#5-enforce) |
| Runbook README step 3 and authentication: update clients, PAT scope per URL | [Fix the callers](#fix-the-callers) and [Caller types](#caller-types) |


### Safety and data handling

- Planning, scans and the account view only make GET calls and run read-only SQL.
- Writes happen only in `apply --execute`, `rollback --execute`, the snapshot, the installer, and the cut-over steps you execute. Legacy endpoints are never deleted. The rate-limit-0 commands that READINESS.md prints are for you to run.
- Reports show secret names (`scope/key`), never values. Literal keys found on legacy endpoints appear as `<redacted plaintext XXXXXXXX>` (the first 8 hex digits of the SHA-256, so identical keys match). Logs mask values under keys named like `secret`, `token`, `password` or `api_key`.
- Reports contain endpoint names, principal IDs, workspace names and code lines. Treat them as internal.

---


## 9. Troubleshooting

Grouped by where the problem shows up.

### Installer

The installer prints one checklist before it changes anything. Each `FIX` line has its fix; this table is for searching by message.

| Symptom | Cause | Fix |
|---|---|---|
| You can't list or call a model service that Apply created ("does not have permission to access this resource") | The jobs run as a service principal, which owns the services it creates | 0.11.0 and later grant `EXECUTE` to the person who ran Apply. For older runs or other users, the owner or an admin grants `EXECUTE` on the service (`databricks grants update model_service <catalog>.<schema>.<service> --json '{"changes":[{"principal":"<user>","add":["EXECUTE"]}]}'`) or on the whole schema (`GRANT USE SCHEMA, EXECUTE ON SCHEMA <catalog>.<schema> TO <user>`) |
| App: "Couldn't load ..." with "does not have SELECT on Table '<results catalog>.<results schema>.ug_migration_...'" | Whoever the jobs run as (a service principal, or the person who installed) owns the results tables; owning the catalog or schema doesn't give read access to tables someone else owns | Run the installer again (0.11.0 or later grants you and the operators read access on the results schema), or have the catalog and schema owner run `GRANT USE CATALOG ON CATALOG <results catalog> TO <user>` and `GRANT USE SCHEMA, SELECT ON SCHEMA <results catalog>.<results schema> TO <user>` |
| "choose catalog" or "results catalog ... doesn't exist" | No catalog picked, or one you can't see | Pick a catalog where you have `USE CATALOG` and `CREATE SCHEMA` |
| "you can't create <catalog>.ug_migration" | No `CREATE SCHEMA` on the catalog | Send the catalog owner the `GRANT` in the message, or pick another catalog |
| `[NOTE] Schema for new model services: catalog ... doesn't exist` | `target_schema` (or an install from before 0.11.0, which keeps `ai_gateway.migrated`) names a catalog that isn't there | Enter a schema in a catalog you can use in `target_schema`, or create the catalog. Scans work meanwhile |
| `[NOTE] Schema for new model services: couldn't create ...` | No `CREATE SCHEMA` on that catalog | Run the printed SQL as the catalog owner, or enter a schema you have in `target_schema` |
| "another toolkit install exists under app name ..." | Several installs, or a bundle deploy | Set `app_name` to that name to update it, uninstall it, or set `second_install=True` |
| "this workspace has several toolkit installs" | Blank app name with more than one install | Set `app_name` (or **2. App name** in UNINSTALL) to one of the names listed |
| "an app named ... isn't a toolkit app" or "deployed by the bundle" | The name belongs to another app or the bundle | Choose another name, or set `adopt_app=True` if it can be replaced |
| "the SQL warehouse can't read ... (the snapshot and scans need SELECT on it)" | No `SELECT` on the system tables | An account admin runs the `GRANT` in the message |
| "the SQL warehouse ... is <state>, not RUNNING" | It didn't start | Start it in SQL Warehouses, or pick another |
| "you can't write to ..." or "install folder ... has files that aren't the toolkit's" | No privilege on the schema, or a folder that isn't empty | Run the `GRANT` in the message, or choose an empty `install_folder` |
| "this would downgrade the toolkit" | The installed version is newer | Install the newer version, or set `allow_downgrade=True` |
| "the operators of this install ... can't be read back" | The first update of an install from 0.10 or earlier | Set `operators`, then Run all again |
| "run_as: no service principal named ..." or "... are named ..." | The name isn't in this workspace, or several share it | Enter its application ID (Settings > Identity and access > Service principals) |
| "central_secret: the secret scope ... doesn't exist", "... has no key ...", "... can't read the secret scope ..." | The central mode secret isn't set up | Run the `databricks secrets` command in the message |
| A red "Nothing was changed" error after the checklist | A FIX item stopped the install, as designed | Fix each FIX line, then Run all again |
| Old widgets (`results_catalog`, `action`, ...) in the panel | A notebook from 0.10 or earlier, updated in place | Run all once: the new notebook removes them on an interactive run (or import it as a new notebook) |

### App

| Symptom | Cause | Fix |
|---|---|---|
| 401 "No user token" | User authorization is off | Run the installer again (it sets the `sql` scope), or add `user_api_scopes: [sql]` to the bundle app |
| 403 "Only the app's operators can start ..." | You aren't in `operators` | Add your email to `operators` and run the installer again (bundle: `--var operators=...`) |
| 409 "... is already running" | One run of each job at a time | Wait, or open the run link in the message |
| "No snapshot yet" | No snapshot in the results schema | **Refresh snapshot** (operators), or run the snapshot job once |
| Pages are empty | No `SELECT` on the results schema, or another results schema | Grant `USE CATALOG`, `USE SCHEMA` and `SELECT`. Check the results schema on About |

### Scan

| Symptom | Cause | Fix |
|---|---|---|
| "0 endpoints with traffic", but you know there is some | No access to `system.serving.*`, or the window is short | Grant `SELECT`, run as an account admin, or raise `--days`. Override the ID with `--workspace-id` |
| INCOMPLETE with `traffic` or a code-scan gap | No warehouse, no system table access, a scan root cut off, or no rows for this workspace | Pass `--warehouse-id`, grant `SELECT`, raise `--max-objects`, check the workspace ID in `readiness.json`, then scan again |
| Not `READY` after callers moved | Recent callers are still inside the window | Wait for the window to pass with no requests, or scan with a 7-day window |
| `unity_gateway_unavailable`: "Unity Gateway isn't available in this workspace" | Listing the `system.ai` model services failed with a not-enabled, disabled or 403 error, so Unity Gateway is off here | Ask your account team to enable Unity Gateway for this workspace and account. Nothing can be migrated until it is |
| `v2_off_failing_calls`: "v2 calls are already failing in this workspace" | v2 is off for the workspace, so most of its v2 calls fail (HTTP 501 or other errors) | Move those callers first: keep the `/ai-gateway/` route and change the model to the `system.ai` target, then scan again |
| "This scan is old" | Scans older than 14 days need confirmation | Scan again, or tick **Apply with this older scan anyway** after checking callers |
| Deep scan: `can't authenticate` | No credentials for that workspace | Use a service principal assigned to it, or `databricks auth login --host <url>` |
| App: "Couldn't load ..." with "does not have SELECT on Table '<results catalog>.<results schema>.ug_migration_...'" | The jobs run as a service principal, which owns the results tables; owning the catalog or schema doesn't give read access to tables someone else owns | Run the installer again (it grants you and the operators `USE SCHEMA, SELECT` on the results schema), or run that GRANT for the user |
| Central mode: "workspace ... has no usable URL in system.access.workspaces_latest" | The workspace was created in the last few hours and isn't in that system table yet | Wait and scan again (it usually appears within a few hours) |
| Central mode: "Databricks refused this job's call to workspace ...", or "Cert validation failed. Workspace comparison, snp system trusted, and snp trusted workload checks did not pass" | Serverless compute in the hub can't reach the other workspace: cross-workspace network policies don't allow it. Not a credentials problem | An account admin enables the Cross Workspace Network Policy preview and allows the connection on both sides ([Central mode](#central-mode-optional-one-install-for-many-workspaces)), or install the toolkit in that workspace instead |
| Central mode: "the service principal's secret was refused" | The secret isn't a Databricks OAuth secret of that service principal (for example an Entra ID client secret), or it expired | Generate a Databricks OAuth secret for the service principal and store it in the scope/key in `central_secret` |

### Apply

| Symptom | Cause | Fix |
|---|---|---|
| "Target schema ... doesn't exist", or the app's SQL notice | Schema missing, or no `CREATE SERVICE` | Run the SQL shown. Apply never creates schemas |
| "Run a dry run with this selection first" (400), or 409 "endpoints or options changed" | Execute needs a dry run of the same selection and options | Run a dry run again |
| 409 "That dry run is more than 24 hours old, or its start time can't be read" (or the job fails with a missing or expired `dry_run_id`) | Dry runs expire after 24 hours, and a job started directly needs the ID of a matching dry run | Run a dry run again, then execute |
| 403 on a run's details or export | Only the person who started the run, operators and workspace admins can open it | Ask one of them, or an admin |
| `manual: secret ...` | Secret not mapped | Add it to `--uc-secret-map`, or fill in its row in the app |
| "must be in an allowed Unity Catalog schema" (400) | The secret's schema isn't in `secret_schemas` | Rerun the installer with the schema added. Nothing changed |
| `manual: PT endpoint serves ..., which no longer exists` | Its model was deleted | Retire or redeploy the PT endpoint |
| "Unity Gateway isn't available in this workspace. Ask your account team ..." | Listing the `system.ai` model services fails with a not-enabled, disabled or 403 error. Apply stops before any write | Ask your account team to enable Unity Gateway for this workspace and account |
| `already exists with a different configuration` | An object with that name differs from the plan | Rename the target schema, or reconcile by hand |
| Guardrails error (400) | Legacy guardrails aren't migrated | Set service policies, then acknowledge |
| `needs_attention` | Service created, grants failed | Fix the grant (the service stays), then run again |
| "has already been rolled back" (409), or "rollback_of must be an apply execute run" (400) | Each execute rolls back once; a pause run can't be rolled back here | Check the run history, or use **Resume** in Verify and cut over |
| Account summary: "Query errors" | A system table query failed | No snapshot is written. Fix access and run again |

### Cut-over steps

| Symptom | Cause | Fix |
|---|---|---|
| Pause: `refused` for AI Search, Vector Search, embedding, custom model or agent | The name, tag, task or kind matches a rule | Expected. Leave the endpoint running |
| Pause a `databricks-*` endpoint: `refused` or `error` | The API refuses the change | Nothing changed. Leave it running, and move its callers before Enforce |
| Apply: `manual`, "the job identity can't read workspace secret ..." | Create Unity Catalog secrets is on, and the job identity has no READ on that secret scope | Grant READ on the scope to the job identity, then dry run again |
| Test call: `test_failed`, HTTP 404 "... does not exist" right after apply | The service is new, or was re-created under a name deleted recently, and Unity Gateway hasn't picked it up yet | Wait a few minutes and test again. A dry run that finds the service confirms it exists |
| Test call: `test_failed` | Wrong name, or the job identity has no access | Check the name. Grant `EXECUTE`, `USE CATALOG` and `USE SCHEMA` to the job identity |
| Test call: `refused`, "does not support ..." | The API type isn't in the service's `supported_api_types` | Pick a supported type. Never move a Responses client to Chat Completions |
| Pause: refused, "couldn't read traffic" | The system tables can't be read, so the toolkit can't tell whether callers still use the endpoint | Grant `SELECT` on `system.serving` and `system.ai_gateway` to the app user and the job identity |
| Pause: refused, "had requests in the last 24 hours" | Callers still use the endpoint | Move them first, or tick the acknowledgement and dry run again |
| Resume: `kept` | Settings changed since the pause | Check the endpoint by hand. The app has no force |

---

## 10. Limitations

- **Prototype.** Test on a non-production workspace first, and review every result.
- **Apply providers.** OpenAI, Azure OpenAI (API key) and Anthropic only. Bedrock, Gemini, Microsoft Foundry and Azure Entra auth are manual.
- **AI Search.** When this version was tested (October 30, 2026), AI Search didn't accept `system.ai` embedding endpoints. Until it does, indexes on legacy `databricks-*` embeddings block enforcement. The toolkit doesn't test workarounds such as self-managed embeddings.
- **`ai_query`** can only call `system.ai` model services so far, not the model services you create, so `ai_query` on an external model or PT endpoint keeps calling that endpoint until it can.
- **Code outside the workspace** is visible only with `--local-path`. Coding agents on laptops show up as callers, not as code.
- **MLflow judges.** Registered judges aren't scanned (there is no public API). Judge URIs in notebook code are.
- **Usage data** can lag a few hours. The window (30 days by default) can miss rare callers.
- **Budgets.** Unity Gateway budgets cover pay-per-token usage. External model usage tracking is an opt-in Beta, and PT isn't tracked (as of October 30, 2026).
- **Command line only:** account deep scans, local folder scans, Terraform output and `rollback --force`.
- **Legacy settings.** Rate limits, guardrails and inference tables on `databricks-*` endpoints are reported, not copied. External and PT policies and budgets need a person.
- **Cut-over (app):**
  - v2 workspace endpoints aren't paused or tracked in the app. Their traffic shows in step 1, and their callers move with the code fix.
  - `databricks-*` endpoints can't be tracked in the app, and the API may refuse a pause of one.
  - One endpoint per pause run, and no batch pause.
  - Pause refusals match names, tags and tasks. The job also checks the last 24 hours of traffic before a pause: it refuses an endpoint that still has requests, or whose traffic can't be read, unless `force` is set from the command line.
  - Usage tracking can't be turned off in the app. Resume has no dry run and no force.
  - Test call services come from the scan's targets or from names you type. The app can't list `system.ai` services with your token.
  - Rate limits and policies on `system.ai` targets aren't copied or set.

---

## 11. FAQ


**Do I need apply if we only use Databricks-hosted models?**
No. `databricks-*` endpoints map to existing `system.ai` services. Change the callers and permissions, then enforce.

**Does apply cause downtime, or a pause delete the endpoint?**
No to both. Apply adds services next to the legacy endpoints, and callers keep using them until their code changes. A pause sets the rate limit to 0 calls a minute, and resume restores the previous settings.

**Does the app turn on Enforce, or does uninstall delete my services?**
No to both. The app shows a checklist, and you turn Enforce on in the workspace. Uninstall keeps Unity Gateway services unless you choose the rollback option.

**How do I know a workspace is done?**
Its latest scan is `READY` (or `READY_WITH_WARNINGS` with the warnings reviewed), and the Enforce checklist passes. That needs zero legacy requests across the whole window. Then a workspace admin turns on Enforce.

**Can I change the deadline if I need more time?**
You can change the date the toolkit uses for its countdown and job parameters ([The deadline](#the-deadline)). That doesn't change when the platform stops the endpoints. Ask your account team about the retirement date.
