#!/usr/bin/env bash
# ============================================================================
# Publishes the recovery plan's DNS runbook to the lab Automation account.
#
# Creates a PowerShell 7.4 runtime environment (7.1 and 7.2 are out of
# support), then publishes the same script three times:
#   Update-TixDns-Ledger   group 1 post-step (repoints ledger.<zone>)
#   Update-TixDns-Api      group 2 post-step (repoints api.<zone>)
#   Update-TixDns-All      for manual use, for example after failing back
#
# Uses the Azure Resource Manager REST API through 'az rest', because runtime
# environments are newer than the 'az automation' commands. UNTESTED against
# Azure: if a call fails, use the portal route below.
#
# Portal route:
#   Automation account > Runtime Environments > Create > PowerShell, 7.4
#   Runbooks > Create a runbook > name as above, type PowerShell, pick the
#   runtime environment > paste bicep/runbooks/Update-TixDnsRecords.ps1 >
#   set the $Records default for the Ledger and Api copies > Save > Publish.
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")/.."

PREFIX="${PREFIX:-tix}"
RG="${RESILIENCE_RG:-rg-${PREFIX}-resilience}"
AA="${AUTOMATION_ACCOUNT:-aa-${PREFIX}-recovery}"
RUNTIME="${RUNTIME_ENV:-PowerShell-74-tixlab}"
API="2024-10-23"
SRC="bicep/runbooks/Update-TixDnsRecords.ps1"

SUB="$(az account show --query id -o tsv)"
LOC="$(az group show --name "$RG" --query location -o tsv)"
BASE="https://management.azure.com/subscriptions/${SUB}/resourceGroups/${RG}/providers/Microsoft.Automation/automationAccounts/${AA}"

echo "== Runtime environment ${RUNTIME} (PowerShell 7.4 with the Az module)"
az rest --method put --url "${BASE}/runtimeEnvironments/${RUNTIME}?api-version=${API}" \
  --body "{\"name\": \"${RUNTIME}\", \"properties\": {\"runtime\": {\"language\": \"PowerShell\", \"version\": \"7.4\"}, \"defaultPackages\": {\"Az\": \"12.3.0\"}}}" \
  --output none

publish() {
  local name="$1" records="$2" description="$3"
  local tmp
  tmp="$(mktemp)"
  # Bake the record list into this copy's default parameter value.
  sed -e "s/\[string\] \$Records = ''/[string] \$Records = '${records}'/" "$SRC" > "$tmp"

  echo "== ${name}"
  az rest --method put --url "${BASE}/runbooks/${name}?api-version=${API}" \
    --body "{\"location\": \"${LOC}\", \"properties\": {\"runbookType\": \"PowerShell\", \"runtimeEnvironment\": \"${RUNTIME}\", \"description\": \"${description}\", \"logProgress\": false, \"logVerbose\": false}}" \
    --output none
  az rest --method put --url "${BASE}/runbooks/${name}/draft/content?api-version=${API}" \
    --headers "Content-Type=text/powershell" --body @"$tmp" --output none
  az rest --method post --url "${BASE}/runbooks/${name}/publish?api-version=${API}" --output none
  rm -f "$tmp"
}

publish "Update-TixDns-Ledger" "ledger=vm-${PREFIX}-ledger" "IRM lab: recovery plan group 1 post-step. Repoints the ledger DNS record."
publish "Update-TixDns-Api"    "api=vm-${PREFIX}-api"       "IRM lab: recovery plan group 2 post-step. Repoints the api DNS record."
publish "Update-TixDns-All"    ""                           "IRM lab: repoints every record in the TixDnsRecords variable. Manual use."

echo
echo "Published. Test before you rely on it:"
echo "  Portal: ${AA} > Runbooks > Update-TixDns-All > Start > DryRun = True"
echo "  Expect both records to report 'already points at' the zone ${BOOKING_ZONE:-1} VMs, and 'DNS records match the running VMs.'"
