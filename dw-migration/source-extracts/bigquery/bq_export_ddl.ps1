<#
.SYNOPSIS
  Export BigQuery DDL: one UTF-8 .sql file per object.

.DESCRIPTION
  For each project:region pair, reads the region-level INFORMATION_SCHEMA.TABLES
  and INFORMATION_SCHEMA.ROUTINES and writes one UTF-8 (no BOM) .sql file per object:
    <OutputDir>/<project>/<dataset>/<object_type>/<object>.sql
  PowerShell version of bq_export_ddl.sh; produces identical output.

.EXAMPLE
  .\bq_export_ddl.ps1 -OutputDir bq_export -Pairs my-proj:us, my-proj:europe-west2

.NOTES
  Requires the Google Cloud CLI (bq) signed in. Works on Windows PowerShell 5.1 and PowerShell 7+.
#>
param(
    [Parameter(Mandatory = $true)][string]$OutputDir,
    [Parameter(Mandatory = $true)][string[]]$Pairs
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command bq -ErrorAction SilentlyContinue)) {
    Write-Error 'bq CLI not found. Install the Google Cloud CLI.'
}

# Decode bq's output as UTF-8 (Windows defaults to the OEM code page, which corrupts non-ASCII).
$prevEncoding = [Console]::OutputEncoding
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$total = 0

# Lowercase, spaces -> underscores ("BASE TABLE" -> "base_table").
function Get-Slug([string]$s) { return $s.ToLowerInvariant().Replace(' ', '_') }

# Replace characters that are unsafe in file names.
function Get-SafeName([string]$s) { return ($s -replace '[/\\:*?"<>|]', '_') }

function Invoke-BqQuery([string]$project, [string]$region, [string]$sql) {
    $out = & bq query "--project_id=$project" "--location=$region" --nouse_legacy_sql `
        --format=json --max_rows=1000000 --quiet $sql
    if ($LASTEXITCODE -ne 0) { throw "bq query failed for $project / $region (exit $LASTEXITCODE)" }
    $json = ($out -join "`n").Trim()
    if (-not $json) { return @() }
    return @($json | ConvertFrom-Json)
}

function Write-Rows([string]$project, $rows) {
    $n = 0
    foreach ($r in $rows) {
        if ([string]::IsNullOrEmpty($r.ddl)) {
            Write-Warning "no DDL for $($r.ds).$($r.name)"
            continue
        }
        $dir = Join-Path (Join-Path (Join-Path $OutputDir (Get-SafeName $project)) (Get-SafeName $r.ds)) (Get-Slug $r.type)
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $file = Join-Path $dir ((Get-SafeName $r.name) + '.sql')
        # Write UTF-8 without BOM, LF line endings as returned by BigQuery, trailing newline.
        [System.IO.File]::WriteAllText([System.IO.Path]::GetFullPath($file), $r.ddl + "`n", $utf8NoBom)
        $n++
    }
    Write-Host "  $n files"
    $script:total += $n
}

try {
    foreach ($pair in $Pairs) {
        $parts = $pair -split ':', 2
        if ($parts.Count -ne 2 -or -not $parts[0] -or -not $parts[1]) {
            throw "Bad pair '$pair' (expected project:region)"
        }
        $project, $region = $parts
        Write-Host "== $project / $region"

        # Single-line SQL: multi-line arguments are unreliable through bq.cmd on Windows.
        Write-Host ' tables & views'
        $sql = 'SELECT table_schema AS ds, table_type AS type, table_name AS name, ddl ' +
               "FROM ``$project``.``region-$region``.INFORMATION_SCHEMA.TABLES ORDER BY ds, name"
        Write-Rows $project (Invoke-BqQuery $project $region $sql)

        Write-Host ' routines'
        $sql = 'SELECT routine_schema AS ds, routine_type AS type, routine_name AS name, ddl ' +
               "FROM ``$project``.``region-$region``.INFORMATION_SCHEMA.ROUTINES ORDER BY ds, name"
        Write-Rows $project (Invoke-BqQuery $project $region $sql)
    }
    Write-Host "Done: $total files in $OutputDir"
}
finally {
    [Console]::OutputEncoding = $prevEncoding
}
