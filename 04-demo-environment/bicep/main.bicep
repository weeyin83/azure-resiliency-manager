// ============================================================================
// Infrastructure Resiliency Manager (IRM) demo lab: "Ceilidh Tickets"
// ----------------------------------------------------------------------------
// A small ticket-booking app, built so that service groups, goals,
// recommendations, a recovery plan AND an Availability Zone Down Drill all
// have something real to work on.
//
//   rg-<p>-web        Storefront. Flexible VM scale set across zones 1-3
//                     behind a Standard Load Balancer. Highly available.
//   rg-<p>-booking    The "legacy" booking engine: a ledger VM (the data)
//                     and a booking API VM, both pinned to ONE zone.
//                     Protected later with Site Recovery zone-to-zone and
//                     failed over IN ORDER by the recovery plan.
//   rg-<p>-data       Posture examples: ZRS storage, LRS storage, SQL Basic.
//   rg-<p>-platform   Shared platform: VNet, NSGs, a NAT gateway pinned to
//                     zone 1 (a shared single-zone dependency) and the
//                     private DNS zone the app uses to find its back end.
//   rg-<p>-resilience Recovery Services vault and the Automation account
//                     that runs the recovery plan's DNS runbook. Also where
//                     you create the usage plan and health model.
//   rg-<p>-failover   Empty. Site Recovery failover target (it must be a
//                     different resource group from the source VMs).
//   rg-<p>-monitoring For the Azure Monitor health models demo: Log Analytics,
//                     Application Insights with one availability test that
//                     checks a customer can book, and an email action group.
//                     Plus one NSG rule (in platform.bicep) so the test can
//                     reach the storefront. Turn off with deployMonitoring.
//
// One deployment, two demos. NOT deployed here (portal or CLI):
//   IRM demo (../portal-setup.md): service groups and membership, goals,
//     usage plan, Site Recovery replication, recovery plan and the drill.
//     Several of those start IRM billing.
//   Health models demo (../health-models-setup.md): the health model itself.
//
// Nothing in this template injects a fault or runs a drill. Redeploying it
// over a running lab is safe at baseline: what-if first (scripts/deploy.sh).
// Deploy with scripts/deploy.sh (build, validate, what-if, confirm).
// ============================================================================

targetScope = 'subscription'

// ---------- Naming and placement -------------------------------------------

@description('Azure region. Must have availability zones. UK South has three.')
param location string = 'uksouth'

@description('Short prefix used in every resource and resource group name.')
@minLength(2)
@maxLength(8)
param prefix string = 'tix'

param webResourceGroupName string = 'rg-${prefix}-web'
param bookingResourceGroupName string = 'rg-${prefix}-booking'
param dataResourceGroupName string = 'rg-${prefix}-data'
param platformResourceGroupName string = 'rg-${prefix}-platform'
param resilienceResourceGroupName string = 'rg-${prefix}-resilience'

@description('Site Recovery failover target for the booking VMs. Must differ from the booking resource group.')
param failoverResourceGroupName string = 'rg-${prefix}-failover'

// ---------- Zones -------------------------------------------------------------

@description('Logical zones for the storefront scale set and the zone-redundant public IP.')
param zones array = [
  '1'
  '2'
  '3'
]

@description('Logical zone for the ledger and booking API VMs (the deliberate single-zone back end).')
@allowed([
  '1'
  '2'
  '3'
])
param bookingZone string = '1'

@description('Logical zone for the Standard NAT gateway. Standard NAT gateways are single-zone, which is the point.')
@allowed([
  '1'
  '2'
  '3'
])
param natGatewayZone string = '1'

// ---------- Compute -------------------------------------------------------------

@description('VM size for the storefront. Check zone availability with scripts/preflight.sh.')
param webVmSize string = 'Standard_B2ats_v2'

@description('Storefront instances. Three gives one per zone.')
@minValue(2)
@maxValue(6)
param webInstanceCount int = 3

@description('VM size for the ledger and booking API. 4 GiB leaves room for the Site Recovery agent.')
param bookingVmSize string = 'Standard_B2als_v2'

@description('Linux admin user name. Password sign-in is disabled.')
param adminUsername string = 'labadmin'

@description('SSH PUBLIC key (ssh-ed25519 or ssh-rsa ...). Never pass a private key.')
param adminSshPublicKey string

