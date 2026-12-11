#!/usr/bin/env bash
# ============================================================================
# Ceilidh Tickets IRM lab pre-flight checks.
# Read-only by default. With REGISTER=true it also requests registration of
# any resource provider that isn't registered yet (free, but it IS a change).
#
#   ./preflight.sh                  # checks only
#   REGISTER=true ./preflight.sh    # checks + register missing providers
# ============================================================================
set -euo pipefail

LOCATION="${LOCATION:-uksouth}"
WEB_SIZE="${WEB_SIZE:-Standard_B2ats_v2}"
BOOKING_SIZE="${BOOKING_SIZE:-Standard_B2als_v2}"
REGISTER="${REGISTER:-false}"

echo "== Signed-in context"
az account show --query "{subscription:name, id:id, tenant:tenantId, user:user.name}" -o table

echo
echo "== Azure CLI and Bicep"
az version --query '"azure-cli"' -o tsv
az bicep version || { echo "Bicep CLI missing: run 'az bicep install'"; exit 1; }

echo
echo "== VM size availability per zone in $LOCATION"
echo "   'zones' must list 1,2,3 for the web size and include zone 1 (or your bookingZone) for the booking size."
echo "   'restrictions' must be 0. Anything else means the size isn't offered to this subscription."
for size in "$WEB_SIZE" "$BOOKING_SIZE"; do
  az vm list-skus --location "$LOCATION" --size "$size" --resource-type virtualMachines \
    --query "[?name=='$size'].{size:name, zones:join(',', locationInfo[0].zones), restrictions:length(restrictions)}" -o table
done

echo
echo "== Logical to physical zone mapping for this subscription"
echo "   Your logical zone 1 isn't necessarily anyone else's zone 1. Note this for the drill."
SUB_ID="$(az account show --query id -o tsv)"
az rest --method get \
  --url "https://management.azure.com/subscriptions/${SUB_ID}/locations?api-version=2022-12-01" \
  --query "value[?name=='${LOCATION}'].availabilityZoneMappings[]" -o table || \
  echo "   (zone mapping lookup failed; check it on the recovery plan 'Review zone mapping' pane instead)"

echo
echo "== Resource providers"
# Lab resources, then IRM, then drill and health model prerequisites.
PROVIDERS=(
  Microsoft.Compute Microsoft.Network Microsoft.Storage Microsoft.Sql
  Microsoft.RecoveryServices Microsoft.Automation
  Microsoft.Management Microsoft.AzureResilienceManagement
  Microsoft.Chaos Microsoft.Insights Microsoft.OperationalInsights
  Microsoft.CloudHealth Microsoft.Relationships Microsoft.AlertsManagement
)
for ns in "${PROVIDERS[@]}"; do
  state="$(az provider show --namespace "$ns" --query registrationState -o tsv 2>/dev/null || echo NotFound)"
  printf '   %-40s %s\n' "$ns" "$state"
  if [[ "$REGISTER" == "true" && "$state" != "Registered" && "$state" != "NotFound" ]]; then
    az provider register --namespace "$ns" --output none
    echo "      -> registration requested (Microsoft says drill providers take about 15-20 minutes)"
  fi
done

echo
echo "== Your role assignments at subscription scope (for the least-privilege check)"
az role assignment list --assignee "$(az ad signed-in-user show --query id -o tsv)" \
  --scope "/subscriptions/${SUB_ID}" --include-inherited \
  --query "[].{role:roleDefinitionName, scope:scope}" -o table || true

echo
echo "Pre-flight finished. Nothing was deployed."
