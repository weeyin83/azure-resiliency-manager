#!/usr/bin/env bash
# ============================================================================
# Ceilidh Tickets IRM lab cleanup. Run ONLY after recording is finished and
# you've checked the footage. Works in stages and asks before every
# destructive step.
#
# Order matters:
#   1. Stop IRM billing (drill, recovery plan, usage plan enrolment).
#   2. Make sure the booking VMs are back in zone 1, then undo Site Recovery
#      (a vault with replicated items blocks deletion).
#   3. Delete the service groups, children first (this never deletes resources).
#   4. Delete the resource groups. App and monitoring groups first, platform
#      last, because the app's NICs sit on the platform VNet. Any health model
#      identity's role assignments are removed first.
#   5. Check for anything left behind.
# ============================================================================
set -euo pipefail

PREFIX="${PREFIX:-tix}"
INITIALS="${INITIALS:-}"
APP_RGS=("rg-${PREFIX}-monitoring" "rg-${PREFIX}-web" "rg-${PREFIX}-booking" "rg-${PREFIX}-failover" "rg-${PREFIX}-data")
LAST_RGS=("rg-${PREFIX}-resilience" "rg-${PREFIX}-platform")
DRILL_RG="${DRILL_RG:-AzureResilienceManagementDrills}"
VAULT="rsv-${PREFIX}-z2z"
RES_RG="rg-${PREFIX}-resilience"
SUB_ID="$(az account show --query id -o tsv)"

confirm() { read -r -p "$1 Type 'yes' to continue: " a; [[ "$a" == "yes" ]]; }

echo "Subscription: $(az account show --query name -o tsv) (${SUB_ID})"
confirm "Recording is finished and you won't need to re-run the drill or a failover?" || exit 0

# ---------------------------------------------------------------------------
echo
echo "=== Stage 1: IRM artifacts (stops IRM charges) ==="
cat <<STEPS
In the portal, on the Ceilidh Tickets service group:
  a) Drills: no run in progress. End any open run, download the report, delete the drill.
  b) Recovery Plans: no job running. If the ledger or API is still failed over
     (running in rg-${PREFIX}-failover), fail back first (see the demo runbook),
     THEN delete the plan.
  c) Usage Plans: remove the enrolment. Then delete the usage plan resource in ${RES_RG}.
  d) Goals and Recommendations: remove goal assignments on all three service
     groups (free once unenrolled, but tidy).
  e) Health models (hm-ceilidh-tickets in rg-${PREFIX}-monitoring, or
     hm-tix-zone-demo in ${RES_RG}): their role assignments are removed below,
     and the models go with their resource groups in stage 4.
CLI help, if you prefer (check flags first):
  az resiliency drill delete --help
  az resiliency recovery-plan delete --help
STEPS
confirm "Have you completed a) to c)?" || exit 0

# Health model identities hold Reader on the lab groups. Remove those role
# assignments before the identities go, or they're left as "Identity not found".
for rg in "rg-${PREFIX}-monitoring" "$RES_RG"; do
  az group exists -n "$rg" | grep -q true || continue
  for id in $(az resource list -g "$rg" --resource-type Microsoft.CloudHealth/healthmodels --query "[].id" -o tsv 2>/dev/null); do
    pid="$(az resource show --ids "$id" --query identity.principalId -o tsv 2>/dev/null || true)"
    [[ -z "$pid" ]] && continue
    echo "Role assignments held by health model ${id##*/}:"
    az role assignment list --assignee "$pid" --all --query "[].{role:roleDefinitionName, scope:scope}" -o table
    if confirm "Remove them?"; then
      az role assignment list --assignee "$pid" --all --query "[].id" -o tsv | \
        while read -r ra; do az role assignment delete --ids "$ra"; done
    fi
  done
done