@description('Security type for all VMs. TrustedLaunch is the secure default and is supported by Site Recovery for Linux VMs created after 1 April 2024.')
@allowed([
  'TrustedLaunch'
  'Standard'
])
param vmSecurityType string = 'TrustedLaunch'

// ---------- Network -------------------------------------------------------------

@description('The only source allowed to reach the storefront on port 80, for example your public IP as x.x.x.x/32.')
param allowedSourceAddressPrefix string

param vnetAddressPrefix string = '10.42.0.0/16'
param webSubnetPrefix string = '10.42.1.0/24'
param bookingSubnetPrefix string = '10.42.2.0/24'

@description('Static private IP of the ledger VM. Must sit inside bookingSubnetPrefix.')
param ledgerPrivateIp string = '10.42.2.10'

@description('Static private IP of the booking API VM. Must sit inside bookingSubnetPrefix.')
param apiPrivateIp string = '10.42.2.11'

@description('Private DNS zone the app uses to find its back end. The recovery plan runbook repoints these records after failover.')
param dnsZoneName string = '${prefix}.internal'

// ---------- Data (posture examples) -----------------------------------------------

@description('Deploy the Azure SQL logical server and Basic database (a deliberate, expensive-to-fix gap).')
param deploySql bool = true

@description('Display name or UPN of the Microsoft Entra admin for the SQL server. Required when deploySql is true.')
param sqlEntraAdminLogin string = ''

@description('Object ID of the Microsoft Entra admin for the SQL server. Required when deploySql is true.')
param sqlEntraAdminObjectId string = ''

@allowed([
  'User'
  'Group'
  'Application'
])
param sqlEntraAdminPrincipalType string = 'User'

// ---------- Resilience tooling ------------------------------------------------------

@description('Grant the Automation account identity Reader on the booking and failover groups and Private DNS Zone Contributor on the zone. Needs Role Based Access Control Administrator (or Owner) when you deploy.')
param assignAutomationRoles bool = true

// ---------- Monitoring (Azure Monitor health models demo) ---------------------------

@description('Deploy the monitoring pieces the health models demo uses. Harmless for the IRM demo; the IRM drill can use the same health model.')
param deployMonitoring bool = true

param monitoringResourceGroupName string = 'rg-${prefix}-monitoring'

@description('Where health model alerts are emailed. Empty means the action group has no receivers.')
param alertEmail string = ''

@description('Availability test locations. Five is Microsoft\'s recommended minimum. These are UK South, UK West, North Europe, West Europe and France Central.')
param availabilityTestLocations array = [
  'emea-ru-msa-edge'
  'emea-se-sto-edge'
  'emea-gb-db3-azr'
  'emea-nl-ams-azr'
  'emea-fr-pra-edge'
]

@description('Seconds between test runs from EACH location. 300 with five locations is about one check a minute.')
@allowed([
  300
  600
  900
])
param availabilityTestFrequencySeconds int = 300

// ---------- Tags ----------------------------------------------------------------------

@description('Who owns this lab. Added as a tag to everything.')
param ownerTag string

@description('Date the lab should be gone by (YYYY-MM-DD). Tag only; nothing deletes automatically.')
param expiresOn string

var tags = {
  project: 'irm-youtube-demo'
  app: 'ceilidh-tickets'
  environment: 'lab'
  owner: ownerTag
  expiresOn: expiresOn
  'do-not-use-for-production': 'true'
}

var ledgerVmName = 'vm-${prefix}-ledger'
var apiVmName = 'vm-${prefix}-api'

// Cloud-init for each role. Placeholders are swapped for this lab's DNS names.
var webCloudInit = replace(loadTextContent('cloud-init/web-server.yaml'), '__API_HOST__', 'api.${dnsZoneName}')
var apiCloudInit = replace(loadTextContent('cloud-init/booking-api.yaml'), '__LEDGER_HOST__', 'ledger.${dnsZoneName}')
var ledgerCloudInit = loadTextContent('cloud-init/ledger.yaml')

// ---------- Resource groups -------------------------------------------------------------

resource webRg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: webResourceGroupName
  location: location
  tags: union(tags, { tier: 'storefront' })
}

resource bookingRg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: bookingResourceGroupName
  location: location
  tags: union(tags, { tier: 'booking' })
}

