# Demo environment: "Ceilidh Tickets"

A small ticket-booking app in **UK South**, built so that all three of the bigger IRM features get a real demo:

- **Service groups:** a parent group, an app group spanning several resource groups, a shared platform group, and a shared resource that sits in two groups.
- **Recovery orchestration:** two VMs that depend on each other, failed over **in order** across two recovery groups. There's a manual step and a runbook that does real work: it repoints DNS.
- **Availability Zone Down Drill:** several fault types at once. There's a storefront that should shrug off the outage and a back end that shouldn't. You can measure downtime and data loss from the customer's side.

> **Lab only.** Use an isolated subscription or resource groups, with no production resources and no real data. Nothing in this folder runs a drill or injects a fault. Drills are started by hand in the portal, after you've approved it (see `../05-demo-runbook/demo-runbook.md`).

## What changed from the first version

The first lab had one resource group in one service group, and a single worker VM that nothing depended on. That was enough to show posture. It wasn't enough to show a service group hierarchy, a recovery plan with an order to it, or a drill where something visibly breaks and comes back.

| | First version | This version |
|---|---|---|
| Service groups | 1 group, 1 resource group | Parent, app and platform groups. The app spans 3 resource groups plus a shared resource |
| Single-zone gaps | 1 worker VM nobody used | Ledger and booking API in zone 1, a shared NAT gateway in zone 1, LRS storage, SQL Basic |
| Recovery plan | 1 VM in the default group | 2 groups in order (ledger, then API), with a manual step and DNS runbooks |
| Drill | Web tier blip, worker failover | Storefront survives, bookings go down, the plan brings them back. Downtime and lost bookings are measured |
| Approximate lab cost | about £2.30 a day | about £4.20 a day, plus whatever the IRM usage plan costs (see `../05-demo-runbook/costs-and-cleanup.md`) |

## Why Bicep, not Terraform

Bicep. Terraform offers no technical advantage here:

- `azurerm` has no resources for service groups or IRM, so Terraform would need `azapi_resource` for those anyway.
- Every lab resource is a stable Azure type that Bicep handles natively, with `what-if` before deploy.
- The IRM configuration deliberately **isn't** in IaC:
  - Service groups need tenant-scope deployment rights, and the membership API changed shape in 2026.
  - Goals plus usage plan enrolment would **start billing on deploy**.
  - A recovery plan or drill resource also counts as a billable artifact.

  You configure IRM in the portal, which is also what the video shows. There's an optional, untested CLI script for the service groups.

## Architecture

```mermaid
flowchart LR
  user([Presenter's IP only]) -->|HTTP 80| pip[Public IP<br/>zones 1-3]
  subgraph WEB[rg-tix-web: storefront, highly available]
    pip --> lb[Standard Load Balancer<br/>probe /health]
    lb --> w1[web VM z1]
    lb --> w2[web VM z2]
    lb --> w3[web VM z3]
  end
  subgraph BOOK[rg-tix-booking: legacy booking engine, zone 1 only]
    api[vm-tix-api<br/>booking API, zone 1]
    led[(vm-tix-ledger<br/>bookings on disk, zone 1)]
  end
  subgraph PLAT[rg-tix-platform: shared platform]
    dns{{tix.internal<br/>private DNS}}
    nat[NAT gateway<br/>Standard, zone 1]
    vnet[VNet + NSGs]
  end
  subgraph DATA[rg-tix-data: posture examples]
    zrs[(Storage ZRS)]
    lrs[(Storage LRS)]
    sql[(SQL Basic)]
  end
  subgraph RES[rg-tix-resilience]
    rsv[Recovery Services vault]
    aa[Automation<br/>DNS runbooks]
  end
  fo[rg-tix-failover<br/>failed-over VMs land here, zone 2]
  w1 & w2 & w3 -->|api.tix.internal:8080| api
  api -->|ledger.tix.internal:8081| led
  led -. Site Recovery zone-to-zone .-> rsv
  api -. Site Recovery zone-to-zone .-> rsv
  rsv -. failover .-> fo
  aa -. repoints records .-> dns
```

### How the app works

