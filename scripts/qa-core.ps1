# Core store, API route handler, and RBAC transition enforcement for Task 04 QA Demo.
Set-StrictMode -Version Latest

function Test-IsoDate {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $false }
    if ($Value -notmatch '^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})?)?$') { return $false }
    try { [void][DateTimeOffset]::Parse($Value, [System.Globalization.CultureInfo]::InvariantCulture); return $true }
    catch { return $false }
}

function New-DemoStore {
    param(
        [string]$BaselineJsonPath,
        [string]$PracticeCsvPath
    )
    $store = New-Object System.Collections.Generic.List[object]

    if (Test-Path $BaselineJsonPath) {
        $items = Get-Content -Path $BaselineJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($r in $items) {
            $isIso = if ($r.PSObject.Properties["submitted_date_is_iso"]) { [bool]$r.submitted_date_is_iso } else { Test-IsoDate -Value ([string]$r.submitted_date) }
            $hist = if ($r.PSObject.Properties["status_history"]) { @($r.status_history) } else { @() }
            $store.Add([PSCustomObject]@{
                application_id        = [string]$r.application_id
                role                  = [string]$r.role
                status                = [string]$r.status
                submitted_date        = [string]$r.submitted_date
                reviewer_role         = [string]$r.reviewer_role
                submitted_date_is_iso = $isIso
                status_history        = $hist
            })
        }
    } else {
        $rows = @(Import-Csv -Path $PracticeCsvPath)
        foreach ($r in $rows) {
            $isIso = Test-IsoDate -Value ([string]$r.submitted_date)
            $store.Add([PSCustomObject]@{
                application_id        = [string]$r.application_id
                role                  = [string]$r.role
                status                = [string]$r.status
                submitted_date        = [string]$r.submitted_date
                reviewer_role         = [string]$r.reviewer_role
                submitted_date_is_iso = $isIso
                status_history        = @(
                    [PSCustomObject]@{
                        from_status   = $null
                        to_status     = [string]$r.status
                        actor_role    = [string]$r.role
                        reason        = "Loaded from practice-data.csv"
                        timestamp_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
                    }
                )
            })
        }
    }
    return ,$store
}

