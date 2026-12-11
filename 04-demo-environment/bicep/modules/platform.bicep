// ============================================================================
// Shared platform: VNet, NSGs, NAT gateway, private DNS zone
// ----------------------------------------------------------------------------
// Owned by a "platform team" in the story. Two things matter for IRM:
//
// 1. The NAT gateway is the Standard SKU, which is a single-zone resource,
//    pinned here to zone 1. Both app subnets send their outbound traffic
//    through it, so it's a shared dependency the app team doesn't own.
//    IRM evaluates NAT gateways for zone redundancy, so expect it to show as
//    NOT zone resilient in every service group it belongs to. The fix is a
//    StandardV2 NAT gateway (zone redundant, StandardV2 public IP). You can't
//    upgrade Standard to StandardV2 in place; you create a new one and swap.
//
// 2. The private DNS zone is how the storefront finds the booking API and the
//    API finds the ledger. Site Recovery gives a failed-over VM a new private
//    IP unless you plan otherwise, so the recovery plan runs a runbook that
//    repoints these records. TTL is 10 seconds so the switch is quick.
//
// Both subnets are private (no default outbound access). Outbound comes only
// from the NAT gateway. The Site Recovery agent on the booking VMs needs it.
//
// 3. For the health models demo, one extra inbound rule lets Application
//    Insights availability tests reach the storefront on port 80. It's defined
//    here, inside the NSG, so redeploying the lab never removes it.
// ============================================================================

param location string
param prefix string
param vnetAddressPrefix string
param webSubnetPrefix string
param bookingSubnetPrefix string
param allowedSourceAddressPrefix string
param natGatewayZone string
param dnsZoneName string
param ledgerPrivateIp string
param apiPrivateIp string
param tags object

@description('Add the inbound rule that lets Application Insights availability tests reach the storefront (health models demo).')
param allowAvailabilityTests bool = false

var vnetName = 'vnet-${prefix}'
var natName = 'ng-${prefix}-shared'

// ---------- NSGs ----------------------------------------------------------------

resource nsgWeb 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-${prefix}-web'
  location: location
  tags: tags
  properties: {
    // concat() keeps the availability test rule optional without changing the others.
    securityRules: concat([
      {
        name: 'Allow-HTTP-From-Presenter'
        properties: {
          description: 'Only the presenter can reach the storefront.'
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: allowedSourceAddressPrefix
          sourcePortRange: '*'
          destinationAddressPrefix: webSubnetPrefix
          destinationPortRange: '80'
        }
      }
    ], allowAvailabilityTests ? [
      {
        // Microsoft's availability test agents use SHARED IP addresses, so other
        // customers' tests could reach this endpoint too. Fine for a lab with no
        // real data. The test sends an X-Customer-InstanceId header a real app
        // could check.
        name: 'Allow-HTTP-From-AppInsights-Availability'
        properties: {
          description: 'Health models demo: Application Insights availability tests (shared Microsoft IPs).'
          priority: 110
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: 'ApplicationInsightsAvailability'
          sourcePortRange: '*'
          destinationAddressPrefix: webSubnetPrefix
          destinationPortRange: '80'
        }
      }
    ] : [], [
      {
        name: 'Allow-LB-Health-Probes'
        properties: {
          description: 'Load balancer health probes. Explicit, because the next rule would otherwise catch them.'
          priority: 3900
          direction: 'Inbound'
          access: 'Allow'
          protocol: '*'
          sourceAddressPrefix: 'AzureLoadBalancer'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
      {
        name: 'Deny-Other-VNet-Inbound'
        properties: {
          description: 'Nothing else inside the network talks to the storefront.'
          priority: 4000
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: 'VirtualNetwork'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
    ])
  }
}

resource nsgBooking 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: 'nsg-${prefix}-booking'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'Allow-API-From-Storefront'
        properties: {
          description: 'Storefront to booking API.'
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: webSubnetPrefix
          sourcePortRange: '*'
          destinationAddressPrefix: bookingSubnetPrefix
          destinationPortRange: '8080'
        }
      }
      {
        name: 'Allow-Ledger-From-Booking'
        properties: {
          description: 'Booking API to ledger. Covers the failed-over copies too, because they land in the same subnet.'
          priority: 110
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: bookingSubnetPrefix
          sourcePortRange: '*'
          destinationAddressPrefix: bookingSubnetPrefix
          destinationPortRange: '8081'
        }
      }
      {
        name: 'Deny-Other-VNet-Inbound'
        properties: {
          description: 'No SSH, no RDP, nothing else.'
          priority: 4000
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: 'VirtualNetwork'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
    ]
  }
}

// ---------- NAT gateway (the shared single-zone dependency) -------------------------

resource natPip 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: 'pip-${prefix}-nat'
  location: location
  tags: tags
  // Same zone as the NAT gateway.
  zones: [
    natGatewayZone
  ]
  sku: {
    name: 'Standard'
    tier: 'Regional'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
    publicIPAddressVersion: 'IPv4'
  }
}

