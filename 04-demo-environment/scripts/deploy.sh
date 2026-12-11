#!/usr/bin/env bash
# ============================================================================
# Deploys the Ceilidh Tickets lab with Bicep at subscription scope: one
# deployment for both demos (IRM, and Azure Monitor health models).
#   1. Creates an SSH key pair for the lab if you don't have one
#      (the public key goes to the VMs; inbound SSH is never opened).
#   2. Works out your public IP for the storefront NSG rule.
#   3. Builds the Bicep, validates it, shows a what-if, then asks before deploying.
#
# Safe to rerun over a running lab. If the lab already exists it:
#   - refuses while the booking VMs are failed over (a redeploy would point
#     DNS back at the zone 1 copies),
#   - reuses the SSH public key already on the VMs, the storefront's allowed
#     IP and the owner/expiresOn tags, so none of those change by accident,
#   - shows only what would change, and tells you what to expect.
#
# It does NOT create service groups, goals, the usage plan, Site Recovery
# replication, the recovery plan, the health model or the drill, and it never
# injects faults. See ../portal-setup.md and ../health-models-setup.md.
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")/../bicep"

LOCATION="${LOCATION:-uksouth}"   # where the deployment record is kept, not the lab's region
PREFIX="${PREFIX:-tix}"           # must match prefix in main.bicepparam
DEPLOYMENT_NAME="tixlab-$(date +%Y%m%d%H%M)"
KEY_PATH="${TIXLAB_SSH_KEY_PATH:-$HOME/.ssh/tixlab_ed25519}"

LAB_EXISTS=false
if az group exists -n "rg-${PREFIX}-booking" | grep -q true; then
  LAB_EXISTS=true
  echo "== The lab already exists. This run updates it in place."
  FAILED_OVER="$(az vm list -g "rg-${PREFIX}-failover" --query "length(@)" -o tsv 2>/dev/null || echo 0)"
  if [[ "${FAILED_OVER:-0}" != "0" ]]; then
    echo "rg-${PREFIX}-failover holds ${FAILED_OVER} VM(s): the booking engine is failed over."
    echo "Restore to baseline first (demo runbook, section 5.7). Redeploying now would"
    echo "point the DNS records back at the zone 1 copies."
    exit 1
  fi
fi

# SSH public key. On an existing lab, reuse the key the VMs already have:
# a different key would make Azure reject the update.
EXISTING_KEY=""
if [[ "$LAB_EXISTS" == "true" ]]; then
  EXISTING_KEY="$(az vm show -g "rg-${PREFIX}-booking" -n "vm-${PREFIX}-ledger" \
    --query "osProfile.linuxConfiguration.ssh.publicKeys[0].keyData" -o tsv 2>/dev/null || true)"
fi
if [[ -n "$EXISTING_KEY" ]]; then
  export TIXLAB_SSH_PUBLIC_KEY="$EXISTING_KEY"
  echo "Reusing the SSH public key already on the lab VMs."
else
  if [[ ! -f "${KEY_PATH}.pub" ]]; then
    echo "Creating lab SSH key pair at ${KEY_PATH} (keep the private key to yourself)"
    ssh-keygen -t ed25519 -f "$KEY_PATH" -C "tixlab"
  fi
  export TIXLAB_SSH_PUBLIC_KEY="$(cat "${KEY_PATH}.pub")"
fi

# Storefront access. On an existing lab, keep the current rule unless you set
# TIXLAB_ALLOWED_SOURCE (for example because your IP has changed).
if [[ -z "${TIXLAB_ALLOWED_SOURCE:-}" && "$LAB_EXISTS" == "true" ]]; then
  CURRENT_SOURCE="$(az network nsg rule show -g "rg-${PREFIX}-platform" --nsg-name "nsg-${PREFIX}-web" \
    -n Allow-HTTP-From-Presenter --query sourceAddressPrefix -o tsv 2>/dev/null || true)"
  [[ -n "$CURRENT_SOURCE" ]] && export TIXLAB_ALLOWED_SOURCE="$CURRENT_SOURCE"
fi
if [[ -z "${TIXLAB_ALLOWED_SOURCE:-}" ]]; then
  MY_IP="$(curl -s --max-time 10 https://api.ipify.org)"
  export TIXLAB_ALLOWED_SOURCE="${MY_IP}/32"
fi
echo "Storefront HTTP access will be allowed from: ${TIXLAB_ALLOWED_SOURCE}"
echo "(Cloud Shell's IP isn't your laptop's. Set TIXLAB_ALLOWED_SOURCE to the IP you'll browse from.)"

