#!/usr/bin/env bash
# ============================================================================
# Health models demo: breaks and fixes the Ceilidh Tickets app in small,
# reversible ways so the health model has something to show. Lab only. Every breaking step asks
# first, and every action is logged with a UTC time in break-fix-log.csv so
# you can line it up with the health model's Timeline.
#
#   ./break-fix.sh status            storefront answer + VM power states
#   ./break-fix.sh storefront-down   stop the web app on the zone 1 storefront VM
#   ./break-fix.sh storefront-up
#   ./break-fix.sh bookings-down     stop the booking API service (VM stays running)
#   ./break-fix.sh bookings-up
#   ./break-fix.sh ledger-vm-stop    power off the ledger VM (the "Unknown" lesson)
#   ./break-fix.sh ledger-vm-start
#   ./break-fix.sh restore           start everything again
#
# Uses "az vm run-command invoke", so no SSH and no open ports. Each call
# takes 20 to 60 seconds. Never run this during an IRM drill.
# ============================================================================
set -euo pipefail

PREFIX="${PREFIX:-tix}"
WEB_RG="rg-${PREFIX}-web"
BOOK_RG="rg-${PREFIX}-booking"
API_VM="vm-${PREFIX}-api"
LEDGER_VM="vm-${PREFIX}-ledger"
LOG="$(dirname "$0")/break-fix-log.csv"
[[ -f "$LOG" ]] || echo "utc_time,action" > "$LOG"

log() { echo "$(date -u +%FT%TZ),$1" >> "$LOG"; echo "[$(date -u +%T) UTC] $1"; }
confirm() { read -r -p "$1 Type 'yes' to continue: " a; [[ "$a" == "yes" ]]; }
run_on() { # rg vm "command"
  az vm run-command invoke -g "$1" -n "$2" --command-id RunShellScript --scripts "$3" \
    --query "value[0].message" -o tsv | sed -n '/\[stdout\]/,/\[stderr\]/p' | sed '1d;$d'
}
zone1_web_vm() {
  az vm list -g "$WEB_RG" --query "[?zones[0]=='1'].name | [0]" -o tsv
}
storefront_ip() {
  az network public-ip show -g "$WEB_RG" -n "pip-${PREFIX}-web" --query ipAddress -o tsv
}

case "${1:-}" in
  status)
    ip="$(storefront_ip)"
    echo "Storefront /zone (5 requests, may hit different zones):"
    for _ in 1 2 3 4 5; do curl -s --max-time 5 "http://${ip}/zone" || echo "no answer"; done
    echo; echo "VM power states:"
    az vm list -d --query "[?resourceGroup=='${WEB_RG^^}' || resourceGroup=='${WEB_RG}' || resourceGroup=='${BOOK_RG^^}' || resourceGroup=='${BOOK_RG}'].{vm:name, zone:zones[0], power:powerState}" -o table
    ;;
  storefront-down)
    vm="$(zone1_web_vm)"
    confirm "Stop the storefront app on ${vm} (zone 1)? The VM keeps running." || exit 0
    log "storefront-down ${vm}"
    run_on "$WEB_RG" "$vm" "systemctl stop tix-storefront; systemctl is-active tix-storefront || true"
    ;;
  storefront-up)
    vm="$(zone1_web_vm)"
    log "storefront-up ${vm}"
    run_on "$WEB_RG" "$vm" "systemctl start tix-storefront; systemctl is-active tix-storefront"
    ;;
  bookings-down)
    confirm "Stop the booking API service on ${API_VM}? Customers can't book until bookings-up." || exit 0
    log "bookings-down ${API_VM}"
    run_on "$BOOK_RG" "$API_VM" "systemctl stop tix-api; systemctl is-active tix-api || true"
    ;;
  bookings-up)
    log "bookings-up ${API_VM}"
    run_on "$BOOK_RG" "$API_VM" "systemctl start tix-api; systemctl is-active tix-api"
    ;;
  ledger-vm-stop)
    confirm "Power off ${LEDGER_VM} (stop, not deallocate)? Bookings go down." || exit 0
    log "ledger-vm-stop ${LEDGER_VM}"
    az vm stop -g "$BOOK_RG" -n "$LEDGER_VM" --output none
    ;;
  ledger-vm-start)
    log "ledger-vm-start ${LEDGER_VM}"
    az vm start -g "$BOOK_RG" -n "$LEDGER_VM" --output none
    ;;
  restore)
    log "restore"
    az vm start -g "$BOOK_RG" -n "$LEDGER_VM" --output none
    run_on "$BOOK_RG" "$LEDGER_VM" "systemctl start tix-ledger; systemctl is-active tix-ledger"
    run_on "$BOOK_RG" "$API_VM" "systemctl start tix-api; systemctl is-active tix-api"
    run_on "$WEB_RG" "$(zone1_web_vm)" "systemctl start tix-storefront; systemctl is-active tix-storefront"
    echo "Now run: ./break-fix.sh status"
    ;;
  *)
    sed -n '2,20p' "$0"; exit 1 ;;
esac
