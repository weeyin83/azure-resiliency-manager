# Verified facts, conflicts, uncertainties and assumptions

Status as of **10 December 2026**, for the bigger "Ceilidh Tickets" lab. Source numbers refer to [sources.md](sources.md).

## 1. What I tested myself

Nothing in this project has been deployed to Azure. I had no Azure subscription access, and the workspace couldn't reach Azure or download the Bicep CLI.

| Item | What I did | Result |
|---|---|---|
| Storefront, booking API and ledger (cloud-init) | Parsed the three YAML files. Extracted the Python and ran all three tiers locally, wired together, with the metadata lookup faked | Bookings flowed end to end. Stopping the API and ledger gave "Bookings unavailable" while the storefront stayed up |
| Failover simulation | Restarted the ledger "in zone 2" from a copy missing its last three bookings, plus a half-written last line | The ledger dropped the torn line at start-up and reported it. The booking ids restarted three lower |
| `traffic-check.py` | Ran it through both simulations | It reported the booking outage window, "no failed checks" for the storefront, the API and ledger zone change, and "3 confirmed booking(s) lost". It reported "ledger-unreachable" when only the ledger was down |
| Bicep templates | My own structural check: balanced syntax, every module parameter and output wired, required parameters passed, loaded files present, parameter file matches the template | No problems found. **Not compiled with `az bicep build`, not validated by ARM, not deployed** |
| Shell scripts | `bash -n` syntax check; `sed` substitution in `publish-runbook.sh` tested | Pass. Not run against Azure |
| `get-lab-prices.py` | Compiled | Pass. Not run (no network) |
| PowerShell (`Update-TixDnsRecords.ps1`, `traffic-check.ps1`) | Read through only | **Not executed.** No PowerShell in my workspace |

**Before filming:**
- Run `scripts/deploy.sh`. It runs `az bicep build`, `az deployment sub validate` and `what-if` before asking to deploy.
- Then test the runbook with `DryRun = True`.

## 2. Documented by Microsoft and checked against the page

| Fact | Source |
|---|---|
| IRM's current release focuses on zone resilience; global, non-regional service | S1 |
| Posture, goals and recommendations are free without a usage plan. Drills and recovery plans are paid | S1, S10 |
| Charging for enrolled service groups from 1 December 2026; hourly at a monthly rate; per service group even with a shared plan | S10, S3 |
| Goals plus enrolment is billable | S10 |
| Parent posture includes child service group resources, each counted once | S6 |
| A shared resource is assessed against the higher-tier group's goals | S6 |
| Tier 0 automatically receives the zonal goal | S6, S61 |
| Service groups: public preview, 10 nesting levels, span subscriptions in one tenant, access doesn't flow to members | S12 |
| Members via **Members > + Add**; new members need Rediscover | S64, S6 |
| VM detection rules: multi-zone VMSS, cross-zone recovery, zone-pinned with ZRS data disks | S5 |
| NAT gateway is evaluated for zone redundancy | S5 |
| Standard NAT gateway is single-zone; StandardV2 is zone redundant, same price, no in-place upgrade | S50, S52, S53 |
| Exclusion and attestation reasons and how they're counted | S6 |
| Recommendations show impacted resources, rationale, remediation and a qualitative cost indicator | S7, S22 |
| Recovery plan orchestrates and doesn't protect; zonal only; HA resources excluded automatically | S30, S31 |
| Groups in sequence, resources within a group in parallel; runbook and manual pre and post actions; default runbook timeout 60 minutes | S32 |
| The plan's identity needs Automation Job Operator | S31, S32 |
| Readiness checks every 24 hours and on demand | S33 |
| Failed-over resources added back automatically if the identity has permission; otherwise the Needs Attention code | S33 |
| Site Recovery zone-to-zone: zonal VM, no ZRS disks, different target resource group; same IP only if static and source shut down | S34 |
| Crash-consistent recovery point every 5 minutes; RTO up to an hour; no RPO SLA | S68, S34 |
| Drill faults per resource type; Chaos Studio underneath; 500 resources; one drill per service group; 10-minute default duration | S3, S4 |
| A drill needs a usage plan, a recovery plan, four providers and a health model or SLI | S3 |
| Drill stages: Fault Injection, Failover, Reprotection; Mark step as complete; End execution; HTML report | S11 |
| Reverse failover and reprotect stages exist | S2 |
| Drills fail over through the recovery plan after fault injection completes | S22 |
| Load balancer admin state needs a health probe | S41 |
| Health model identity needs Reader, not assigned automatically | S66 |
| UK South supports Chaos Studio Workspaces | S29 |
| PowerShell 7.4 and 7.6 are the supported Automation runtimes | S54 |
| GA announced 17 November 2026 | S24 |

