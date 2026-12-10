#!/usr/bin/env bash
# ============================================================================
# Deploys the Ceilidh Tickets IRM lab with Bicep at subscription scope.
#   1. Creates an SSH key pair for the lab if you don't have one
#      (the public key goes to the VMs; inbound SSH is never opened).
#   2. Works out your public IP for the storefront NSG rule.
#   3. Builds the Bicep, validates it, shows a what-if, then asks before deploying.
# It does NOT create service groups, goals, the usage plan, Site Recovery
# replication, the recovery plan, the health model or the drill, and it never
# injects faults. See ../portal-setup.md for those.
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")/../bicep"

LOCATION="${LOCATION:-uksouth}"
DEPLOYMENT_NAME="tixlab-$(date +%Y%m%d%H%M)"
KEY_PATH="${TIXLAB_SSH_KEY_PATH:-$HOME/.ssh/tixlab_ed25519}"

if [[ ! -f "${KEY_PATH}.pub" ]]; then
  echo "Creating lab SSH key pair at ${KEY_PATH} (keep the private key to yourself)"
  ssh-keygen -t ed25519 -f "$KEY_PATH" -C "tixlab"
fi
export TIXLAB_SSH_PUBLIC_KEY="$(cat "${KEY_PATH}.pub")"

if [[ -z "${TIXLAB_ALLOWED_SOURCE:-}" ]]; then
  MY_IP="$(curl -s --max-time 10 https://api.ipify.org)"
  export TIXLAB_ALLOWED_SOURCE="${MY_IP}/32"
fi
echo "Storefront HTTP access will be allowed from: ${TIXLAB_ALLOWED_SOURCE}"
echo "(Cloud Shell's IP isn't your laptop's. Set TIXLAB_ALLOWED_SOURCE to the IP you'll browse from.)"

# SQL uses Microsoft Entra-only authentication. Default admin: you.
export TIXLAB_SQL_ADMIN_LOGIN="${TIXLAB_SQL_ADMIN_LOGIN:-$(az ad signed-in-user show --query userPrincipalName -o tsv)}"
export TIXLAB_SQL_ADMIN_OBJECT_ID="${TIXLAB_SQL_ADMIN_OBJECT_ID:-$(az ad signed-in-user show --query id -o tsv)}"
export TIXLAB_OWNER="${TIXLAB_OWNER:-$TIXLAB_SQL_ADMIN_LOGIN}"
export TIXLAB_EXPIRES_ON="${TIXLAB_EXPIRES_ON:-$(date -d '+14 days' +%F 2>/dev/null || date -v+14d +%F)}"

echo "== Build (syntax and type check)"
az bicep build --file main.bicep --stdout > /dev/null

echo "== Validate"
az deployment sub validate --name "$DEPLOYMENT_NAME" --location "$LOCATION" \
  --template-file main.bicep --parameters main.bicepparam --output none

echo "== What-if"
az deployment sub what-if --name "$DEPLOYMENT_NAME" --location "$LOCATION" \
  --template-file main.bicep --parameters main.bicepparam

read -r -p "Deploy the lab now? Type 'yes' to continue: " answer
[[ "$answer" == "yes" ]] || { echo "Stopped. Nothing deployed."; exit 0; }

az deployment sub create --name "$DEPLOYMENT_NAME" --location "$LOCATION" \
  --template-file main.bicep --parameters main.bicepparam \
  --query properties.outputs -o json | tee ../deployment-outputs.json

echo
echo "Deployed. Give cloud-init 2-3 minutes, then open the storefrontUrl output."
echo "Next: scripts/publish-runbook.sh, then python3 scripts/traffic-check.py <trafficCheckBaseUrl> --count 20,"
echo "then ../portal-setup.md."
