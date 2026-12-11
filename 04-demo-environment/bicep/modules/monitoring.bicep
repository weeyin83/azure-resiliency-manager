// ============================================================================
// Health models demo: workspace, Application Insights, availability test and
// action group, in rg-<p>-monitoring
// ----------------------------------------------------------------------------
// The availability test calls GET /zone on the storefront. That page always
// returns HTTP 200, and it says "booking=ok" only when the booking API AND the
// ledger answer. The content match looks for that exact text, so the test
// fails when customers can't book, even though every VM is running and the
// load balancer probe is happy. That gap is the point of the demo.
//
// The health model reads the test's "Availability" metric
// (availabilityResults/availabilityPercentage) from Application Insights.
// That's a metric signal, so no log query and no extra workspace role is
// needed for the main demo.
// ============================================================================

param location string
param prefix string
param storefrontAddress string
@description('Where health model alerts are emailed. Empty means the action group has no receivers.')
param alertEmail string
param testLocations array
param testFrequencySeconds int
param availabilityTestIdentifier string
param tags object

var workspaceName = 'log-${prefix}-lab'
var appInsightsName = 'appi-${prefix}-storefront'
var webTestName = 'avail-${prefix}-booking'
var testedUrl = 'http://${storefrontAddress}/zone'

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: workspaceName
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
    features: {
      enableLogAccessUsingOnlyResourcePermissions: true
    }
  }
}

// Workspace-based Application Insights: availability results land in the
// workspace's AppAvailabilityResults table, and the metric is available
// straight away for the health model.
resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: appInsightsName
  location: location
  kind: 'web'
  tags: tags
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: workspace.id
    IngestionMode: 'LogAnalytics'
    RetentionInDays: 30
  }
}

// Standard availability test. GET /zone always returns 200, so the content
// match does the real work: "booking=ok" only appears when a customer could
// book. Exact, case-sensitive match (Microsoft Learn, availability tests).
// No alert rule is created here on purpose: the health model does the alerting.
resource webTest 'Microsoft.Insights/webtests@2022-06-15' = {
  name: webTestName
  location: location
  kind: 'standard'
  tags: union(tags, {
    'hidden-link:${appInsights.id}': 'Resource'
  })
  properties: {
    SyntheticMonitorId: webTestName
    Name: 'Customer can book (Ceilidh Tickets)'
    Description: 'Fails when the storefront says bookings are down, even if every VM is running.'
    Enabled: true
    Frequency: testFrequencySeconds
    Timeout: 30
    Kind: 'standard'
    RetryEnabled: true
    Locations: [for loc in testLocations: {
      Id: loc
    }]
    Request: {
      RequestUrl: testedUrl
      HttpVerb: 'GET'
      ParseDependentRequests: false
      FollowRedirects: false
      Headers: [
        {
          key: 'X-Customer-InstanceId'
          value: 'ApplicationInsightsAvailability:${availabilityTestIdentifier}'
        }
      ]
    }
    ValidationRules: {
      ExpectedHttpStatusCode: 200
      SSLCheck: false
      ContentValidation: {
        ContentMatch: 'booking=ok'
        IgnoreCase: false
        PassIfTextFound: true
      }
    }
  }
}

resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: 'ag-${prefix}-lab'
  location: 'Global'
  tags: tags
  properties: {
    groupShortName: 'tixlab'
    enabled: true
    emailReceivers: empty(alertEmail) ? [] : [
      {
        name: 'presenter'
        emailAddress: alertEmail
        useCommonAlertSchema: true
      }
    ]
  }
}

output workspaceName string = workspace.name
output workspaceId string = workspace.id
output appInsightsName string = appInsights.name
output appInsightsId string = appInsights.id
output webTestName string = webTest.name
output actionGroupName string = actionGroup.name
output actionGroupId string = actionGroup.id
output testedUrl string = testedUrl
