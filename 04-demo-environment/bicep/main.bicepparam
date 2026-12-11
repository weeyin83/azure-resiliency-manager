// ============================================================================
// Parameters for the Ceilidh Tickets IRM lab.
// Personal values (SSH public key, your IP, your Entra object ID) come from
// environment variables so nothing personal or secret lands in Git.
// scripts/deploy.sh sets them for you. To set them by hand:
//   export TIXLAB_SSH_PUBLIC_KEY="$(cat ~/.ssh/tixlab_ed25519.pub)"
//   export TIXLAB_ALLOWED_SOURCE="203.0.113.10/32"
//   export TIXLAB_SQL_ADMIN_LOGIN="you@contoso.com"
//   export TIXLAB_SQL_ADMIN_OBJECT_ID="00000000-0000-0000-0000-000000000000"
// ============================================================================
using 'main.bicep'

param location = 'swedencentral'
param prefix = 'tix'

// Storefront: one instance per zone.
param zones = [
  '1'
  '2'
  '3'
]
param webVmSize = 'Standard_D2ls_v5'
param webInstanceCount = 3

// Booking engine: ledger + API, both pinned to zone 1 on purpose.
param bookingVmSize = 'Standard_D2ls_v5'
param bookingZone = '1'

// Shared Standard NAT gateway, also zone 1 (a single-zone shared dependency).
param natGatewayZone = '1'

param vmSecurityType = 'TrustedLaunch'
param adminUsername = 'labadmin'
param adminSshPublicKey = readEnvironmentVariable('TIXLAB_SSH_PUBLIC_KEY')
param allowedSourceAddressPrefix = readEnvironmentVariable('TIXLAB_ALLOWED_SOURCE')

param vnetAddressPrefix = '10.42.0.0/16'
param webSubnetPrefix = '10.42.1.0/24'
param bookingSubnetPrefix = '10.42.2.0/24'
param ledgerPrivateIp = '10.42.2.10'
param apiPrivateIp = '10.42.2.11'
param dnsZoneName = 'tix.internal'

param deploySql = true
param sqlEntraAdminLogin = readEnvironmentVariable('TIXLAB_SQL_ADMIN_LOGIN', '')
param sqlEntraAdminObjectId = readEnvironmentVariable('TIXLAB_SQL_ADMIN_OBJECT_ID', '')
param sqlEntraAdminPrincipalType = 'User'

param assignAutomationRoles = true

// Health models demo: workspace, Application Insights, one availability test,
// an email action group and one NSG rule. scripts/deploy.sh sets the email.
param deployMonitoring = true
param alertEmail = readEnvironmentVariable('TIXLAB_ALERT_EMAIL', '')

param ownerTag = readEnvironmentVariable('TIXLAB_OWNER', 'techielass')
param expiresOn = readEnvironmentVariable('TIXLAB_EXPIRES_ON', '2026-12-31')
