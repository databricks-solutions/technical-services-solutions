#!/usr/bin/env bash
# List the BigQuery project:region pairs to pass to bq_export_ddl.sh (and the Lakebridge Profiler).
# Prints one pair per location that holds at least one table/view or routine, e.g. "my-proj:us".
# Locations whose datasets are all empty are skipped (reported on stderr).
# Usage:   ./bq_list_pairs.sh [<project> ...]       (no argument = current gcloud project)
#          ./bq_list_pairs.sh --all                 (every project your account can see in BigQuery)
# Example: ./bq_export_ddl.sh bq_export $(./bq_list_pairs.sh my-proj other-proj)
set -euo pipefail

command -v bq >/dev/null || { echo "bq CLI not found" >&2; exit 1; }
command -v jq >/dev/null || { echo "jq not found" >&2; exit 1; }
export PYTHONIOENCODING=utf-8   # bq is Python: always emit UTF-8 (matters in Git Bash / C locale)

if [ "${1:-}" = "--all" ]; then
  # Every project visible to the signed-in account in BigQuery (same list as the Console's project picker).
  projects="$(bq ls --projects --format=json --max_results=100000 | jq -r '.[].projectReference.projectId')"
  [ -n "$projects" ] || { echo "No projects visible to this account in BigQuery" >&2; exit 1; }
  echo "Projects: $(echo "$projects" | wc -l | tr -d ' ')" >&2
  # shellcheck disable=SC2086
  set -- $projects
elif [ $# -eq 0 ]; then
  current="$(gcloud config get-value project 2>/dev/null || true)"
  [ -n "$current" ] || { echo "Give a project ID, or set one with: gcloud config set project <id>" >&2; exit 1; }
  set -- "$current"
fi

ERR="$(mktemp)"; trap 'rm -f "$ERR"' EXIT
failed=0
for project in "$@"; do
  # 1. Dataset locations. Progress and errors go to stderr so stdout stays clean.
  json="$(bq ls --project_id="$project" --datasets --format=json --max_results=100000)" || {
    echo "[WARN] cannot list datasets in $project (check the project ID and bigquery.datasets.get)" >&2
    failed=1
    continue
  }
  locations="$(printf '%s' "${json:-[]}" | jq -r '.[] | .location | ascii_downcase' | sort -u)"
  if [ -z "$locations" ]; then
    echo "[WARN] no datasets in $project" >&2
    continue
  fi

  # 2. Keep only locations with code objects (tables/views or routines).
  for loc in $locations; do
    datasets="$(printf '%s' "$json" | jq --arg l "$loc" '[.[] | select((.location | ascii_downcase) == $l)] | length')"
    counts="$(bq query --project_id="$project" --location="$loc" --nouse_legacy_sql --format=json --quiet "
      SELECT
        (SELECT COUNT(*) FROM \`$project\`.\`region-$loc\`.INFORMATION_SCHEMA.TABLES)   AS t,
        (SELECT COUNT(*) FROM \`$project\`.\`region-$loc\`.INFORMATION_SCHEMA.ROUTINES) AS r" 2> "$ERR")" || {
      # stderr is kept apart so warnings can't break the JSON; on failure look at both
      # (bq prints most errors to stdout) and pull out the missing permission names if any.
      msg="$(printf '%s\n' "$counts"; cat "$ERR")"
      perms="$(printf '%s' "$msg" | tr -d '\n' | grep -oE "bigquery\.[a-z]+\.[a-zA-Z]+" | sort -u | paste -sd, - || true)"
      if [ -n "$perms" ]; then reason="missing $perms"; else reason="$(printf '%s' "$msg" | grep -m1 . || true)"; fi
      echo "[WARN] cannot count objects in $project:$loc: ${reason:-see bq error} - skipped" >&2
      failed=1
      continue
    }
    t="$(printf '%s' "$counts" | jq -r '.[0].t')"
    r="$(printf '%s' "$counts" | jq -r '.[0].r')"
    if [ "$((t + r))" -gt 0 ]; then
      echo "  $project:$loc  ($datasets datasets, $t tables/views, $r routines)" >&2
      echo "$project:$loc"
    else
      echo "  $project:$loc  ($datasets datasets, no tables/views or routines) - skipped" >&2
    fi
  done
done
exit "$failed"