Each tier is a small Python web server (standard library only, so nothing is installed at boot):

- **Storefront** (every scale set VM, port 80). It shows which zone served you and whether bookings are working.
  - `/zone` returns one line of text for the traffic checker.
  - `POST /book` makes a booking.
  - `/health` is the load balancer probe. It checks the web server only, so a back-end outage can't take the storefront out of rotation.
- **Booking API** (`vm-tix-api`, port 8080). It takes a booking and asks the ledger to record it. It finds the ledger at `ledger.tix.internal`.
- **Ledger** (`vm-tix-ledger`, port 8081). It appends each booking to a file and `fsync`s it before confirming, so a confirmed booking is on disk. Site Recovery replicates that disk to another zone.

`scripts/traffic-check.py` makes a booking every second and checks the storefront at the same time. When you stop it, it prints:
- how long the storefront was down (should be zero)
- how long bookings were down
- which zone the ledger answered from before and after
- **how many confirmed bookings were lost**. If the failed-over ledger starts handing out ids it already confirmed, the bookings in between didn't make it across. That's your recovery point, measured from the customer's side.

### What each resource is for

| Resource | Config | Expected IRM state (verify) | Its job in the video |
|---|---|---|---|
| `vmss-tix-web` + 3 VMs | Flexible scale set, zones 1-3, `Standard_B2ats_v2`, Ubuntu 24.04, Trusted launch | **Zone resilient** | The part that survives the drill without help |
| `lbe-tix-web` | Standard LB, probe `/health` every 5 s | **Zone resilient** | Drill fault: admin state Down for the zone |
| `pip-tix-web` | Standard, zones 1-3 | **Zone resilient** | Zone-redundant entry point |
| `vm-tix-ledger` | Zone 1, LRS disk, static IP 10.42.2.10 | **Non zone-resilient**, then **Zone resilient** once Site Recovery protects it | Recovery group 1. Its disk holds the bookings |
| `vm-tix-api` | Zone 1, LRS disk, static IP 10.42.2.11 | **Non zone-resilient**, then **Zone resilient** | Recovery group 2. It has to come back after the ledger |
| `ng-tix-shared` | NAT gateway, **Standard SKU, zone 1**, owned by "platform" | **Non zone-resilient** in both the app and platform groups | The shared dependency the app team can't fix. The fix is a StandardV2 NAT gateway (zone redundant, same price) |
| `tix.internal` | Private DNS zone, records `ledger` and `api`, TTL 10 s | Filtered out of discovery | How the app finds its back end. The recovery plan's runbooks repoint it |
| `vnet-tix`, NSGs | Two private subnets | Not evaluated, or filtered out | Plumbing |
| `stassets...` | Storage, **ZRS** | **Zone resilient** | A data store done right |
| `stexport...` | Storage, **LRS** | **Non zone-resilient**, then **Excluded** | Regenerable exports. Shows exclusion as a business decision |
| `sqldb-tix-reporting` | Azure SQL **Basic** | **Non zone-resilient** | The gap whose fix costs real money. Accepted as a known risk |
| `rsv-tix-z2z` | Recovery Services vault | Outside the service groups | Site Recovery for the two booking VMs |
| `aa-tix-recovery` | Automation, system identity, local auth off | Outside the service groups | Runs `Update-TixDns-Ledger` and `Update-TixDns-Api` as recovery plan post-steps |
| `rg-tix-failover` | Empty resource group | n/a | Site Recovery's failover target (it must differ from the source group) |

The SQL database and storage accounts aren't used by the app. They're there so goals and recommendations have a realistic spread of gaps. Say so if anyone asks.

### How each feature uses the lab