resource nat 'Microsoft.Network/natGateways@2024-05-01' = {
  name: natName
  location: location
  tags: union(tags, {
    managedBy: 'platform-team'
  })
  zones: [
    natGatewayZone
  ]
  sku: {
    name: 'Standard'
  }
  properties: {
    idleTimeoutInMinutes: 4
    publicIpAddresses: [
      {
        id: natPip.id
      }
    ]
  }
}

// ---------- Virtual network ------------------------------------------------------------

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: vnetName
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        vnetAddressPrefix
      ]
    }
    subnets: [
      {
        name: 'snet-web'
        properties: {
          addressPrefix: webSubnetPrefix
          networkSecurityGroup: {
            id: nsgWeb.id
          }
          natGateway: {
            id: nat.id
          }
          defaultOutboundAccess: false
        }
      }
      {
        name: 'snet-booking'
        properties: {
          addressPrefix: bookingSubnetPrefix
          networkSecurityGroup: {
            id: nsgBooking.id
          }
          natGateway: {
            id: nat.id
          }
          // Site Recovery replication to its cache storage account then stays on
          // the Azure backbone instead of being charged as NAT data processed.
          serviceEndpoints: [
            {
              service: 'Microsoft.Storage'
            }
          ]
          defaultOutboundAccess: false
        }
      }
    ]
  }
}

// ---------- Private DNS --------------------------------------------------------------------

resource dnsZone 'Microsoft.Network/privateDnsZones@2020-06-01' = {
  name: dnsZoneName
  location: 'global'
  tags: tags
}

resource dnsLink 'Microsoft.Network/privateDnsZones/virtualNetworkLinks@2020-06-01' = {
  parent: dnsZone
  name: 'link-${vnetName}'
  location: 'global'
  tags: tags
  properties: {
    registrationEnabled: false
    virtualNetwork: {
      id: vnet.id
    }
  }
}

// Starting records. After a failover the runbook changes these.
resource ledgerRecord 'Microsoft.Network/privateDnsZones/A@2020-06-01' = {
  parent: dnsZone
  name: 'ledger'
  properties: {
    ttl: 10
    aRecords: [
      {
        ipv4Address: ledgerPrivateIp
      }
    ]
  }
}

resource apiRecord 'Microsoft.Network/privateDnsZones/A@2020-06-01' = {
  parent: dnsZone
  name: 'api'
  properties: {
    ttl: 10
    aRecords: [
      {
        ipv4Address: apiPrivateIp
      }
    ]
  }
}

output vnetId string = vnet.id
output webSubnetId string = vnet.properties.subnets[0].id
output bookingSubnetId string = vnet.properties.subnets[1].id
output natGatewayName string = nat.name
output natGatewayId string = nat.id
output dnsZoneId string = dnsZone.id