## 3. Sources that disagree

| Topic | Conflict | What I used |
|---|---|---|
| Preview vs GA, free vs paid | The product page says "PREVIEW" and free [S27]. Learn and the GA post say GA, billed from 1 Dec 2026 [S1, S10, S24] | Learn and the GA post |
| Usage plan tiers | Older localised pages show Basic/Standard; en-us Learn says no tiers [S1, S28] | No tiers |
| Regional resiliency | "Private preview" vs "gated preview" [S24, S25] | "Limited preview", left out |
| Service count | "41 services" for goals and "20 services" for faults in the GA post, vs 36 and 11 types in the matrices [S24, S5, S4] | Don't quote a number |
| Membership API | `targetId` (older how-tos) vs `sourceId` (2026-08-01 reference) [S13, S62] | Portal for the video; the CLI script tries the current shape |
| Recovery plan role names | "Recovery Plan Contributor" vs "Azure Resilience Management Recovery Contributor" [S4, S31] | Check in your tenant |
| Chaos Studio Workspaces status | GA (region page, 1 Dec) vs preview (Microsoft post, 2 Dec) [S29, S61] | Treat as preview |
| SQL forced failover | IRM says "switch the server's active zone" [S4]; the Chaos scenario calls it a geo-replication failover [S59] | Not in this lab; test before claiming |
| Goal assignment flow | Review + Assign vs Assign goals > Save [S6, S17] | Check the live UI |
| Recovery plan exclusions | "Exclude what doesn't need to be in the plan" vs "only HA resources can be excluded" [S32] | Test in the portal |

## 4. Needs checking in your subscription before or while filming

1. **The IRM usage plan rate.** Still not published anywhere I could reach on 10 December. Don't enrol until you've seen it.
2. **Your rights at the root service group,** or a delegated parent.
3. **Whether the Tier 0 auto-goal appears** on Shared platform.
4. **How the shared NAT gateway shows** in both service groups, and what its recommendation says.
5. **How IRM shows the LRS OS disks** (storefront and booking). The script has an ALT line.
6. **Load balancer and public IP detection** with the zone-redundant frontend.
7. **Recommendation wording and cost indicators** for the booking VMs, NAT gateway and SQL.
8. **Site Recovery agent support** for the current Ubuntu 24.04 kernel (fallback F6).
9. **Rehearsal questions Q1 to Q9** in `05-demo-runbook/demo-runbook.md` section 5.2:
   - the Flexible scale set fault
   - VM restart at the end of the window
   - starting failover during the window
   - runbooks and the manual step inside the drill
   - auto-adding failed-over VMs
   - where the reverse stages are
   - health model signals
   - lost bookings
   - Chaos billing
10. **Which recovery point the plan uses,** shown indirectly by the lost-bookings number.
11. **Whether the runtime environment REST calls in `publish-runbook.sh` work** (portal fallback documented).
12. **Health model region availability** in the drop-down.
13. **Which resources the drill creates** and where, for cleanup.
14. **The Resiliency Agent in your tenant,** if you want B-roll.

## 5. Assumptions I made

- **Region UK South.** It has three zones, Chaos Workspaces support and Site Recovery zone-to-zone, and it's close to you.
- **IRM is configured in the portal.** The lab's IaC covers only the underlying resources. This keeps billing under manual control and matches what viewers will see.
- **Operational IRM objects live on the app service group,** which holds its resources directly. The parent is for the roll-up only, because nested behaviour for drills and plans isn't documented.
- **One subscription.** A second subscription can be shown by adding one of its resource groups. Lab resources stay together because a NIC must share a subscription with its VNet.
- **The SQL database and storage accounts are posture examples** and aren't used by the app. The video says so if asked.
- **No PaaS forced failover in the drill.** The reasons: cost, unclear SQL zone semantics, and the app wouldn't use it.
- **Prices:**
  - USD list prices from Microsoft pricing pages (default region, not confirmed as UK South).
  - VM rates from a third-party mirror of the Retail Prices API [S47].
  - Converted at £1 = $1.3006 [S67].
  - Rerun `get-lab-prices.py` for exact GBP.
- **The video is public community content under Sarah Lean / Techielass,** with an employer disclosure.
