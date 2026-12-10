// ============================================================================
// Storefront: zone-redundant public IP, Standard Load Balancer and a
// Flexible VM scale set spread across zones
// ----------------------------------------------------------------------------
// IRM should report all of this as zone resilient. In the drill:
//  - the zone's scale set instance is shut down (VM / VMSS fault)
//  - the load balancer's admin state for that zone is set to Down
// and the other two zones keep serving.
//
// The health probe hits /health, which only checks the web server itself.
// That's deliberate: if the probe checked the booking API too, a back-end
// outage would mark every storefront instance unhealthy and take the whole
// site down with it.
//
// Outbound traffic goes through the shared NAT gateway on the subnet, so the
// load balancer is inbound only (disableOutboundSnat).
//
// Drill caveat (verify in the portal): Chaos Studio's classic scale set
// shutdown fault only supported Uniform orchestration. With Flexible, each
// instance is a normal VM, so the VM shutdown fault still applies to the
// instance in the target zone. Check the fault designer before recording.
// ============================================================================

param location string
param prefix string
param zones array
param vmSize string
param instanceCount int
param adminUsername string
param adminSshPublicKey string
@allowed([
  'TrustedLaunch'
  'Standard'
])
param securityType string
param subnetId string
param cloudInit string
param tags object

var lbName = 'lbe-${prefix}-web'
var feName = 'fe-web'
var poolName = 'bep-web'
var probeName = 'probe-http-health'

var trustedLaunchProfile = {
  securityType: 'TrustedLaunch'
  uefiSettings: {
    secureBootEnabled: true
    vTpmEnabled: true
  }
}

// Standard public IP across zones 1-3 (zone redundant).
resource pip 'Microsoft.Network/publicIPAddresses@2024-05-01' = {
  name: 'pip-${prefix}-web'
  location: location
  tags: tags
  zones: zones
  sku: {
    name: 'Standard'
    tier: 'Regional'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
    publicIPAddressVersion: 'IPv4'
    idleTimeoutInMinutes: 4
  }
}

resource lb 'Microsoft.Network/loadBalancers@2024-05-01' = {
  name: lbName
  location: location
  tags: tags
  sku: {
    name: 'Standard'
    tier: 'Regional'
  }
  properties: {
    frontendIPConfigurations: [
      {
        name: feName
        properties: {
          publicIPAddress: {
            id: pip.id
          }
        }
      }
    ]
    backendAddressPools: [
      {
        name: poolName
      }
    ]
    probes: [
      {
        name: probeName
        properties: {
          protocol: 'Http'
          port: 80
          requestPath: '/health'
          intervalInSeconds: 5
          numberOfProbes: 2
          probeThreshold: 2
        }
      }
    ]
    loadBalancingRules: [
      {
        name: 'rule-http'
        properties: {
          frontendIPConfiguration: {
            id: resourceId('Microsoft.Network/loadBalancers/frontendIPConfigurations', lbName, feName)
          }
          backendAddressPool: {
            id: resourceId('Microsoft.Network/loadBalancers/backendAddressPools', lbName, poolName)
          }
          probe: {
            id: resourceId('Microsoft.Network/loadBalancers/probes', lbName, probeName)
          }
          protocol: 'Tcp'
          frontendPort: 80
          backendPort: 80
          enableFloatingIP: false
          idleTimeoutInMinutes: 4
          enableTcpReset: true
          loadDistribution: 'Default'
          // Outbound uses the subnet's NAT gateway, not the load balancer.
          disableOutboundSnat: true
        }
      }
    ]
  }
}

resource vmss 'Microsoft.Compute/virtualMachineScaleSets@2024-07-01' = {
  name: 'vmss-${prefix}-web'
  location: location
  tags: union(tags, {
    role: 'storefront'
  })
  zones: zones
  sku: {
    name: vmSize
    tier: 'Standard'
    capacity: instanceCount
  }
  properties: {
    orchestrationMode: 'Flexible'
    // Zonal Flexible scale sets: spread across zones, one fault domain per zone.
    platformFaultDomainCount: 1
    virtualMachineProfile: {
      osProfile: {
        computerNamePrefix: 'web'
        adminUsername: adminUsername
        customData: base64(cloudInit)
        linuxConfiguration: {
          disablePasswordAuthentication: true
          ssh: {
            publicKeys: [
              {
                path: '/home/${adminUsername}/.ssh/authorized_keys'
                keyData: adminSshPublicKey
              }
            ]
          }
          provisionVMAgent: true
        }
      }
      storageProfile: {
        imageReference: {
          publisher: 'Canonical'
          offer: 'ubuntu-24_04-lts'
          sku: 'server'
          version: 'latest'
        }
        osDisk: {
          createOption: 'FromImage'
          caching: 'ReadWrite'
          diskSizeGB: 30
          deleteOption: 'Delete'
          managedDisk: {
            // Stateless instances. If IRM flags these LRS disks, that's an exclusion talking point.
            storageAccountType: 'StandardSSD_LRS'
          }
        }
      }
      securityProfile: securityType == 'TrustedLaunch' ? trustedLaunchProfile : null
      networkProfile: {
        networkApiVersion: '2020-11-01'
        networkInterfaceConfigurations: [
          {
            name: 'nic-web'
            properties: {
              primary: true
              deleteOption: 'Delete'
              ipConfigurations: [
                {
                  name: 'ipconfig1'
                  properties: {
                    primary: true
                    subnet: {
                      id: subnetId
                    }
                    loadBalancerBackendAddressPools: [
                      {
                        id: resourceId('Microsoft.Network/loadBalancers/backendAddressPools', lb.name, poolName)
                      }
                    ]
                  }
                }
              ]
            }
          }
        ]
      }
      diagnosticsProfile: {
        bootDiagnostics: {
          enabled: true
        }
      }
    }
  }
}

output scaleSetName string = vmss.name
output scaleSetId string = vmss.id
output loadBalancerName string = lb.name
output publicIpAddress string = pip.properties.ipAddress
