// ============================================================================
// Generic role assignment at resource group scope
// ----------------------------------------------------------------------------
// Used to give the Automation account identity Reader on the booking and
// failover resource groups.
// The name is a deterministic GUID so redeploying doesn't create duplicates.
// ============================================================================

param principalId string
param roleDefinitionId string
param assignmentDescription string

resource assignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, principalId, roleDefinitionId)
  properties: {
    principalId: principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleDefinitionId)
    description: assignmentDescription
  }
}

output roleAssignmentId string = assignment.id