resource dataRg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: dataResourceGroupName
  location: location
  tags: union(tags, { tier: 'data' })
}

resource platformRg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: platformResourceGroupName
  location: location
  tags: union(tags, { tier: 'platform' })
}

resource resilienceRg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: resilienceResourceGroupName
  location: location
  tags: union(tags, { tier: 'resilience' })
}

resource failoverRg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: failoverResourceGroupName
  location: location
  tags: union(tags, { tier: 'failover-target' })
}

resource monitoringRg 'Microsoft.Resources/resourceGroups@2024-03-01' = if (deployMonitoring) {
  name: monitoringResourceGroupName
  location: location
  tags: union(tags, { tier: 'monitoring' })
}

// ---------- Shared platform ----------------------------------------------------------------

module platform 'modules/platform.bicep' = {
  name: '${prefix}-platform'
  scope: platformRg
  params: {
    location: location
    prefix: prefix
    vnetAddressPrefix: vnetAddressPrefix
    webSubnetPrefix: webSubnetPrefix
    bookingSubnetPrefix: bookingSubnetPrefix
    allowedSourceAddressPrefix: allowedSourceAddressPrefix
    natGatewayZone: natGatewayZone
    dnsZoneName: dnsZoneName
    ledgerPrivateIp: ledgerPrivateIp
    apiPrivateIp: apiPrivateIp
    allowAvailabilityTests: deployMonitoring
    tags: tags
  }
}

// ---------- Storefront (highly available) -----------------------------------------------------

module web 'modules/web-tier.bicep' = {
  name: '${prefix}-web'
  scope: webRg
  params: {
    location: location
    prefix: prefix
    zones: zones
    vmSize: webVmSize
    instanceCount: webInstanceCount
    adminUsername: adminUsername
    adminSshPublicKey: adminSshPublicKey
    securityType: vmSecurityType
    subnetId: platform.outputs.webSubnetId
    cloudInit: webCloudInit
    tags: union(tags, { tier: 'storefront' })
  }
}

// ---------- Booking engine (single zone, protected later by Site Recovery) ---------------------

module ledgerVm 'modules/booking-vm.bicep' = {
  name: '${prefix}-ledger'
  scope: bookingRg
  params: {
    location: location
    vmName: ledgerVmName
    computerName: 'ledger01'
    role: 'ledger'
    dnsRecordName: 'ledger'
    zone: bookingZone
    vmSize: bookingVmSize
    adminUsername: adminUsername
    adminSshPublicKey: adminSshPublicKey
    securityType: vmSecurityType
    subnetId: platform.outputs.bookingSubnetId
    privateIp: ledgerPrivateIp
    cloudInit: ledgerCloudInit
    tags: union(tags, { tier: 'booking' })
  }
}

module apiVm 'modules/booking-vm.bicep' = {
  name: '${prefix}-api'
  scope: bookingRg
  params: {
    location: location
    vmName: apiVmName
    computerName: 'api01'
    role: 'booking-api'
    dnsRecordName: 'api'
    zone: bookingZone
    vmSize: bookingVmSize
    adminUsername: adminUsername
    adminSshPublicKey: adminSshPublicKey
    securityType: vmSecurityType
    subnetId: platform.outputs.bookingSubnetId
    privateIp: apiPrivateIp
    cloudInit: apiCloudInit
    tags: union(tags, { tier: 'booking' })
  }
}

// ---------- Data (posture examples, not used by the app) ---------------------------------------

module data 'modules/data-tier.bicep' = {
  name: '${prefix}-data'
  scope: dataRg
  params: {
    location: location
    prefix: prefix
    deploySql: deploySql
    sqlEntraAdminLogin: sqlEntraAdminLogin
    sqlEntraAdminObjectId: sqlEntraAdminObjectId
    sqlEntraAdminPrincipalType: sqlEntraAdminPrincipalType
    tags: union(tags, { tier: 'data' })
  }
}

// ---------- Resilience tooling ---------------------------------------------------------------------

module resilience 'modules/resilience.bicep' = {
  name: '${prefix}-resilience'
  scope: resilienceRg
  params: {
    location: location
    prefix: prefix
    dnsZoneName: dnsZoneName
    dnsResourceGroupName: platformRg.name
    sourceResourceGroupName: bookingRg.name
    failoverResourceGroupName: failoverRg.name
    dnsRecordMap: 'ledger=${ledgerVmName};api=${apiVmName}'
    tags: union(tags, { tier: 'resilience' })
  }
}

