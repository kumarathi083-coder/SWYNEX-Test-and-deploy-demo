<#
.SYNOPSIS
    Starts the SWYNEX Task 04 QA & Demo Portal on http://localhost:8083/.
#>
param([int]$Port = 8083)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RepoRoot = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot "qa-core.ps1")

$BaselineJson = Join-Path $RepoRoot "data\baseline\task03-working-output.json"
$PracticeCsv  = Join-Path $RepoRoot "data\original\practice-data.csv"
$IndexHtml    = Join-Path $RepoRoot "web\index.html"
$QaSummary    = Join-Path $RepoRoot "qa\qa-summary.json"
$ValCsv       = Join-Path $RepoRoot "validation\validation-results.csv"

$Store = New-DemoStore -BaselineJsonPath $BaselineJson -PracticeCsvPath $PracticeCsv
$Prefix = "http://localhost:$Port/"
$Listener = New-Object System.Net.HttpListener
$Listener.Prefixes.Add($Prefix)
$Listener.Start()

Write-Output "SWYNEX Task 04 QA & Demo Portal running at $Prefix (Loaded $($Store.Count) records)"
Write-Output "Press Ctrl+C to stop."

try {
    while ($Listener.IsListening) {
        $ctx = $Listener.GetContext()
        $req = $ctx.Request
        $res = $ctx.Response
        $path = $req.Url.AbsolutePath

        if ($req.HttpMethod -eq "GET" -and ($path -eq "/" -or $path -eq "/index.html")) {
            $bytes = [System.Text.Encoding]::UTF8.GetBytes((Get-Content -Path $IndexHtml -Raw -Encoding UTF8))
            $res.StatusCode = 200; $res.ContentType = "text/html; charset=utf-8"; $res.ContentLength64 = $bytes.Length
            $res.OutputStream.Write($bytes, 0, $bytes.Length); $res.OutputStream.Close(); continue
        }
        if ($req.HttpMethod -eq "GET" -and $path -eq "/api/qa-summary" -and (Test-Path $QaSummary)) {
            $bytes = [System.Text.Encoding]::UTF8.GetBytes((Get-Content -Path $QaSummary -Raw -Encoding UTF8))
            $res.StatusCode = 200; $res.ContentType = "application/json; charset=utf-8"; $res.ContentLength64 = $bytes.Length
            $res.OutputStream.Write($bytes, 0, $bytes.Length); $res.OutputStream.Close(); continue
        }
        if ($req.HttpMethod -eq "GET" -and $path -eq "/api/validation" -and (Test-Path $ValCsv)) {
            $json = @(Import-Csv -Path $ValCsv) | ConvertTo-Json -Depth 4
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
            $res.StatusCode = 200; $res.ContentType = "application/json; charset=utf-8"; $res.ContentLength64 = $bytes.Length
            $res.OutputStream.Write($bytes, 0, $bytes.Length); $res.OutputStream.Close(); continue
        }

        $query = @{}
        foreach ($k in $req.QueryString.AllKeys) { if ($k) { $query[$k] = $req.QueryString[$k] } }
        $rawBody = ""
        if ($req.HasEntityBody) {
            $rawBody = (New-Object System.IO.StreamReader($req.InputStream, $req.ContentEncoding)).ReadToEnd()
        }

        $out = Invoke-DemoRoute -Method $req.HttpMethod -Path $path -Query $query -Body $rawBody -Store $Store
        $bytes = [System.Text.Encoding]::UTF8.GetBytes(($out.body | ConvertTo-Json -Depth 8))
        $res.StatusCode = $out.status_code; $res.ContentType = "application/json; charset=utf-8"; $res.ContentLength64 = $bytes.Length
        $res.OutputStream.Write($bytes, 0, $bytes.Length); $res.OutputStream.Close()
    }
}
finally {
    $Listener.Stop()
    $Listener.Close()
}