# ---------------------------------------------------------------------------
echo
echo "=== Stage 2: Site Recovery on the ledger and API VMs ==="
echo "Failed-over copies still in rg-${PREFIX}-failover:"
az vm list -g "rg-${PREFIX}-failover" --query "[].{name:name, zone:zones[0]}" -o table 2>/dev/null || true
if az resource show -g "$RES_RG" -n "$VAULT" --resource-type Microsoft.RecoveryServices/vaults >/dev/null 2>&1; then
  COUNT="$(az rest --method get \
    --url "https://management.azure.com/subscriptions/${SUB_ID}/resourceGroups/${RES_RG}/providers/Microsoft.RecoveryServices/vaults/${VAULT}/replicationProtectedItems?api-version=2024-04-01" \
    --query "length(value)" -o tsv 2>/dev/null || echo unknown)"
  echo "Replicated items in ${VAULT}: ${COUNT}"
  if [[ "$COUNT" != "0" ]]; then
    echo "Disable replication first: ${VAULT} > Replicated items > each VM > Disable Replication."
    echo "Wait for the jobs to finish (they remove replica disks), then re-run this script."
    exit 1
  fi
else
  echo "No vault found. Skipping."
fi

# ---------------------------------------------------------------------------
echo
echo "=== Stage 3: service groups (children first) ==="
echo "Deleting a service group removes the grouping only. Member resources are untouched."
if [[ -n "$INITIALS" ]]; then
  for sg in "sg-${INITIALS}-tickets" "sg-${INITIALS}-platform" "sg-${INITIALS}-events"; do
    if confirm "Delete service group ${sg}?"; then
      az service-group delete --name "$sg" --yes 2>/dev/null || \
        echo "   CLI delete failed or extension missing. Delete it in the portal: Service Groups > ${sg} > Delete."
    fi
  done
else
  echo "INITIALS not set. Delete the three service groups in the portal (tickets and platform first, then events)."
fi

# ---------------------------------------------------------------------------
echo
echo "=== Stage 4: resource groups ==="
delete_rg() {
  local rg="$1"
  if az group exists -n "$rg" | grep -q true; then
    echo "--- ${rg} contains:"
    az resource list -g "$rg" --query "[].{name:name, type:type}" -o table
    if confirm "Delete resource group ${rg} and everything in it?"; then
      az group delete -n "$rg" --yes --no-wait
      echo "    deletion started"
    fi
  fi
}
for rg in "${APP_RGS[@]}"; do delete_rg "$rg"; done
echo "Waiting for the app and monitoring resource groups to go (the app's NICs use the platform VNet)..."
for rg in "${APP_RGS[@]}"; do
  az group wait --deleted -n "$rg" 2>/dev/null || true
done
for rg in "${LAST_RGS[@]}"; do delete_rg "$rg"; done

# The drill's assets group might hold other drills if you use IRM elsewhere in
# this subscription, so it's listed and confirmed separately.
if az group exists -n "$DRILL_RG" | grep -q true; then
  echo "--- ${DRILL_RG} (created by the drill) contains:"
  az resource list -g "$DRILL_RG" --query "[].{name:name, type:type, tags:tags}" -o table
  echo "Only delete it if everything listed belongs to this lab."
  if confirm "Delete resource group ${DRILL_RG}?"; then
    az group delete -n "$DRILL_RG" --yes --no-wait
    echo "    deletion started"
  fi
fi

# ---------------------------------------------------------------------------
echo
echo "=== Stage 5: leftovers (run again in 15 minutes to confirm) ==="
echo "Resources still tagged for this lab:"
az resource list --tag project=irm-youtube-demo --query "[].{name:name, rg:resourceGroup, type:type}" -o table
echo
echo "Also check by hand:"
echo "  - Resiliency > Usage plans: no enrolment left for the Ceilidh Tickets service group."
echo "  - Role assignments you added for the recovery plan, drill and health model identities"
echo "    show as 'Identity not found' once those identities are deleted. Remove them."
echo "  - Log Analytics workspaces enter a soft-delete state for 14 days (no ingestion charges)."
echo "  - Your local SSH key ~/.ssh/tixlab_ed25519 can be deleted."
echo "  - Cost Management: check tomorrow that the lab meters have stopped."
