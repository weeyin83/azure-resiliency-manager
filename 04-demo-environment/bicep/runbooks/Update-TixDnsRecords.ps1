<#
.SYNOPSIS
    Recovery plan post-step for the Ceilidh Tickets lab (PowerShell 7.4 runbook).
    Points the app's private DNS records at whichever copy of each booking VM
    is actually running.

.DESCRIPTION
    Site Recovery gives a failed-over VM a new private IP unless you plan
    otherwise, and the copy lives in a different resource group. The storefront
    finds the booking API, and the API finds the ledger, by DNS name. So after
    each recovery group fails over, something has to move the DNS record. This
    runbook is that something.

    For each record=vm pair it:
      1. finds every copy of the VM in the source and failover resource groups
      2. picks the one that's running (exactly one, or it stops and says why)
      3. reads that copy's primary private IP
      4. sets the A record to that IP with a 10-second TTL, unless it already is

    It throws if a VM has no running copy, or more than one, so the recovery
    plan shows the step as failed instead of quietly carrying on.

    Settings come from Automation variables created by the Bicep template, so
    the runbook needs no parameters. Microsoft doesn't document what a
    recovery plan passes to a runbook, so it doesn't rely on that.

    scripts/publish-runbook.sh publishes this file three times:
      Update-TixDns-Ledger  (Records default 'ledger=<ledger VM>')  -> group 1 post-step
      Update-TixDns-Api     (Records default 'api=<api VM>')        -> group 2 post-step
      Update-TixDns-All     (Records from the TixDnsRecords variable) -> manual use, e.g. after failback

    Permissions (granted by main.bicep to the Automation account identity):
      Reader on the booking and failover resource groups
      Private DNS Zone Contributor on the one private DNS zone

.PARAMETER Records
    Optional. Semicolon-separated record=vm pairs, e.g. 'ledger=vm-tix-ledger'.
    Empty means "use the TixDnsRecords Automation variable".

.PARAMETER DryRun
    Report what would change without changing it.
#>
param(
    [string] $Records = '',
    [bool]   $DryRun = $false
)

$ErrorActionPreference = 'Stop'
Disable-AzContextAutosave -Scope Process | Out-Null
Connect-AzAccount -Identity | Out-Null

$subscriptionId = Get-AutomationVariable -Name 'TixSubscriptionId'
Set-AzContext -SubscriptionId $subscriptionId | Out-Null

$zoneName   = Get-AutomationVariable -Name 'TixDnsZoneName'
$dnsRg      = Get-AutomationVariable -Name 'TixDnsResourceGroup'
$sourceRg   = Get-AutomationVariable -Name 'TixSourceResourceGroup'
$failoverRg = Get-AutomationVariable -Name 'TixFailoverResourceGroup'
if ([string]::IsNullOrWhiteSpace($Records)) {
    $Records = Get-AutomationVariable -Name 'TixDnsRecords'
}

$problems = [System.Collections.Generic.List[string]]::new()

foreach ($pair in ($Records -split ';' | Where-Object { $_ -match '=' })) {
    $recordName, $vmName = $pair.Split('=', 2) | ForEach-Object { $_.Trim() }
    Write-Output "--- $recordName.$zoneName (VM $vmName) ---"

    # 1. Every copy of this VM: the original and any failed-over copy.
    $copies = [System.Collections.Generic.List[object]]::new()
    foreach ($rg in @($sourceRg, $failoverRg) | Select-Object -Unique) {
        $vms = Get-AzVM -ResourceGroupName $rg -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq $vmName -or $_.Name -like "$vmName-*" }
        foreach ($vm in $vms) {
            $status = Get-AzVM -ResourceGroupName $rg -Name $vm.Name -Status
            $power  = ($status.Statuses | Where-Object Code -like 'PowerState/*' | Select-Object -First 1).Code
            $nicRef = $vm.NetworkProfile.NetworkInterfaces |
                Sort-Object { -not $_.Primary } | Select-Object -First 1
            $nic    = Get-AzNetworkInterface -ResourceId $nicRef.Id
            $ipConf = $nic.IpConfigurations | Sort-Object { -not $_.Primary } | Select-Object -First 1
            $copies.Add([pscustomobject]@{
                Name          = $vm.Name
                ResourceGroup = $rg
                Zone          = ($vm.Zones -join ',')
                Power         = $power
                PrivateIp     = $ipConf.PrivateIpAddress
            })
        }
    }
    $copies | Format-Table -AutoSize | Out-String | Write-Output

    # 2. Exactly one running copy, or stop.
    $running = @($copies | Where-Object Power -eq 'PowerState/running')
    if ($running.Count -eq 0) {
        $problems.Add("No running copy of $vmName in $sourceRg or $failoverRg.")
        continue
    }
    if ($running.Count -gt 1) {
        $problems.Add("More than one running copy of ${vmName}: $($running.ResourceGroup -join ', '). Not guessing which one is live.")
        continue
    }
    $target = $running[0]

    # 3 and 4. Compare with the current record and change it if needed.
    $recordSet = Get-AzPrivateDnsRecordSet -ResourceGroupName $dnsRg -ZoneName $zoneName `
        -Name $recordName -RecordType A -ErrorAction SilentlyContinue
    $current = @($recordSet.Records | ForEach-Object { $_.Ipv4Address })

    if ($current.Count -eq 1 -and $current[0] -eq $target.PrivateIp) {
        Write-Output ("{0}.{1} already points at {2} ({3}, zone {4}). No change." -f `
            $recordName, $zoneName, $target.PrivateIp, $target.Name, $target.Zone)
        continue
    }

    $message = "{0}.{1}: {2} -> {3} ({4} in {5}, zone {6})" -f $recordName, $zoneName,
        ($(if ($current) { $current -join ',' } else { 'none' })), $target.PrivateIp,
        $target.Name, $target.ResourceGroup, $target.Zone

    if ($DryRun) {
        Write-Output "DRY RUN, no change made. Would set $message"
        continue
    }

    $newRecord = New-AzPrivateDnsRecordConfig -Ipv4Address $target.PrivateIp
    if ($recordSet) {
        $recordSet.Records = @($newRecord)
        $recordSet.Ttl = 10
        Set-AzPrivateDnsRecordSet -RecordSet $recordSet | Out-Null
    }
    else {
        New-AzPrivateDnsRecordSet -ResourceGroupName $dnsRg -ZoneName $zoneName -Name $recordName `
            -RecordType A -Ttl 10 -PrivateDnsRecords $newRecord | Out-Null
    }
    Write-Output "Updated $message"
}

if ($problems.Count -gt 0) {
    throw ($problems -join ' ')
}
Write-Output 'DNS records match the running VMs.'
