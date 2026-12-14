<#
.SYNOPSIS
  List the BigQuery project:region pairs to pass to bq_export_ddl.ps1 (and the Lakebridge Profiler).

.DESCRIPTION
  PowerShell version of bq_list_pairs.sh. Finds every dataset location in the given projects,
  counts the tables/views and routines there, and outputs one "project:region" pair per location
  that holds at least one code object. Locations whose datasets are all empty are skipped.

  Only the pairs go to the output (pipeline); counts, skipped locations and [WARN] lines
  are written to stderr, as in the bash version. Exits with code 1 if any project or location can't be read.

.EXAMPLE
  .\bq_list_pairs.ps1 my-proj, other-proj          # specific projects
.EXAMPLE
  .\bq_list_pairs.ps1                              # current gcloud project
.EXAMPLE
  .\bq_list_pairs.ps1 -All                         # every project your account can see in BigQuery
.EXAMPLE
  $pairs = .\bq_list_pairs.ps1 -All
  .\bq_export_ddl.ps1 -OutputDir bq_export -Pairs $pairs

.NOTES
  Requires the Google Cloud CLI (bq, gcloud) signed in. Works on Windows PowerShell 5.1 and PowerShell 7+.
#>
param(
    [Parameter(Position = 0)][string[]]$Projects,
    [switch]$All
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command bq -ErrorAction SilentlyContinue)) {
    Write-Error 'bq CLI not found. Install the Google Cloud CLI.'
}

# Decode bq's output as UTF-8 (Windows defaults to the OEM code page).
$prevEncoding = [Console]::OutputEncoding
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# Run bq; return @{ Ok; Text }. stderr is merged so error details are kept (bq prints most errors to stdout).
function Invoke-Bq([string[]]$BqArgs) {
    $ErrorActionPreference = 'Continue'   # native stderr must not become a terminating error in 5.1
    $out = & bq @BqArgs 2>&1 | ForEach-Object { "$_" }
    return @{ Ok = ($LASTEXITCODE -eq 0); Text = (@($out) -join "`n") }
}

# Progress/summary lines go to stderr (like bq_list_pairs.sh), so only pairs reach the output,
# whether the script is called from PowerShell or from another shell.
function Write-Info([string]$msg) { [Console]::Error.WriteLine($msg) }

function ConvertFrom-BqJson([string]$text) {
    $t = $text.Trim()
    if (-not $t) { return @() }
    return @($t | ConvertFrom-Json)
}

function Get-OrdinalSorted([string[]]$items) {
    $a = [string[]]@($items | Select-Object -Unique)
    [Array]::Sort($a, [StringComparer]::Ordinal)
    return $a
}

$failed = $false
try {
    if ($All) {
        # Every project visible to the signed-in account in BigQuery (same list as the Console's project picker).
        $res = Invoke-Bq @('ls', '--projects', '--format=json', '--max_results=100000')
        if (-not $res.Ok) { throw "Cannot list projects: $($res.Text)" }
        $Projects = @(ConvertFrom-BqJson $res.Text | ForEach-Object { $_.projectReference.projectId })
        if ($Projects.Count -eq 0) { throw 'No projects visible to this account in BigQuery' }
        Write-Info "Projects: $($Projects.Count)"
    }
    elseif (-not $Projects) {
        $ErrorActionPreference = 'Continue'
        $current = (& gcloud config get-value project 2>$null | Select-Object -First 1)
        $ErrorActionPreference = 'Stop'
        if (-not $current) { throw 'Give a project ID, or set one with: gcloud config set project <id>' }
        $Projects = @("$current".Trim())
    }

    foreach ($project in $Projects) {
        # 1. Dataset locations.
        $res = Invoke-Bq @('ls', "--project_id=$project", '--datasets', '--format=json', '--max_results=100000')
        if (-not $res.Ok) {
            Write-Info "[WARN] cannot list datasets in $project (check the project ID and bigquery.datasets.get)"
            $failed = $true
            continue
        }
        $datasets = @(ConvertFrom-BqJson $res.Text)
        if ($datasets.Count -eq 0) {
            Write-Info "[WARN] no datasets in $project"
            continue
        }
        $locations = Get-OrdinalSorted @($datasets | ForEach-Object { $_.location.ToLowerInvariant() })

        # 2. Keep only locations with code objects (tables/views or routines).
        foreach ($loc in $locations) {
            $nDatasets = @($datasets | Where-Object { $_.location.ToLowerInvariant() -eq $loc }).Count
            # Single-line SQL: multi-line arguments are unreliable through bq.cmd on Windows.
            $sql = "SELECT (SELECT COUNT(*) FROM ``$project``.``region-$loc``.INFORMATION_SCHEMA.TABLES) AS t, " +
                   "(SELECT COUNT(*) FROM ``$project``.``region-$loc``.INFORMATION_SCHEMA.ROUTINES) AS r"
            $res = Invoke-Bq @('query', "--project_id=$project", "--location=$loc", '--nouse_legacy_sql',
                               '--format=json', '--quiet', $sql)
            if (-not $res.Ok) {
                # bq wraps long errors across lines; pull out the missing permission names if any.
                $flat = $res.Text -replace "`n", ''
                $perms = Get-OrdinalSorted @([regex]::Matches($flat, 'bigquery\.[a-z]+\.[a-zA-Z]+') | ForEach-Object { $_.Value })
                if ($perms.Count -gt 0) { $reason = 'missing ' + ($perms -join ',') }
                else { $reason = ($res.Text -split "`n")[0] }
                if (-not $reason) { $reason = 'see bq error' }
                Write-Info "[WARN] cannot count objects in ${project}:${loc}: $reason - skipped"
                $failed = $true
                continue
            }
            $c = (ConvertFrom-BqJson $res.Text)[0]
            $t = [int64]$c.t; $r = [int64]$c.r
            if (($t + $r) -gt 0) {
                Write-Info "  ${project}:${loc}  ($nDatasets datasets, $t tables/views, $r routines)"
                Write-Output "${project}:${loc}"
            }
            else {
                Write-Info "  ${project}:${loc}  ($nDatasets datasets, no tables/views or routines) - skipped"
            }
        }
    }
}
finally {
    [Console]::OutputEncoding = $prevEncoding
}

if ($failed) { exit 1 }
