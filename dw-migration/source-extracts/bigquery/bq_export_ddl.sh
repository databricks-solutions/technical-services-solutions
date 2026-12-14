#!/usr/bin/env bash
# Export BigQuery DDL: one UTF-8 .sql file per object.
# Usage: ./bq_export_ddl.sh <output_dir> <project:region> [<project:region> ...]
# Example: ./bq_export_ddl.sh bq_export my-proj:us my-proj:europe-west2
set -euo pipefail

OUT="${1:?output dir required}"; shift
[ $# -gt 0 ] || { echo "Give at least one project:region pair" >&2; exit 1; }
command -v bq >/dev/null || { echo "bq CLI not found" >&2; exit 1; }
command -v jq >/dev/null || { echo "jq not found" >&2; exit 1; }

TMP="$(mktemp)"; REC="$(mktemp)"; trap 'rm -f "$TMP" "$REC"' EXIT
total=0

run_query() {  # $1 project, $2 region, $3 SQL -> JSON in $TMP
  bq query --project_id="$1" --location="$2" --nouse_legacy_sql \
    --format=json --max_rows=1000000 --quiet "$3" > "$TMP"
}

# jq builds every file path in one pass and emits NUL-separated records
#   <relative path> \0 <dataset.object> \0 <ddl> \0
# so bash writes each file with builtins only (no per-object processes).
#   type: lowercase, spaces -> underscores ("BASE TABLE" -> "base_table")
#   safe: characters unsafe in file names -> "_"
write_rows() {  # $1 project
  local project="$1" path label ddl dir last="" n=0
  jq -j --arg p "$project" '
    def safe: gsub("[/\\\\:*?\"<>|]"; "_");
    [ .[] | {
        path: "\($p | safe)/\(.ds | safe)/\(.type | ascii_downcase | gsub(" "; "_"))/\(.name | safe).sql",
        label: "\(.ds).\(.name)",
        ddl: (.ddl // "")
    } ] | sort_by(.path) | .[]
    | "\(.path)\u0000\(.label)\u0000\(.ddl)\u0000"' "$TMP" > "$REC"

  # Read from a regular file (not a pipe) so bash reads in blocks, not byte by byte.
  while IFS= read -r -d '' path && IFS= read -r -d '' label && IFS= read -r -d '' ddl; do
    [ -n "$ddl" ] || { echo "  [WARN] no DDL for $label" >&2; continue; }
    dir="${path%/*}"
    [ "$dir" = "$last" ] || { mkdir -p "$OUT/$dir"; last="$dir"; }
    printf '%s\n' "$ddl" > "$OUT/$path"
    n=$((n + 1))
  done < "$REC"
  echo "  $n files"
  total=$((total + n))
}

for pair in "$@"; do
  project="${pair%%:*}"; region="${pair#*:}"
  [ "$project" != "$pair" ] || { echo "Bad pair '$pair' (expected project:region)" >&2; exit 1; }
  echo "== $project / $region"

  echo " tables & views"
  run_query "$project" "$region" "
    SELECT table_schema AS ds, table_type AS type, table_name AS name, ddl
    FROM \`$project\`.\`region-$region\`.INFORMATION_SCHEMA.TABLES
    ORDER BY ds, name"
  write_rows "$project"

  echo " routines"
  run_query "$project" "$region" "
    SELECT routine_schema AS ds, routine_type AS type, routine_name AS name, ddl
    FROM \`$project\`.\`region-$region\`.INFORMATION_SCHEMA.ROUTINES
    ORDER BY ds, name"
  write_rows "$project"
done

echo "Done: $total files in $OUT"
