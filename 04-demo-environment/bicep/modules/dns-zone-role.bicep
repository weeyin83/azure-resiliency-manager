// ============================================================================
// Role assignment on a single private DNS zone
// ----------------------------------------------------------------------------
// Gives the Automation account identity Private DNS Zone Contributor on the
// lab's zone only, so the runbook can repoint ledger and api records and
// can't touch any other zone.
// ============================================================================

param dnsZoneName string
param principalId string
param roleDefinitionId string
param assignmentDescription string

resource zone 'Microsoft.Network/privateDnsZones@2020-06-01' existing = {
  name: dnsZoneName
}

resource assignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(zone.id, principalId, roleDefinitionId)
  scope: zone
  properties: {
    principalId: principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleDefinitionId)
    description: assignmentDescription
  }
}

output roleAssignmentId string = assignment.id
