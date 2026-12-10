<#
.SYNOPSIS
    PowerShell 7 version of traffic-check.py for the Ceilidh Tickets lab.

.DESCRIPTION
    Every interval: GET /zone (is the storefront up, which zone answered?) and
    POST /book (can a customer book?). Prints one line per tick, logs to CSV,
    and on Ctrl+C prints storefront and booking outages plus any DATA LOSS:
    if the ledger hands out a booking id it already confirmed, the bookings in
    between were lost in the failover.

    .\traffic-check.ps1 -BaseUrl http://203.0.113.10
    .\traffic-check.ps1 -BaseUrl http://203.0.113.10 -IntervalSeconds 1 -CsvPath drill-run1.csv
    .\traffic-check.ps1 -BaseUrl http://203.0.113.10 -NoBook
#>
param(
    [Parameter(Mandatory)] [string] $BaseUrl,
    [double] $IntervalSeconds = 1,
    [int]    $TimeoutSeconds = 3,
    [string] $CsvPath = ("traffic-{0:yyyyMMdd-HHmmss}.csv" -f (Get-Date)),
    [int]    $Count = 0,
    [switch] $NoBook
)

$base = $BaseUrl.TrimEnd('/') -replace '/zone$', ''

function ConvertFrom-Line([string] $text) {
    $result = @{}
    foreach ($part in ($text -split '\s+')) {
        if ($part -match '^([^=]+)=(.*)$') { $result[$Matches[1]] = $Matches[2] }
    }
    $result
}

$windows = @{ Storefront = [System.Collections.Generic.List[object]]::new(); Bookings = [System.Collections.Generic.List[object]]::new() }
$downSince = @{ Storefront = $null; Bookings = $null }
function Update-Outage([string] $name, [bool] $ok, [datetime] $when) {
    if (-not $ok) { if (-not $downSince[$name]) { $downSince[$name] = $when } }
    elseif ($downSince[$name]) { $windows[$name].Add(@($downSince[$name], $when)); $downSince[$name] = $null }
}

$highest = 0
$losses = [System.Collections.Generic.List[object]]::new()
$ledgerZones = [System.Collections.Generic.List[string]]::new()
$ticks = 0
"utc_time,web_ok,web_zone,booking_ok,booking_id,api_zone,ledger_zone,detail" | Set-Content -Path $CsvPath
Write-Host "Checking $base every ${IntervalSeconds}s. Ctrl+C to stop. Logging to $CsvPath"

try {
    while ($Count -eq 0 -or $ticks -lt $Count) {
        $ticks++
        $now = [datetime]::UtcNow
        $w = @{}; $webOk = $false
        try {
            $r = Invoke-WebRequest -Uri "$base/zone" -TimeoutSec $TimeoutSeconds -SkipHttpErrorCheck
            $webOk = ($r.StatusCode -eq 200); $w = ConvertFrom-Line $r.Content
        } catch { $w = @{ error = $_.Exception.GetType().Name } }
        Update-Outage 'Storefront' $webOk $now
        $line = "{0:HH:mm:ss}  " -f $now
        $line += if ($webOk) { "web OK z$($w.zone)".PadRight(22) } else { "web FAIL $($w.error)".PadRight(22) }

        $b = @{}; $bOk = $null; $id = ''
        if (-not $NoBook) {
            try {
                $r = Invoke-WebRequest -Uri "$base/book" -Method Post -Body '{}' -ContentType 'application/json' `
                    -TimeoutSec $TimeoutSeconds -SkipHttpErrorCheck
                $bOk = ($r.StatusCode -eq 200); $b = ConvertFrom-Line $r.Content
            } catch { $bOk = $false; $b = @{ error = $_.Exception.GetType().Name } }
            Update-Outage 'Bookings' $bOk $now
            if ($bOk) {
                $id = [int]$b.id
                if ($highest -and $id -le $highest) { $losses.Add(@($now, $highest, $id)); $highest = $id }
                $highest = [math]::Max($highest, $id)
                if ($ledgerZones.Count -eq 0 -or $ledgerZones[-1] -notlike "zone $($b.ledger_zone) *") {
                    $ledgerZones.Add(("zone {0} ({1:HH:mm:ss})" -f $b.ledger_zone, $now))
                }
                $line += " | booking OK #$id api z$($b.api_zone) ledger z$($b.ledger_zone)"
            } else {
                $line += " | booking DOWN $(if ($b.reason) { $b.reason } else { $b.error })"
            }
        }
        Write-Host $line -ForegroundColor $(if ($webOk -and $bOk -ne $false) { 'Green' } else { 'Red' })
        $detail = @($w.error, $b.reason, $b.error) | Where-Object { $_ } | Select-Object -First 1
        ('{0:o},{1},{2},{3},{4},{5},{6},{7}' -f $now, $webOk, $w.zone, $bOk, $id, $b.api_zone, $b.ledger_zone, $detail) |
            Add-Content -Path $CsvPath
        Start-Sleep -Milliseconds ([int]($IntervalSeconds * 1000))
    }
}
finally {
    $end = [datetime]::UtcNow
    foreach ($name in 'Storefront', 'Bookings') {
        if ($downSince[$name]) { $windows[$name].Add(@($downSince[$name], $end, 'still down')) }
    }
    Write-Host "`nSummary ($ticks ticks, CSV: $CsvPath)"
    foreach ($name in 'Storefront', 'Bookings') {
        if ($name -eq 'Bookings' -and $NoBook) { continue }
        if ($windows[$name].Count -eq 0) { Write-Host "  ${name}: no failed checks"; continue }
        Write-Host "  ${name}: $($windows[$name].Count) outage(s)"
        foreach ($win in $windows[$name]) {
            $note = if ($win.Count -gt 2) { " ($($win[2]))" } else { '' }
            Write-Host ("    {0:HH:mm:ss} -> {1:HH:mm:ss}  {2:N0}s{3}" -f $win[0], $win[1], ($win[1] - $win[0]).TotalSeconds, $note)
        }
    }
    if ($ledgerZones.Count) { Write-Host "  Ledger answered from: $($ledgerZones -join ' -> ')" }
    foreach ($loss in $losses) {
        Write-Host ("  DATA LOSS at {0:HH:mm:ss}: last confirmed booking was #{1}, ledger came back issuing #{2}. {3} confirmed booking(s) lost." -f $loss[0], $loss[1], $loss[2], ($loss[1] - $loss[2] + 1))
    }
    if (-not $NoBook -and $losses.Count -eq 0 -and $highest) { Write-Host "  No confirmed bookings lost. Highest confirmed: #$highest" }
}
