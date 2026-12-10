// ============================================================================
// Resilience tooling: Recovery Services vault and Automation account
// ----------------------------------------------------------------------------
// - The vault is used when you enable zone-to-zone Site Recovery on the two
//   booking VMs (portal step). An empty vault costs nothing.
// - The Automation account runs Update-TixDnsRecords, the recovery plan's
//   post-failover step. Its system-assigned identity gets Reader on the
//   booking and failover resource groups and Private DNS Zone Contributor on
//   the one zone (main.bicep). Local auth is off.
// - The runbook reads its settings from Automation variables, so it runs with
//   no parameters. That matters because Microsoft doesn't document what, if
//   anything, a recovery plan passes to a runbook.
// - The runbook itself is published by scripts/publish-runbook.sh into a
//   PowerShell 7.4 runtime environment (7.2 is out of support).
// - The recovery plan's own identity needs "Automation Job Operator" on this
//   account. That identity only exists once you create the plan, so it's a
//   portal step (see portal-setup.md).
// - Create the usage plan and health model in this resource group too, so
//   all the paid IRM pieces are in one place.
// ============================================================================

param location string
param prefix string
param dnsZoneName string
param dnsResourceGroupName string
param sourceResourceGroupName string
param failoverResourceGroupName string
@description('Record=VM name pairs, separated by semicolons, for example ledger=vm-tix-ledger;api=vm-tix-api')
param dnsRecordMap string
param tags object

var vaultName = 'rsv-${prefix}-z2z'
var automationName = 'aa-${prefix}-recovery'

resource vault 'Microsoft.RecoveryServices/vaults@2024-04-01' = {
  name: vaultName
  location: location
  tags: tags
  sku: {
    name: 'RS0'
    tier: 'Standard'
  }
  properties: {
    publicNetworkAccess: 'Enabled'
  }
}

resource automation 'Microsoft.Automation/automationAccounts@2023-11-01' = {
  name: automationName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    sku: {
      name: 'Basic'
    }
    publicNetworkAccess: true
    disableLocalAuth: true
  }
}

// Automation variable values are JSON, so strings need their own quotes.
var settings = {
  TixSubscriptionId: subscription().subscriptionId
  TixDnsZoneName: dnsZoneName
  TixDnsResourceGroup: dnsResourceGroupName
  TixSourceResourceGroup: sourceResourceGroupName
  TixFailoverResourceGroup: failoverResourceGroupName
  TixDnsRecords: dnsRecordMap
}

resource automationVariables 'Microsoft.Automation/automationAccounts/variables@2023-11-01' = [for item in items(settings): {
  parent: automation
  name: item.key
  properties: {
    isEncrypted: false
    value: '"${item.value}"'
    description: 'IRM lab setting read by Update-TixDnsRecords'
  }
}]

output recoveryVaultName string = vault.name
output automationAccountName string = automation.name
output automationPrincipalId string = automation.identity.principalId
