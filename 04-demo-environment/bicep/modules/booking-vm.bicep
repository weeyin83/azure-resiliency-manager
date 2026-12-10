// ============================================================================
// Booking engine VM: one zonal Linux VM with a static private IP
// ----------------------------------------------------------------------------
// Used twice: the ledger (the data) and the booking API. Both are pinned to
// the same zone on purpose. That's the "legacy" part of the app, and IRM
// should report both as NOT zone resilient until Site Recovery protects them.
//
// Site Recovery zone-to-zone notes (checked against Microsoft Learn, Dec 2026):
// - The VM must already be in an availability zone.            -> it is
// - VMs with ZRS managed disks aren't supported.                -> LRS disk
// - Failover must go to a different resource group.             -> rg-<p>-failover
// - Trusted launch Linux VMs created after 1 April 2024 are supported, and
//   Ubuntu 24.04 is listed. Check the ASR supported kernel list on the day.
// - The agent needs outbound HTTPS. It gets it from the subnet NAT gateway.
// - The failed-over VM gets a different private IP unless you plan for it,
//   which is why the app finds these VMs through private DNS.
//
// Tags record the DNS name each VM answers to. The runbook doesn't rely on
// tags (it uses VM names), but they make the portal easier to read.
// ============================================================================

param location string
param vmName string
param computerName string
param role string
param dnsRecordName string
param zone string
param vmSize string
param adminUsername string
param adminSshPublicKey string
@allowed([
  'TrustedLaunch'
  'Standard'
])
param securityType string
param subnetId string
param privateIp string
param cloudInit string
param tags object

var trustedLaunchProfile = {
  securityType: 'TrustedLaunch'
  uefiSettings: {
    secureBootEnabled: true
    vTpmEnabled: true
  }
}

resource nic 'Microsoft.Network/networkInterfaces@2024-05-01' = {
  name: 'nic-${vmName}'
  location: location
  tags: tags
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          primary: true
          // Static, so the starting DNS records are predictable.
          privateIPAllocationMethod: 'Static'
          privateIPAddress: privateIp
          subnet: {
            id: subnetId
          }
        }
      }
    ]
  }
}

resource vm 'Microsoft.Compute/virtualMachines@2024-07-01' = {
  name: vmName
  location: location
  tags: union(tags, {
    role: role
    dnsRecord: dnsRecordName
  })
  zones: [
    zone
  ]
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    osProfile: {
      computerName: computerName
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
        name: 'osdisk-${vmName}'
        createOption: 'FromImage'
        caching: 'ReadWrite'
        diskSizeGB: 30
        deleteOption: 'Delete'
        managedDisk: {
          // LRS on purpose. ZRS disks would block zone-to-zone Site Recovery.
          storageAccountType: 'StandardSSD_LRS'
        }
      }
    }
    securityProfile: securityType == 'TrustedLaunch' ? trustedLaunchProfile : null
    networkProfile: {
      networkInterfaces: [
        {
          id: nic.id
          properties: {
            primary: true
            deleteOption: 'Delete'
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

output vmName string = vm.name
output vmId string = vm.id
