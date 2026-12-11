#!/usr/bin/env bash
# ============================================================================
# Health models demo: gives the health model's system-assigned identity the
# read access it needs. Run it after you create hm-ceilidh-tickets.
# Microsoft Learn: the identity needs Reader on the resources it represents
# (and Monitoring Reader on any Log Analytics or Azure Monitor workspace a
# signal queries), and Azure does NOT assign these automatically. Without
# them, discovery comes back empty and signals stay Unknown.
#
#   ./grant-healthmodel-access.sh              # Reader on the lab groups
#   ./grant-healthmodel-access.sh --with-logs  # plus Monitoring Reader on the
#                                              # workspace, for log signals
# Needs Owner or Role Based Access Control Administrator on those groups.
# ============================================================================
set -euo pipefail

PREFIX="${PREFIX:-tix}"
HM_NAME="${HM_NAME:-hm-ceilidh-tickets}"
HM_RG="${HM_RG:-rg-${PREFIX}-monitoring}"
SUB_ID="$(az account show --query id -o tsv)"

PRINCIPAL_ID="$(az resource show -g "$HM_RG" -n "$HM_NAME" \
  --resource-type Microsoft.CloudHealth/healthmodels \
  --query identity.principalId -o tsv 2>/dev/null || true)"
if [[ -z "$PRINCIPAL_ID" ]]; then
  echo "No identity found on ${HM_NAME} in ${HM_RG}."
  echo "Check the name, and that the system-assigned identity is turned on (Identity tab)."
  exit 1
fi
echo "Health model identity: ${PRINCIPAL_ID}"

# rg-<p>-failover is included so the model can still see the booking VMs
# after an Infrastructure Resiliency Manager drill fails them over.
for rg in web booking data platform failover monitoring; do
  scope="/subscriptions/${SUB_ID}/resourceGroups/rg-${PREFIX}-${rg}"
  if az group exists -n "rg-${PREFIX}-${rg}" | grep -q true; then
    az role assignment create --assignee-object-id "$PRINCIPAL_ID" \
      --assignee-principal-type ServicePrincipal --role Reader --scope "$scope" \
      --description "Health models demo: ${HM_NAME} reads rg-${PREFIX}-${rg}" --output none
    echo "   Reader on rg-${PREFIX}-${rg}"
  fi
done

if [[ "${1:-}" == "--with-logs" ]]; then
  ws_id="$(az monitor log-analytics workspace show -g "rg-${PREFIX}-monitoring" -n "log-${PREFIX}-lab" --query id -o tsv)"
  az role assignment create --assignee-object-id "$PRINCIPAL_ID" \
    --assignee-principal-type ServicePrincipal --role "Monitoring Reader" --scope "$ws_id" \
    --description "Health models demo: ${HM_NAME} runs log signals" --output none
  echo "   Monitoring Reader on log-${PREFIX}-lab"
fi

echo "Done. Role assignments can take a few minutes to apply. Discovery runs every 5 minutes."
