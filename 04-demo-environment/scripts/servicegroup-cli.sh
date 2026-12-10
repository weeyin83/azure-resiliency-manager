#!/usr/bin/env bash
# ============================================================================
# OPTIONAL: build the lab's service group hierarchy from the CLI instead of
# the portal. The video shows the portal; use this to rebuild quickly.
#
#   Root service group (your tenant ID)
#   |-- sg-<initials>-events     "Events business"   (parent, roll-up view)
#   |   `-- sg-<initials>-tickets "Ceilidh Tickets"   (the app: goal, usage
#   |                              plan, recovery plan and drill live here)
#   |        members: rg-tix-web, rg-tix-booking, rg-tix-data,
#   |                 and the shared NAT gateway as an individual resource
#   `-- sg-<initials>-platform   "Shared platform"
#        members: rg-tix-platform (which also contains the NAT gateway)
#
# UNTESTED against a live tenant. Service groups are in public preview and
# the membership API changed in 2026: the current version (2026-08-01) puts
# the service group in 'sourceId'; older docs use 'targetId'. This script
# tries the CLI first, then the current REST shape.
#
# Needs: Service Group Contributor on the parent you create under (the root
# by default), and Microsoft.Relationships/serviceGroupMember/write on each
# member (Owner or Contributor on the lab resource groups covers it).
# Criticality tiers are set in the portal afterwards.
# ============================================================================
set -euo pipefail

: "${INITIALS:?Set INITIALS first, for example: INITIALS=sl ./servicegroup-cli.sh (IDs are global across all tenants)}"
PREFIX="${PREFIX:-tix}"
PARENT_SG="sg-${INITIALS}-events"
APP_SG="sg-${INITIALS}-tickets"
PLATFORM_SG="sg-${INITIALS}-platform"
SUB_ID="$(az account show --query id -o tsv)"
TENANT_ID="$(az account show --query tenantId -o tsv)"
SG_PATH="/providers/Microsoft.Management/serviceGroups"
ROOT_ID="${PARENT_OF_ALL:-${SG_PATH}/${TENANT_ID}}"

az extension add --name servicegroup --upgrade --only-show-errors || true
az extension add --name relationship --upgrade --only-show-errors || true

create_sg() {
  local name="$1" display="$2" parent="$3"
  echo "== Service group ${name} (${display}) under ${parent}"
  az service-group create --name "$name" --display-name "$display" --parent resource-id="$parent" --output none
}

add_member() {
  local scope="$1" sg="$2"
  echo "   + ${scope##*/} -> ${sg}"
  if ! az relationship service-group-member create --name "$sg" --resource-uri "$scope" \
        --source-id "${SG_PATH}/${sg}" --output none 2>/dev/null; then
    az rest --method put \
      --url "https://management.azure.com${scope}/providers/Microsoft.Relationships/serviceGroupMember/${sg}?api-version=2026-08-01" \
      --body "{\"properties\":{\"sourceId\":\"${SG_PATH}/${sg}\"}}" --output none
  fi
}

RG="/subscriptions/${SUB_ID}/resourceGroups"
NAT_ID="$(az network nat gateway show -g "rg-${PREFIX}-platform" -n "ng-${PREFIX}-shared" --query id -o tsv)"

create_sg "$PARENT_SG"   "Events business" "$ROOT_ID"
create_sg "$APP_SG"      "Ceilidh Tickets" "${SG_PATH}/${PARENT_SG}"
create_sg "$PLATFORM_SG" "Shared platform" "$ROOT_ID"

echo "== Members"
add_member "${RG}/rg-${PREFIX}-web"      "$APP_SG"
add_member "${RG}/rg-${PREFIX}-booking"  "$APP_SG"
add_member "${RG}/rg-${PREFIX}-data"     "$APP_SG"
add_member "$NAT_ID"                     "$APP_SG"
add_member "${RG}/rg-${PREFIX}-platform" "$PLATFORM_SG"

echo
echo "Done. In the portal: set criticality (Ceilidh Tickets = Tier 1), then assign goals."
echo "Remember: goals don't see new members until you select Rediscover resources."
