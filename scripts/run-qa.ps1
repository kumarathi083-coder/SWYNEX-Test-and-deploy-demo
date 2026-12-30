<#
.SYNOPSIS
    Runs all 11 synthetic QA test cases (grouped into T01-T06) before demo deployment
    and writes output/*, validation/*, and qa/qa-summary.json.
#>
Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "qa-core.ps1")

$BaselineJson = Join-Path $RepoRoot "data\baseline\task03-working-output.json"
$PracticeCsv  = Join-Path $RepoRoot "data\original\practice-data.csv"
$CasesPath    = Join-Path $RepoRoot "data\synthetic\synthetic-qa-cases.json"
$OutputDir    = Join-Path $RepoRoot "output"
$ValDir       = Join-Path $RepoRoot "validation"
$QaDir        = Join-Path $RepoRoot "qa"

New-Item -ItemType Directory -Path $OutputDir, $ValDir, $QaDir -Force | Out-Null

$Store = New-DemoStore -BaselineJsonPath $BaselineJson -PracticeCsvPath $PracticeCsv
$CasesFile = Get-Content -Path $CasesPath -Raw -Encoding UTF8 | ConvertFrom-Json
$AllCases = $CasesFile.cases

$Log = New-Object System.Collections.Generic.List[string]
$Log.Add("=== SWYNEX Task 04 QA & Demo Readiness Test Log ===")
$Log.Add("Run Timestamp (UTC): $((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'))")
$Log.Add("Baseline records loaded: $($Store.Count)")
$Log.Add("")

$CaseResults = New-Object System.Collections.Generic.List[object]

foreach ($c in $AllCases) {
    $rawPath = [string]$c.path
    $query = @{}
    if ($rawPath.Contains("?")) {
        $parts = $rawPath.Split("?", 2)
        $routePath = $parts[0]
        foreach ($pair in $parts[1].Split("&")) {
            $kv = $pair.Split("=", 2)
            if ($kv.Count -eq 2) { $query[$kv[0]] = $kv[1] }
        }
    } else {
        $routePath = $rawPath
    }

    $rawBody = ""
    if ($null -ne $c.payload) {
        if ($c.payload -is [string]) { $rawBody = $c.payload }
        else { $rawBody = $c.payload | ConvertTo-Json -Compress }
    }

    $res = Invoke-DemoRoute -Method $c.method -Path $routePath -Query $query -Body $rawBody -Store $Store
    $passed = ($res.status_code -eq [int]$c.expected_http)
    $detail = if ($res.body.PSObject.Properties["error"]) { [string]$res.body.error }
              elseif ($res.body.PSObject.Properties["message"]) { [string]$res.body.message }
              elseif ($res.body.PSObject.Properties["count"]) { "count=$($res.body.count)" }
              else { "ok" }

    $CaseResults.Add([PSCustomObject]@{
        qa_id         = [string]$c.id
        group         = [string]$c.group
        label         = [string]$c.label
        method        = [string]$c.method
        path          = [string]$c.path
        expected_http = [int]$c.expected_http
        observed_http = [int]$res.status_code
        detail        = $detail
        pass_fail     = if ($passed) { "PASS" } else { "FAIL" }
    })

    $Log.Add("[$($c.id) / $($c.group)] $($c.label) -> $(if ($passed) { 'PASS' } else { 'FAIL' })")
    $Log.Add("  Expected HTTP: $($c.expected_http) | Observed HTTP: $($res.status_code) | Detail: $detail")
}

$GroupNames = [ordered]@{
    "T01" = "Normal input (baseline list & filter)"
    "T02" = "Missing or empty input"
    "T03" = "Constraint violation (invalid filter)"
    "T04" = "Invalid state transitions"
    "T05" = "Unauthorized access (RBAC)"
    "T06" = "Mandatory audit reason guard"
}

$ValidationRows = New-Object System.Collections.Generic.List[object]
foreach ($g in $GroupNames.Keys) {
    $grp = @($CaseResults.ToArray() | Where-Object { $_.group -eq $g })
    $allPass = (@($grp | Where-Object { $_.pass_fail -ne "PASS" }).Count -eq 0)
    $exp = ($grp | ForEach-Object { "$($_.qa_id): HTTP $($_.expected_http)" }) -join "; "
    $obs = ($grp | ForEach-Object { "$($_.qa_id): HTTP $($_.observed_http) ($($_.detail))" }) -join "; "
    $ValidationRows.Add([PSCustomObject]@{
        test_id   = $g
        test_case = $GroupNames[$g]
        expected  = $exp
        observed  = $obs
        pass_fail = if ($allPass) { "PASS" } else { "FAIL" }
        evidence  = "data/synthetic/synthetic-qa-cases.json; validation/test-evidence.log [$g]"
    })
}

$totalCases = $CaseResults.Count
$passedCases = @($CaseResults.ToArray() | Where-Object { $_.pass_fail -eq "PASS" }).Count
$failedCases = $totalCases - $passedCases
$ready = ($failedCases -eq 0)

$Summary = [PSCustomObject]@{
    generated_at_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    baseline_source  = "data/baseline/task03-working-output.json"
    record_count     = $Store.Count
    total_qa_cases   = $totalCases
    passed_cases     = $passedCases
    failed_cases     = $failedCases
    deploy_gate      = if ($ready) { "READY_FOR_DEMO" } else { "BLOCKED" }
    cases            = @($CaseResults.ToArray())
}

@($Store.ToArray()) | ConvertTo-Json -Depth 8 | Set-Content -Path (Join-Path $OutputDir "working-output.json") -Encoding UTF8
@($Store.ToArray()) | ForEach-Object {
    [PSCustomObject]@{
        application_id        = $_.application_id
        role                  = $_.role
        status                = $_.status
        submitted_date        = $_.submitted_date
        reviewer_role         = $_.reviewer_role
        submitted_date_is_iso = $_.submitted_date_is_iso
        history_count         = @($_.status_history).Count
    }
} | Export-Csv -Path (Join-Path $OutputDir "working-output.csv") -NoTypeInformation -Encoding UTF8

$Summary | ConvertTo-Json -Depth 6 | Set-Content -Path (Join-Path $QaDir "qa-summary.json") -Encoding UTF8
$ValidationRows | Export-Csv -Path (Join-Path $ValDir "validation-results.csv") -NoTypeInformation -Encoding UTF8
$Log | Set-Content -Path (Join-Path $ValDir "test-evidence.log") -Encoding UTF8

Write-Output "QA Gate: $($Summary.deploy_gate) ($passedCases/$totalCases passed)"
$ValidationRows | Format-Table test_id, test_case, pass_fail -AutoSize

if (-not $ready) { throw "$failedCases QA test(s) failed; demo deployment blocked." }