# SQL uses Microsoft Entra-only authentication. Default admin: you.
export TIXLAB_SQL_ADMIN_LOGIN="${TIXLAB_SQL_ADMIN_LOGIN:-$(az ad signed-in-user show --query userPrincipalName -o tsv)}"
export TIXLAB_SQL_ADMIN_OBJECT_ID="${TIXLAB_SQL_ADMIN_OBJECT_ID:-$(az ad signed-in-user show --query id -o tsv)}"
# Tags. On an existing lab, keep the current values so every resource doesn't
# show a tag change.
if [[ "$LAB_EXISTS" == "true" ]]; then
  [[ -z "${TIXLAB_OWNER:-}" ]] && TIXLAB_OWNER="$(az group show -n "rg-${PREFIX}-web" --query tags.owner -o tsv 2>/dev/null || true)"
  [[ -z "${TIXLAB_EXPIRES_ON:-}" ]] && TIXLAB_EXPIRES_ON="$(az group show -n "rg-${PREFIX}-web" --query tags.expiresOn -o tsv 2>/dev/null || true)"
fi
export TIXLAB_OWNER="${TIXLAB_OWNER:-$TIXLAB_SQL_ADMIN_LOGIN}"
export TIXLAB_EXPIRES_ON="${TIXLAB_EXPIRES_ON:-$(date -d '+14 days' +%F 2>/dev/null || date -v+14d +%F)}"

# Health models demo: where the health model's alerts are emailed.
if [[ -z "${TIXLAB_ALERT_EMAIL:-}" ]]; then
  TIXLAB_ALERT_EMAIL="$(az ad signed-in-user show --query mail -o tsv 2>/dev/null || true)"
  [[ -z "$TIXLAB_ALERT_EMAIL" || "$TIXLAB_ALERT_EMAIL" == "None" ]] && TIXLAB_ALERT_EMAIL="$TIXLAB_SQL_ADMIN_LOGIN"
fi
export TIXLAB_ALERT_EMAIL
echo "Health model alerts will be emailed to: ${TIXLAB_ALERT_EMAIL}"

echo "== Build (syntax and type check)"
az bicep build --file main.bicep --stdout > /dev/null

echo "== Validate"
az deployment sub validate --name "$DEPLOYMENT_NAME" --location "$LOCATION" \
  --template-file main.bicep --parameters main.bicepparam --output none

echo "== What-if (only resources that would change are listed)"
az deployment sub what-if --name "$DEPLOYMENT_NAME" --location "$LOCATION" \
  --template-file main.bicep --parameters main.bicepparam \
  --exclude-change-types NoChange Ignore

if [[ "$LAB_EXISTS" == "true" ]]; then
  cat <<'EXPECT'

Updating a running lab. Expect only:
  + Create  rg-tix-monitoring, a Log Analytics workspace, Application Insights,
            the availability test and the action group (first run only)
  ~ Modify  nsg-tix-web: one new rule, Allow-HTTP-From-AppInsights-Availability
  ~ Modify  lines on properties Azure never reads back (a VM's customData, for
            example) are what-if noise. Azure refuses a real customData or SSH
            key change on an existing VM: the update fails, the VM is untouched.
Type anything other than 'yes' if you see:
  - Delete on anything
  - a change to a VM's image, size, zone or disks
  - a change to the private DNS records (the VMs may be failed over)
  - a change to the presenter rule you didn't ask for
EXPECT
fi

read -r -p "Deploy the lab now? Type 'yes' to continue: " answer
[[ "$answer" == "yes" ]] || { echo "Stopped. Nothing deployed."; exit 0; }

az deployment sub create --name "$DEPLOYMENT_NAME" --location "$LOCATION" \
  --template-file main.bicep --parameters main.bicepparam \
  --query properties.outputs -o json | tee ../deployment-outputs.json

echo
if [[ "$LAB_EXISTS" == "true" ]]; then
  echo "Updated. Give the availability test 10 to 15 minutes, then check"
  echo "appi-${PREFIX}-storefront > Availability: every location should be passing."
else
  echo "Deployed. Give cloud-init 2-3 minutes, then open the storefrontUrl output."
  echo "Next: scripts/publish-runbook.sh, then python3 scripts/traffic-check.py <trafficCheckBaseUrl> --count 20."
fi
echo "Demo guides: ../portal-setup.md (IRM) and ../health-models-setup.md (health models)."