| Feature | What you show | Resources involved |
|---|---|---|
| **Service groups** | Parent "Events business" > child "Ceilidh Tickets", plus "Shared platform". The app group pulls in three resource groups and one individual resource. The NAT gateway sits in two groups | All app RGs, the NAT gateway, the platform RG |
| **Goals and posture** | A zonal goal on the app and on the parent. Resilient, non-resilient and not-evaluated resources, and the parent's roll-up | Everything |
| **Recommendations** | Booking VMs (Site Recovery or redesign), NAT gateway (StandardV2), SQL (tier change, cost), LRS storage (exclude) | Gaps |
| **Exclusion** | `stexport...` excluded, with "Zone resiliency not required" as the reason | LRS storage |
| **Recovery plan** | Group 1: ledger (pre-step: manual "confirm zone 1 ledger is stopped"; post-step: DNS runbook). Group 2: API (post-step: DNS runbook). Readiness check | Booking VMs, vault, Automation, DNS |
| **Drill** | Faults on the scale set, load balancer and booking VMs. Failover through the plan, reprotect, report. Health model plus the traffic checker | Everything in the app group |

### Security choices

- There's no inbound SSH or RDP and no public IPs on VMs. Port 80 on the storefront is open to **your IP only**.
- The booking subnet accepts 8080 from the storefront subnet and 8081 from itself, and nothing else.
- If you need a shell, use `az vm run-command invoke`.
- SSH key authentication only. The private key stays on your machine.
- Both subnets are private (`defaultOutboundAccess: false`). Outbound goes through the NAT gateway, because the Site Recovery agent needs it. The booking subnet also has a storage service endpoint, so replication traffic to the cache storage account isn't charged as NAT data.
- Trusted launch (Secure Boot and vTPM) is on every VM.
- Storage: no public blob access, no shared keys, TLS 1.2, firewall default deny.
- SQL: Microsoft Entra-only authentication, public network access disabled, no SQL password.
- Automation account:
  - Local auth is disabled.
  - Its identity has **Reader** on the booking and failover groups only.
  - It has **Private DNS Zone Contributor** on the one zone, and nothing else.
- Everything is tagged `project=irm-youtube-demo`, with `owner`, `expiresOn` and `do-not-use-for-production=true`.

## Files

```
04-demo-environment/
  bicep/
    main.bicep                  subscription scope: 6 resource groups + modules + role assignments
    main.bicepparam             parameters; personal values come from environment variables
    modules/platform.bicep      NSGs, VNet, NAT gateway (zone 1), private DNS zone and records
    modules/web-tier.bicep      zone-redundant public IP, Standard LB, Flexible scale set across zones
    modules/booking-vm.bicep    one zonal VM with a static IP (used for the ledger and the API)
    modules/data-tier.bicep     ZRS + LRS storage, SQL Basic (Entra-only)
    modules/resilience.bicep    Recovery Services vault, Automation account and its variables
    modules/rg-role-assignment.bicep, modules/dns-zone-role.bicep
    cloud-init/web-server.yaml  storefront
    cloud-init/booking-api.yaml booking API
    cloud-init/ledger.yaml      ledger
    runbooks/Update-TixDnsRecords.ps1   the recovery plan's DNS step (PowerShell 7.4)
  scripts/
    preflight.sh                read-only checks: SKUs per zone, zone mapping, providers, your roles
    deploy.sh                   build, validate, what-if, confirm, deploy
    publish-runbook.sh          PowerShell 7.4 runtime + the three DNS runbooks
    servicegroup-cli.sh         optional CLI alternative for the service group hierarchy (untested)
    traffic-check.py / .ps1     storefront + booking checks, outages and lost bookings
    get-lab-prices.py           current GBP list prices from the Retail Prices API
    cleanup.sh                  staged, confirm-each-step cleanup
  portal-setup.md               everything Bicep doesn't do, in order
  access-and-permissions.md     least-privilege roles, identities, temporary access
```

## Deploy

**Prerequisites:**
- Azure CLI 2.75 or later (for the `resiliency` and `relationship` extensions)
- Bicep CLI
- Python 3.8 or later
- a subscription you can use as a lab

Use Cloud Shell (Bash) or WSL/macOS/Linux. If you deploy from Cloud Shell, set `TIXLAB_ALLOWED_SOURCE` to your laptop's public IP, because Cloud Shell's IP isn't the one you'll browse from.