function Invoke-DemoRoute {
    param(
        [string]$Method,
        [string]$Path,
        [hashtable]$Query,
        [string]$Body,
        [System.Collections.Generic.List[object]]$Store
    )
    $Method = $Method.ToUpperInvariant()

    if ($Method -eq "GET" -and $Path -eq "/api/health") {
        return [PSCustomObject]@{
            status_code = 200
            body = [PSCustomObject]@{ service = "SWYNEX Task 04 QA & Demo Portal"; status = "ok"; record_count = $Store.Count }
        }
    }

    if ($Method -eq "GET" -and $Path -eq "/api/applications") {
        $st = if ($Query.ContainsKey("status")) { [string]$Query["status"] } else { "" }
        $rl = if ($Query.ContainsKey("role")) { [string]$Query["role"] } else { "" }
        $rv = if ($Query.ContainsKey("reviewer_role")) { [string]$Query["reviewer_role"] } else { "" }
        $q  = if ($Query.ContainsKey("search")) { ([string]$Query["search"]).Trim().ToLowerInvariant() } else { "" }

        if (-not [string]::IsNullOrWhiteSpace($st) -and (@("pending","open","closed") -notcontains $st)) {
            return [PSCustomObject]@{ status_code = 400; body = [PSCustomObject]@{ error = "Invalid status filter '$st': must be pending, open, or closed." } }
        }
        if (-not [string]::IsNullOrWhiteSpace($rl) -and (@("owner","agent","requester") -notcontains $rl)) {
            return [PSCustomObject]@{ status_code = 400; body = [PSCustomObject]@{ error = "Invalid role filter '$rl'." } }
        }
        if (-not [string]::IsNullOrWhiteSpace($rv) -and (@("recruiter","viewer") -notcontains $rv)) {
            return [PSCustomObject]@{ status_code = 400; body = [PSCustomObject]@{ error = "Invalid reviewer_role filter '$rv'." } }
        }

        $items = @($Store.ToArray())
        if (-not [string]::IsNullOrWhiteSpace($st)) { $items = @($items | Where-Object { $_.status -eq $st }) }
        if (-not [string]::IsNullOrWhiteSpace($rl)) { $items = @($items | Where-Object { $_.role -eq $rl }) }
        if (-not [string]::IsNullOrWhiteSpace($rv)) { $items = @($items | Where-Object { $_.reviewer_role -eq $rv }) }
        if (-not [string]::IsNullOrWhiteSpace($q))  { $items = @($items | Where-Object { $_.application_id.ToLowerInvariant().Contains($q) }) }

        return [PSCustomObject]@{
            status_code = 200
            body = [PSCustomObject]@{ count = $items.Count; data = @($items) }
        }
    }

    if ($Method -eq "PATCH" -and $Path -match '^/api/applications/([^/]+)/status$') {
        $targetId = $Matches[1]
        $rec = @($Store.ToArray()) | Where-Object { $_.application_id -eq $targetId } | Select-Object -First 1
        if (-not $rec) {
            return [PSCustomObject]@{ status_code = 404; body = [PSCustomObject]@{ error = "Application '$targetId' not found." } }
        }
        if ([string]::IsNullOrWhiteSpace($Body)) {
            return [PSCustomObject]@{ status_code = 400; body = [PSCustomObject]@{ error = "Empty request body." } }
        }
        $p = $Body | ConvertFrom-Json
        $newStatus = if ($p.PSObject.Properties["status"]) { [string]$p.status } else { "" }
        $actorRole = if ($p.PSObject.Properties["actor_role"]) { [string]$p.actor_role } else { "" }
        $reason    = if ($p.PSObject.Properties["reason"]) { [string]$p.reason } else { "" }

        if (@("pending","open","closed") -notcontains $newStatus) {
            return [PSCustomObject]@{ status_code = 400; body = [PSCustomObject]@{ error = "Missing or invalid status '$newStatus'." } }
        }
        if (@("requester","agent","owner","recruiter","viewer") -notcontains $actorRole) {
            return [PSCustomObject]@{ status_code = 400; body = [PSCustomObject]@{ error = "Missing or invalid actor_role '$actorRole'." } }
        }
        if ($actorRole -eq "viewer") {
            return [PSCustomObject]@{ status_code = 403; body = [PSCustomObject]@{ error = "Forbidden: viewer role is read-only." } }
        }
        $fromStatus = $rec.status
        if ($fromStatus -eq $newStatus) {
            return [PSCustomObject]@{ status_code = 400; body = [PSCustomObject]@{ error = "Invalid self-transition: '$targetId' is already '$fromStatus'." } }
        }
        if ($fromStatus -eq "closed" -and $newStatus -eq "pending") {
            return [PSCustomObject]@{ status_code = 403; body = [PSCustomObject]@{ error = "Forbidden: prohibited transition closed -> pending." } }
        }
        $rules = @{
            "pending->open"   = @{ actors = @("recruiter","owner"); needsReason = $false }
            "pending->closed" = @{ actors = @("requester","agent","owner","recruiter"); needsReason = $false }
            "open->pending"   = @{ actors = @("recruiter","owner"); needsReason = $true }
            "open->closed"    = @{ actors = @("requester","owner","recruiter"); needsReason = $false }
            "closed->open"    = @{ actors = @("owner"); needsReason = $true }
        }
        $rule = $rules["$fromStatus->$newStatus"]
        if (-not ($rule.actors -contains $actorRole)) {
            return [PSCustomObject]@{ status_code = 403; body = [PSCustomObject]@{ error = "Forbidden: '$actorRole' cannot perform $fromStatus -> $newStatus." } }
        }
        if ($rule.needsReason -and [string]::IsNullOrWhiteSpace($reason)) {
            return [PSCustomObject]@{ status_code = 400; body = [PSCustomObject]@{ error = "Audit reason is required for $fromStatus -> $newStatus." } }
        }

        $entry = [PSCustomObject]@{
            from_status   = $fromStatus
            to_status     = $newStatus
            actor_role    = $actorRole
            reason        = $reason
            timestamp_utc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
        }
        $rec.status = $newStatus
        $rec.status_history = @($rec.status_history) + @($entry)
        return [PSCustomObject]@{
            status_code = 200
            body = [PSCustomObject]@{ message = "Status updated: $fromStatus -> $newStatus"; transition = $entry; data = $rec }
        }
    }

    return [PSCustomObject]@{ status_code = 404; body = [PSCustomObject]@{ error = "Not found: $Method $Path" } }
}
