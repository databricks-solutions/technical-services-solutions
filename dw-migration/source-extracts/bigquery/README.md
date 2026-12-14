# BigQuery DDL export for Lakebridge

These scripts export the code (DDL) of your BigQuery objects as **one UTF-8 `.sql` file per object**. Use the output as the code input for a Lakebridge / Genie Migrate assessment or conversion.

| Step | bash (macOS, Linux) | PowerShell (Windows 5.1 / 7+; also macOS/Linux with 7) |
| :-- | :-- | :-- |
| 1. Find the `project:region` pairs (optional) | `bq_list_pairs.sh` | `bq_list_pairs.ps1` |
| 2. Export the DDL | `bq_export_ddl.sh` | `bq_export_ddl.ps1` |

Each pair of scripts produces the same output.

> ✅ **Tested** on macOS 26 (Apple Silicon), ~3,000 objects:
> - bash 3.2: `bq_export_ddl.sh` ~10 s, `bq_list_pairs.sh` OK
> - PowerShell 7.7: `bq_export_ddl.ps1` ~15 s, `bq_list_pairs.ps1` OK; output identical to bash
>
> Not tested: Windows, Linux, Windows PowerShell 5.1.

## What it does

For each `project:region` pair you pass, the script runs two read-only queries against the **region-level** `INFORMATION_SCHEMA`:

| View | Object types |
| :-- | :-- |
| `` `<project>`.`region-<region>`.INFORMATION_SCHEMA.TABLES `` | tables, views, materialized views, external tables, snapshots, clones |
| `` `<project>`.`region-<region>`.INFORMATION_SCHEMA.ROUTINES `` | functions (SQL / JavaScript), table functions, procedures |

One query per view covers **every dataset in that region**, so you don't list datasets one by one.

Output layout:

```text
<output_dir>/
  <project>/
    <dataset>/
      base_table/<table>.sql
      view/<view>.sql
      materialized_view/<mv>.sql
      function/<function>.sql
      procedure/<procedure>.sql
      ...
```

## Prerequisites

- **bash version:** macOS or Linux with `bash`.
- **PowerShell version:** Windows PowerShell 5.1 (built into Windows 10/11 and Windows Server) or PowerShell 7+. No `jq` needed.
- **Google Cloud CLI** (`gcloud`, `bq`): <https://cloud.google.com/sdk/docs/install>
- **jq** (bash version only): `brew install jq` (macOS), `sudo apt-get install jq` (Ubuntu), or `sudo dnf install jq` (RHEL).
- **Authentication**, one of:
  - your user account: `gcloud auth login`
  - a service account key: `gcloud auth activate-service-account --key-file=<key>.json`
- **Permissions** on each project: `roles/bigquery.metadataViewer` (includes `bigquery.tables.get/list` and `bigquery.routines.get/list`) and `roles/bigquery.jobUser` (to run the queries).
- **Network:** HTTPS 443 to `bigquery.googleapis.com` and `oauth2.googleapis.com`.

## Find your project:region pairs

- **project:** the Google Cloud project ID (not the display name).
- **region:** the BigQuery location of the datasets. Upper or lower case both work (`US` or `us`). In the Google Cloud Console, open **BigQuery** → in *Explorer*, expand the project and *Datasets* → click a dataset → *Details* tab → read **Location** (e.g. `US`, `EU`, `us-central1`, `europe-west3`).

If one project has datasets in several locations, pass one pair per location. These are the same pairs you give the Lakebridge Profiler.

### List the pairs automatically: `bq_list_pairs.sh` / `bq_list_pairs.ps1`

A project can hold datasets in many locations, and missing one means missing its code. `bq_list_pairs.sh` finds every dataset location (`bq ls`), counts the tables/views and routines there, and prints one `project:region` pair **only for locations that hold code objects**. Locations whose datasets are all empty are skipped.

```bash
chmod +x bq_list_pairs.sh
./bq_list_pairs.sh my-proj other-proj      # specific projects
./bq_list_pairs.sh                         # current gcloud project
./bq_list_pairs.sh --all                   # every project your account can see in BigQuery
```

```powershell
.\bq_list_pairs.ps1 my-proj, other-proj
.\bq_list_pairs.ps1
.\bq_list_pairs.ps1 -All
```

