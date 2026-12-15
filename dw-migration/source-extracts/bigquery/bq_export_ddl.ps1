<#
.SYNOPSIS
  Export BigQuery DDL: one UTF-8 .sql file per object.

.DESCRIPTION
  For each project:region pair, reads the region-level INFORMATION_SCHEMA.TABLES
  and INFORMATION_SCHEMA.ROUTINES and writes one UTF-8 (no BOM) .sql file per object:
    <OutputDir>/<project>/<dataset>/<object_type>/<object>.sql
  PowerShell version of bq_export_ddl.sh; produces identical output.

  A pair that can't be read is reported ([ERROR] with the missing permissions and the bq
  message) and skipped; the script then exits with code 1.

.EXAMPLE
  .\bq_export_ddl.ps1 -OutputDir bq_export -Pairs my-proj:us, my-proj:europe-west2

.NOTES
  Requires the Google Cloud CLI (bq) signed in. Works on Windows PowerShell 5.1 and PowerShell 7+.
#>
param(
    [Parameter(Mandatory = $true)][string]$OutputDir,
    [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Pairs
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command bq -ErrorAction SilentlyContinue)) {
    Write-Error 'bq CLI not found. Install the Google Cloud CLI.'
}
$Pairs = @($Pairs | Where-Object { "$_".Trim() } | ForEach-Object { "$_".Trim() })
if ($Pairs.Count -eq 0) {
    Write-Error 'No project:region pairs given (did bq_list_pairs.ps1 find any? see its warnings).'
}

# Absolute path, resolved against the PowerShell location: .NET's GetFullPath would use the
# process directory instead, which differs after a `cd` in the session.
$OutputDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDir)

# Decode bq's output as UTF-8 (Windows defaults to the OEM code page, which corrupts non-ASCII).
$prevEncoding = [Console]::OutputEncoding
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
# ... and make bq (a Python program) write UTF-8: on Windows it otherwise uses the ANSI code page
# (e.g. Windows-1252) and replaces every other character (Korean, em dash, ...) with U+FFFD.
$prevPyIoEncoding = $env:PYTHONIOENCODING
$env:PYTHONIOENCODING = 'utf-8'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$total = 0
$failed = $false
# File names used so far in this run (see Write-Rows). Ordinal = case-sensitive, unlike @{}.
$assigned = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([StringComparer]::Ordinal)
$used = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)

# Lowercase, spaces -> underscores ("BASE TABLE" -> "base_table").
function Get-Slug([string]$s) { return $s.ToLowerInvariant().Replace(' ', '_') }

# Replace characters that are unsafe in file names.
function Get-SafeName([string]$s) { return ($s -replace '[/\\:*?"<>|]', '_') }

# ASCII-only lowercase, same as jq's ascii_downcase in the bash version (keeps output identical).
function Get-AsciiLower([string]$s) {
    $c = $s.ToCharArray()
    for ($i = 0; $i -lt $c.Length; $i++) { if ($c[$i] -ge 'A' -and $c[$i] -le 'Z') { $c[$i] = [char]([int]$c[$i] + 32) } }
    return -join $c
}

# Run bq; return @{ Ok; Out; Err }. stdout and stderr are kept apart so stderr warnings
# can't break the JSON; both are kept for error messages (bq prints most errors to stdout).
function Invoke-Bq([string[]]$BqArgs) {
    $ErrorActionPreference = 'Continue'   # native stderr must not become a terminating error in 5.1
    $all = @(& bq @BqArgs 2>&1)
    $ok = ($LASTEXITCODE -eq 0)
    $out = @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } | ForEach-Object { "$_" })
    $err = @($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] } | ForEach-Object { $_.Exception.Message })
    return @{ Ok = $ok; Out = ($out -join "`n"); Err = ($err -join "`n") }
}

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
        $rows = $s.DeserializeObject($t)   # object[] of dictionaries; $r.ddl still works
    }
    return $rows   # unrolled; callers wrap in @(...)
}