// Least privilege for the DNS runbook: read VMs and NICs where they can be,
// and change records in one private DNS zone. Nothing else.
var readerRoleId = 'acdd72a7-3385-48ef-bd42-f606fba81ae7'
var privateDnsZoneContributorRoleId = 'b12aa53e-6015-4669-85d0-8515ebb3ae7f'

module automationReaderBooking 'modules/rg-role-assignment.bicep' = if (assignAutomationRoles) {
  name: '${prefix}-aa-reader-booking'
  scope: bookingRg
  params: {
    principalId: resilience.outputs.automationPrincipalId
    roleDefinitionId: readerRoleId
    assignmentDescription: 'IRM lab: DNS runbook reads the source booking VMs and NICs'
  }
}

module automationReaderFailover 'modules/rg-role-assignment.bicep' = if (assignAutomationRoles) {
  name: '${prefix}-aa-reader-failover'
  scope: failoverRg
  params: {
    principalId: resilience.outputs.automationPrincipalId
    roleDefinitionId: readerRoleId
    assignmentDescription: 'IRM lab: DNS runbook reads the failed-over booking VMs and NICs'
  }
}

module automationDnsContributor 'modules/dns-zone-role.bicep' = if (assignAutomationRoles) {
  name: '${prefix}-aa-dns-contributor'
  scope: platformRg
  params: {
    dnsZoneName: dnsZoneName
    principalId: resilience.outputs.automationPrincipalId
    roleDefinitionId: privateDnsZoneContributorRoleId
    assignmentDescription: 'IRM lab: DNS runbook repoints ledger and api records after failover'
  }
  dependsOn: [
    platform
  ]
}

// ---------- Monitoring (health models demo) ---------------------------------------------------------
// The health model itself is built in the portal (../health-models-setup.md).

module monitoring 'modules/monitoring.bicep' = if (deployMonitoring) {
  name: '${prefix}-monitoring'
  scope: resourceGroup(monitoringResourceGroupName)
  params: {
    location: location
    prefix: prefix
    storefrontAddress: web.outputs.publicIpAddress
    alertEmail: alertEmail
    testLocations: availabilityTestLocations
    testFrequencySeconds: availabilityTestFrequencySeconds
    availabilityTestIdentifier: 'CeilidhTicketsBookingCheck'
    tags: union(tags, { tier: 'monitoring' })
  }
  dependsOn: [
    monitoringRg
  ]
}

// ---------- Outputs ---------------------------------------------------------------------------------

output storefrontUrl string = 'http://${web.outputs.publicIpAddress}/'
output statusUrl string = 'http://${web.outputs.publicIpAddress}/zone'
output trafficCheckBaseUrl string = 'http://${web.outputs.publicIpAddress}'
output webResourceGroup string = webRg.name
output bookingResourceGroup string = bookingRg.name
output dataResourceGroup string = dataRg.name
output platformResourceGroup string = platformRg.name
output resilienceResourceGroup string = resilienceRg.name
output failoverResourceGroup string = failoverRg.name
output webScaleSetName string = web.outputs.scaleSetName
output loadBalancerName string = web.outputs.loadBalancerName
output ledgerVmName string = ledgerVm.outputs.vmName
output apiVmName string = apiVm.outputs.vmName
output natGatewayName string = platform.outputs.natGatewayName
output dnsZoneName string = dnsZoneName
output zrsStorageAccountName string = data.outputs.zrsStorageAccountName
output lrsStorageAccountName string = data.outputs.lrsStorageAccountName
output sqlServerName string = data.outputs.sqlServerName
output recoveryVaultName string = resilience.outputs.recoveryVaultName
output automationAccountName string = resilience.outputs.automationAccountName
output monitoringResourceGroup string = deployMonitoring ? monitoringResourceGroupName : ''
output appInsightsName string = deployMonitoring ? monitoring.outputs.appInsightsName : ''
output availabilityTestName string = deployMonitoring ? monitoring.outputs.webTestName : ''
output availabilityTestUrl string = deployMonitoring ? monitoring.outputs.testedUrl : ''
output actionGroupName string = deployMonitoring ? monitoring.outputs.actionGroupName : ''