```text
  my-proj:eu  (8 datasets, 22 tables/views, 3 routines)                   <- summary on stderr
  my-proj:us-east1  (53 datasets, no tables/views or routines) - skipped
my-proj:eu                                                                <- pairs on stdout
```

- Only the pairs go to **stdout**, so you can save them or pass them straight to the export (see *How to run*). Counts, skipped locations and warnings go to **stderr**.
- `--all` / `-All` uses `bq ls --projects`: every project where the signed-in account has a BigQuery role. With a service account, that is every project the SA was granted.
- Needs the same roles as the export: `roles/bigquery.metadataViewer` + `roles/bigquery.jobUser`. It runs one small `COUNT(*)` query per location, so the cost is negligible.
- If a project or location can't be read, it prints a `[WARN]` with the missing permissions (e.g. `missing bigquery.routines.get,bigquery.routines.list`), skips it, and exits with code 1 at the end. Fix the grants, or accept that the location is out of scope.

## How to run

```bash
chmod +x bq_export_ddl.sh
./bq_export_ddl.sh <output_dir> <project:region> [<project:region> ...]

# Example
./bq_export_ddl.sh bq_export my-proj:us my-proj:europe-west2 other-proj:eu

# Every location in one or more projects
./bq_list_pairs.sh my-proj other-proj > pairs.txt    # or --all; review pairs.txt, remove any you don't need
./bq_export_ddl.sh bq_export $(cat pairs.txt)
```

PowerShell (Windows):

```powershell
.\bq_export_ddl.ps1 -OutputDir bq_export -Pairs my-proj:us, my-proj:europe-west2, other-proj:eu

# Every location in one or more projects
$pairs = .\bq_list_pairs.ps1 my-proj, other-proj    # or -All; review $pairs, remove any you don't need
.\bq_export_ddl.ps1 -OutputDir bq_export -Pairs $pairs

# Or with a pairs file (one project:region per line)
.\bq_list_pairs.ps1 -All | Set-Content -Encoding ascii pairs.txt
.\bq_export_ddl.ps1 -OutputDir bq_export -Pairs (Get-Content pairs.txt)
```

If PowerShell blocks the script ("running scripts is disabled on this system"), allow it for the current session only:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

Files are written as UTF-8 **without** a BOM, with LF line endings as BigQuery returns them.

The script prints a file count per query and a total at the end:

```text
== my-proj / us
 tables & views
  412 files
 routines
  37 files
Done: 449 files in bq_export
```

## Check the output

- **`[WARN] no DDL for <dataset>.<object>`** (PowerShell: `WARNING: no DDL for ...`): the object came back without DDL and no file was written. This is usually a permissions gap or an unsupported object type.
- **Counts:** compare them with what you expect per project.
- **Replicated datasets:** a dataset with a cross-region replica appears in both locations' `INFORMATION_SCHEMA`. Its objects are written twice to the same path, so the `Done:` total can be a little higher than the number of files on disk. The DDL is identical, so nothing is lost.
- **UTF-8** (optional). This prints only files that are *not* valid UTF-8, so no output means all is good:

  ```bash
  find bq_export -name '*.sql' -exec sh -c 'iconv -f UTF-8 -t UTF-8 "$1" >/dev/null 2>&1 || echo "$1"' _ {} \;
  ```

## Cost and safety

- **Read-only:** the queries read only metadata. No table data is read and nothing is changed.
- **Cost:** `INFORMATION_SCHEMA` queries bill at least 10 MB each on on-demand pricing, so the cost is negligible.
- **Sharing:** the output contains your object names and SQL logic. Share it only through the channel agreed for the engagement, and do not commit it to source control.

## Troubleshooting

| Symptom | Likely cause / fix |
| :-- | :-- |
| `Access Denied ... bigquery.jobs.create` | Grant `roles/bigquery.jobUser` on the project. |
| `Access Denied ... INFORMATION_SCHEMA` or zero files | Grant `roles/bigquery.metadataViewer` on the project. Also check the region matches the dataset's **Location**. |
| `Not found: Dataset ... region-xx` | Wrong region. Use the dataset's location exactly as shown in the Console. |
| `bq CLI not found` / `jq not found` | Install the tools listed under Prerequisites. |
| Recently granted roles don't work yet | IAM changes can take a few minutes to take effect (longer for group-based grants). Wait and retry. |