function Invoke-BqQuery([string]$project, [string]$region, [string]$sql) {
    $res = Invoke-Bq @('query', "--project_id=$project", "--location=$region", '--nouse_legacy_sql',
                       '--format=json', '--max_rows=1000000', '--quiet', $sql)
    if (-not $res.Ok) {
        # bq wraps long errors across lines; pull out the missing permission names if any.
        $text = ($res.Out + "`n" + $res.Err).Trim()
        $flat = $text -replace "`r?`n", ''
        $perms = [string[]]@([regex]::Matches($flat, 'bigquery\.[a-z]+\.[a-zA-Z]+') | ForEach-Object { $_.Value } | Select-Object -Unique)
        [Array]::Sort($perms, [StringComparer]::Ordinal)
        $missing = if ($perms.Count -gt 0) { ' (missing ' + ($perms -join ',') + ')' } else { '' }
        [Console]::Error.WriteLine("  [ERROR] query failed for ${project}:${region}$missing - skipped")
        foreach ($line in ($text -split "`r?`n")) { [Console]::Error.WriteLine("    $line") }
        $script:failed = $true
        return $null
    }
    return , @(ConvertFrom-BqJson $res.Out)
}

function Write-Rows([string]$project, $rows) {
    # Build every relative path first, as the bash version does with jq.
    $items = foreach ($r in $rows) {
        $rel = (Get-SafeName $project) + '/' + (Get-SafeName $r.ds) + '/' + (Get-Slug $r.type) + '/' + (Get-SafeName $r.name) + '.sql'
        [pscustomobject]@{ Path = $rel; Label = "$($r.ds).$($r.name)"; Ddl = [string]$r.ddl; Renamed = $false }
    }
    # Names that differ only in case (Orders / orders) would overwrite each other on
    # case-insensitive file systems (macOS, Windows): the 2nd, 3rd ... get "__2", "__3" ...
    # $script:assigned / $script:used span ALL queries of this run, so a clash between regions
    # (dataset Sales in US, sales in EU) is caught too. A path seen before with the exact same
    # case (a replicated dataset, listed in both regions) keeps its earlier name.
    $items = [object[]]@($items)
    [Array]::Sort([string[]]@($items | ForEach-Object { $_.Path }), $items, [StringComparer]::Ordinal)
    foreach ($it in $items) {
        if ($script:assigned.ContainsKey($it.Path)) {
            $final = $script:assigned[$it.Path]
        }
        else {
            $final = $it.Path
            $k = 1
            while ($script:used.Contains((Get-AsciiLower $final))) {
                $k++
                $final = $it.Path -replace '\.sql$', "__$k.sql"
            }
            $script:assigned[$it.Path] = $final
            [void]$script:used.Add((Get-AsciiLower $final))
        }
        if ($final -cne $it.Path) { $it.Path = $final; $it.Renamed = $true }
    }

    $n = 0
    foreach ($it in @($items)) {
        if ([string]::IsNullOrEmpty($it.Ddl)) {
            [Console]::Error.WriteLine("  [WARN] no DDL for $($it.Label)")
            continue
        }
        if ($it.Renamed) {
            [Console]::Error.WriteLine("  [WARN] name differs only in case from another object: $($it.Label) -> $($it.Path)")
        }
        $file = Join-Path $OutputDir $it.Path
        [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($file))
        # Write UTF-8 without BOM, LF line endings as returned by BigQuery, trailing newline.
        [System.IO.File]::WriteAllText($file, $it.Ddl + "`n", $utf8NoBom)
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
        $rows = Invoke-BqQuery $project $region $sql
        if ($null -ne $rows) { Write-Rows $project $rows }

        Write-Host ' routines'
        $sql = 'SELECT routine_schema AS ds, routine_type AS type, routine_name AS name, ddl ' +
               "FROM ``$project``.``region-$region``.INFORMATION_SCHEMA.ROUTINES ORDER BY ds, name"
        $rows = Invoke-BqQuery $project $region $sql
        if ($null -ne $rows) { Write-Rows $project $rows }
    }
    Write-Host "Done: $total files in $OutputDir"
    if ($failed) {
        [Console]::Error.WriteLine('Some queries failed (see [ERROR] above); their objects were not exported.')
    }
}
finally {
    [Console]::OutputEncoding = $prevEncoding
    $env:PYTHONIOENCODING = $prevPyIoEncoding
}

if ($failed) { exit 1 }
