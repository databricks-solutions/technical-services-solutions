#!/usr/bin/env bash
# Export BigQuery DDL: one UTF-8 .sql file per object.
# Usage: ./bq_export_ddl.sh <output_dir> <project:region> [<project:region> ...]
# Example: ./bq_export_ddl.sh bq_export my-proj:us my-proj:europe-west2
# A pair that can't be read is reported and skipped; the script then exits with code 1.
set -euo pipefail

OUT="${1:?output dir required}"; shift
[ $# -gt 0 ] || { echo "Give at least one project:region pair" >&2; exit 1; }
command -v bq >/dev/null || { echo "bq CLI not found" >&2; exit 1; }
command -v jq >/dev/null || { echo "jq not found" >&2; exit 1; }
export PYTHONIOENCODING=utf-8   # bq is Python: always emit UTF-8 (matters in Git Bash / C locale)

TMP="$(mktemp)"; ERR="$(mktemp)"; REC="$(mktemp)"; NEW="$(mktemp)"; SEEN="$(mktemp)"
trap 'rm -f "$TMP" "$ERR" "$REC" "$NEW" "$SEEN"' EXIT
echo '{"assigned":{},"used":{}}' > "$SEEN"   # file names used so far in this run (see write_rows)
total=0
failed=0

# $1 project, $2 region, $3 SQL -> JSON in $TMP (stderr kept apart so warnings can't break the JSON).
# On failure prints the missing permissions (if any) and the full bq message, and returns 1.
run_query() {
  if bq query --project_id="$1" --location="$2" --nouse_legacy_sql \
       --format=json --max_rows=1000000 --quiet "$3" > "$TMP" 2> "$ERR"; then
    return 0
  fi
  # bq prints most errors to stdout and wraps long ones across lines.
  local perms
  perms="$(cat "$TMP" "$ERR" | tr -d '\n' | grep -oE "bigquery\.[a-z]+\.[a-zA-Z]+" | sort -u | paste -sd, - || true)"
  echo "  [ERROR] query failed for $1:$2${perms:+ (missing $perms)} - skipped" >&2
  cat "$TMP" "$ERR" | sed 's/^/    /' >&2
  failed=1
  return 1
}

# jq builds every file path in one pass and emits NUL-separated records
#   <relative path> \0 <dataset.object> \0 <"1" if renamed for a case clash> \0 <ddl> \0
# so bash writes each file with builtins only (no per-object processes).
#   type: lowercase, spaces -> underscores ("BASE TABLE" -> "base_table")
#   safe: characters unsafe in file names -> "_"
#   Names that differ only in case (Orders / orders) would overwrite each other on
#   case-insensitive file systems (macOS, Windows): the 2nd, 3rd ... get "__2", "__3" ...
#   $SEEN carries the names already used across ALL queries of this run, so a clash between
#   regions (dataset Sales in US, sales in EU) is caught too. A path seen before with the exact
#   same case (a replicated dataset, listed in both regions) keeps its earlier name.
write_rows() {  # $1 project
  local project="$1" path label renamed ddl dir last="" n=0
  jq --arg p "$project" --slurpfile seen "$SEEN" '
    def safe: gsub("[/\\\\:*?\"<>|]"; "_");
    [ .[] | {
        path: "\($p | safe)/\(.ds | safe)/\(.type | ascii_downcase | gsub(" "; "_"))/\(.name | safe).sql",
        label: "\(.ds).\(.name)",
        ddl: (.ddl // "")
    } ]
    | sort_by(.path)
    | reduce .[] as $it ({st: $seen[0], rows: []};
        (.st.assigned[$it.path] // (. as $s | first(range(1; infinite) as $k
            | (if $k == 1 then $it.path else ($it.path | sub("\\.sql$"; "__\($k).sql")) end)
            | select($s.st.used[ascii_downcase] | not)))) as $f
        | .st.assigned[$it.path] = $f
        | .st.used[$f | ascii_downcase] = true
        | .rows += [$it + {path: $f, renamed: (if $f == $it.path then "" else "1" end)}])' "$TMP" > "$NEW"
  jq -c '.st' "$NEW" > "$SEEN"
  jq -j '.rows[] | "\(.path)\u0000\(.label)\u0000\(.renamed)\u0000\(.ddl)\u0000"' "$NEW" > "$REC"

  # Read from a regular file (not a pipe) so bash reads in blocks, not byte by byte.
  while IFS= read -r -d '' path && IFS= read -r -d '' label && IFS= read -r -d '' renamed \
        && IFS= read -r -d '' ddl; do
    [ -n "$ddl" ] || { echo "  [WARN] no DDL for $label" >&2; continue; }
    [ -z "$renamed" ] || echo "  [WARN] name differs only in case from another object: $label -> $path" >&2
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
  [ "$project" != "$pair" ] && [ -n "$project" ] && [ -n "$region" ] || {
    echo "Bad pair '$pair' (expected project:region)" >&2; exit 1; }
  echo "== $project / $region"

  echo " tables & views"
  if run_query "$project" "$region" "
    SELECT table_schema AS ds, table_type AS type, table_name AS name, ddl
    FROM \`$project\`.\`region-$region\`.INFORMATION_SCHEMA.TABLES
    ORDER BY ds, name"; then
    write_rows "$project"
  fi

  echo " routines"
  if run_query "$project" "$region" "
    SELECT routine_schema AS ds, routine_type AS type, routine_name AS name, ddl
    FROM \`$project\`.\`region-$region\`.INFORMATION_SCHEMA.ROUTINES
    ORDER BY ds, name"; then
    write_rows "$project"
  fi
done

echo "Done: $total files in $OUT"
[ "$failed" -eq 0 ] || echo "Some queries failed (see [ERROR] above); their objects were not exported." >&2
exit "$failed"
