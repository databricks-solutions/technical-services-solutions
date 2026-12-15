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
# ... and make bq (a Python program) write UTF-8: on Windows it otherwise uses the ANSI code page
# (e.g. Windows-1252) and replaces every other character (Korean, em dash, ...) with U+FFFD.
$prevPyIoEncoding = $env:PYTHONIOENCODING
$env:PYTHONIOENCODING = 'utf-8'

# Run bq; return @{ Ok; Text; Err }. stdout (Text) and stderr (Err) are kept apart so stderr
# warnings can't break the JSON; both are used for error messages (bq prints most errors to stdout).
function Invoke-Bq([string[]]$BqArgs) {
    $ErrorActionPreference = 'Continue'   # native stderr must not become a terminating error in 5.1
    $all = @(& bq @BqArgs 2>&1)
    $ok = ($LASTEXITCODE -eq 0)
    $out = @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
    $err = @($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { $_.Exception.Message })
    return @{ Ok = $ok; Text = ($out -join "`n"); Err = ($err -join "`n") }
}

# Progress/summary lines go to stderr (like bq_list_pairs.sh), so only pairs reach the output,
# whether the script is called from PowerShell or from another shell.
function Write-Info([string]$msg) { [Console]::Error.WriteLine($msg) }

# Parse a bq JSON array. In Windows PowerShell 5.1, ConvertFrom-Json in a pipeline returns an
# array as a single object, so 5.1 uses JavaScriptSerializer (no input-size limit) instead.
function ConvertFrom-BqJson([string]$text) {
    $t = $text.Trim()
    if (-not $t) { return @() }
    if ($PSVersionTable.PSVersion.Major -ge 6) {
        $rows = $t | ConvertFrom-Json
    }
    else {
        Add-Type -AssemblyName System.Web.Extensions
        $s = New-Object System.Web.Script.Serialization.JavaScriptSerializer
        $s.MaxJsonLength = [int]::MaxValue
        $rows = $s.DeserializeObject($t)   # object[] of dictionaries; $_.location still works
    }
    return $rows   # unrolled; callers wrap in @(...)
}

function Get-OrdinalSorted([string[]]$items) {
    $a = [string[]]@($items | Select-Object -Unique)
    [Array]::Sort($a, [StringComparer]::Ordinal)
    return $a
}

# Why a bq call failed; bq prints most errors to stdout and wraps them at ~80 columns.
# Gives the missing permission names if any, else the first error-looking paragraph (so a gcloud
# WARNING on stderr isn't shown instead) joined into one line.
function Get-BqReason($res) {
    $msg = ($res.Text + "`n`n" + $res.Err).Trim()
    $flat = $msg -replace "`r?`n", ''
    $perms = Get-OrdinalSorted @([regex]::Matches($flat, 'bigquery\.[a-z]+\.[a-zA-Z]+') | ForEach-Object { $_.Value })
    if ($perms.Count -gt 0) { return 'missing ' + ($perms -join ',') }
    # paragraph = the matching line plus the lines after it, up to the next blank line
    $lines = @($msg -split "`r?`n")
    foreach ($re in @('error|denied|not found|invalid', '\S')) {
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match $re) {
                $para = @($lines[$i])
                for ($k = $i + 1; $k -lt $lines.Count -and $lines[$k].Trim(); $k++) { $para += $lines[$k] }
                return ($para -join ' ')
            }
        }
    }
    return 'see bq error'
}

$failed = $false
try {
    if ($All) {
        # Every project visible to the signed-in account in BigQuery (same list as the Console's project picker).
        $res = Invoke-Bq @('ls', '--projects', '--format=json', '--max_results=100000')
        if (-not $res.Ok) { throw "Cannot list projects: $(Get-BqReason $res)" }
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
            Write-Info "[WARN] cannot list datasets in ${project}: $(Get-BqReason $res) - skipped"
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
                Write-Info "[WARN] cannot count objects in ${project}:${loc}: $(Get-BqReason $res) - skipped"
                $failed = $true
                continue
            }
            $c = @(ConvertFrom-BqJson $res.Text)[0]   # @(): one row comes back as a single object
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
    $env:PYTHONIOENCODING = $prevPyIoEncoding
}

if ($failed) { exit 1 }
