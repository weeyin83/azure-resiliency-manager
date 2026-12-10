// ============================================================================
// Data tier: posture examples (not used by the booking app)
// ----------------------------------------------------------------------------
// These three resources exist to give goals and recommendations a realistic
// spread. The app keeps its bookings on the ledger VM instead.
//
// - "assets" storage account, Standard_ZRS   -> IRM: zone resilient
// - "exports" storage account, Standard_LRS  -> IRM: not zone resilient.
//   In the video it's EXCLUDED, because the nightly exports can be rebuilt.
// - Reporting database, Azure SQL Basic       -> IRM: not zone resilient.
//   Basic can't be made zone redundant, so the fix means a tier change and a
//   real cost. In the video it's the gap that's consciously accepted.
//
// Security defaults: no public blob access, no shared keys, TLS 1.2, storage
// firewalls deny by default, SQL uses Microsoft Entra-only auth with public
// network access disabled. No passwords anywhere.
// ============================================================================

param location string
param prefix string
param deploySql bool
param sqlEntraAdminLogin string
param sqlEntraAdminObjectId string
@allowed([
  'User'
  'Group'
  'Application'
])
param sqlEntraAdminPrincipalType string
param tags object

// Storage names: 3-24 lowercase letters and numbers, globally unique.
var suffix = take(uniqueString(subscription().id, resourceGroup().id, prefix), 8)
var zrsName = take('st${prefix}assets${suffix}', 24)
var lrsName = take('st${prefix}export${suffix}', 24)
var sqlServerName = 'sql-${prefix}-${suffix}'

// Shared, secure-by-default settings for both storage accounts.
var storageAccountProperties = {
  accessTier: 'Hot'
  allowBlobPublicAccess: false
  allowSharedKeyAccess: false
  defaultToOAuthAuthentication: true
  minimumTlsVersion: 'TLS1_2'
  supportsHttpsTrafficOnly: true
  publicNetworkAccess: 'Enabled'
  networkAcls: {
    defaultAction: 'Deny'
    bypass: 'AzureServices'
  }
}

resource zrsStorage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: zrsName
  location: location
  tags: union(tags, {
    role: 'assets'
  })
  kind: 'StorageV2'
  sku: {
    name: 'Standard_ZRS'
  }
  properties: storageAccountProperties
}

resource lrsStorage 'Microsoft.Storage/storageAccounts@2023-05-01' = {
  name: lrsName
  location: location
  tags: union(tags, {
    role: 'exports'
  })
  kind: 'StorageV2'
  sku: {
    name: 'Standard_LRS'
  }
  properties: storageAccountProperties
}

resource sqlServer 'Microsoft.Sql/servers@2023-08-01' = if (deploySql) {
  name: sqlServerName
  location: location
  tags: tags
  properties: {
    minimalTlsVersion: '1.2'
    publicNetworkAccess: 'Disabled'
    administrators: {
      administratorType: 'ActiveDirectory'
      azureADOnlyAuthentication: true
      login: sqlEntraAdminLogin
      sid: sqlEntraAdminObjectId
      tenantId: tenant().tenantId
      principalType: sqlEntraAdminPrincipalType
    }
  }
}

resource sqlDb 'Microsoft.Sql/servers/databases@2023-08-01' = if (deploySql) {
  parent: sqlServer
  name: 'sqldb-${prefix}-reporting'
  location: location
  tags: tags
  sku: {
    name: 'Basic'
    tier: 'Basic'
    capacity: 5
  }
  properties: {
    // Basic tier doesn't support zone redundancy. This is the point.
    zoneRedundant: false
    maxSizeBytes: 2147483648
    requestedBackupStorageRedundancy: 'Local'
  }
}

output zrsStorageAccountName string = zrsStorage.name
output lrsStorageAccountName string = lrsStorage.name
output sqlServerName string = deploySql ? sqlServerName : ''