```bash
cd 04-demo-environment/scripts
chmod +x *.sh

# 1. Read-only checks. Fix anything flagged before continuing.
./preflight.sh

# 2. Register providers you'll need later (free; the drill ones take 15-20 minutes).
REGISTER=true ./preflight.sh

# 3. Deploy. Shows a what-if and asks before creating anything.
#    Optional: TIXLAB_ALLOWED_SOURCE=203.0.113.10/32  TIXLAB_EXPIRES_ON=2026-12-31
./deploy.sh

# 4. Publish the DNS runbooks, then test one with DryRun = True in the portal.
./publish-runbook.sh

# 5. Check the app end to end (give cloud-init 2-3 minutes).
python3 traffic-check.py "$(jq -r .trafficCheckBaseUrl.value ../deployment-outputs.json)" --count 20
```

You should see the storefront answering from zones 1, 2 and 3 and every booking succeeding, with the API and ledger in zone 1. Then work through [portal-setup.md](portal-setup.md).

### If something fails

| Symptom | Likely cause | Fix |
|---|---|---|
| `SkuNotAvailable` or zone errors | Size not offered in a zone for your subscription | Pick another size from `preflight.sh`, for example `Standard_B2ts_v2` or `Standard_B2s_v2` |
| `ZonalAllocationFailed` | Azure has insufficient live capacity for the requested size in a zone, even if preflight lists it as supported | Change `webVmSize` and/or `bookingVmSize` in `main.bicepparam` to an alternative suggested by Azure (for example `Standard_D2ls_v5`), check availability and quota, then rerun `deploy.sh`. Capacity is not guaranteed by preflight or what-if. Alternative sizes can cost more |
| `readEnvironmentVariable` error at build | Environment variables not set | Use `deploy.sh`, or export the variables listed in `main.bicepparam` |
| SQL `InvalidPrincipal` or admin errors | Entra lookup failed (guest or service principal) | Set `TIXLAB_SQL_ADMIN_LOGIN` and `TIXLAB_SQL_ADMIN_OBJECT_ID`, or `deploySql = false` |
| Role assignment `AuthorizationFailed` | You can't assign roles | Set `assignAutomationRoles = false` and ask an admin to grant the two roles in `access-and-permissions.md` |
| Storefront loads but says "Bookings unavailable: api-unreachable" | API VM still booting, or the DNS record or NSG is wrong | Wait 3 minutes. Then `az vm run-command invoke -g rg-tix-web --name <web VM> --command-id RunShellScript --scripts "getent hosts api.tix.internal; curl -s api.tix.internal:8080/status"` |
| "ledger-unreachable" | Ledger VM still booting, or the NSG rule | `... --scripts "systemctl status tix-ledger"` on the ledger VM |
| Page doesn't load at all | cloud-init still running, or your public IP changed | Wait, then redeploy with the new `TIXLAB_ALLOWED_SOURCE` |
| `publish-runbook.sh` REST errors | Runtime environment API not available to you | Use the portal route in the script's header |

## What this code doesn't do (see portal-setup.md)

- Service groups, hierarchy and membership
- Goals, exclusions and attestation
- Site Recovery zone-to-zone on the ledger and API
- Usage plan and enrolment (**starts IRM billing**)
- Recovery plan, health model and drill (**billable artifacts**)

## Test status (10 December 2026)

| Item | Status |
|---|---|
| Storefront, booking API and ledger code | **Run locally.** Bookings flow end to end. I stopped the ledger and API, then restarted the ledger from a copy missing its last three bookings plus a torn last line. The checker reported the booking outage, the zone change and "3 confirmed bookings lost". The ledger dropped the torn line at start-up |
| `traffic-check.py` | **Run locally** against the above |
| Cloud-init YAML | Parsed as YAML; files extracted and run. **Not booted on Azure** |
| Bicep | **Structure-checked** with my own checker: balanced syntax, every module parameter and output wired, files present. **Not compiled with the Bicep CLI, validated or deployed** (no Azure access from my workspace). `deploy.sh` runs build, validate and what-if before it asks |
| Shell scripts | `bash -n` syntax check only |
| `Update-TixDnsRecords.ps1`, `traffic-check.ps1` | **Not run.** No PowerShell in my workspace |
| `publish-runbook.sh` REST calls | **Not run.** API shapes from Microsoft Learn, portal fallback included |
