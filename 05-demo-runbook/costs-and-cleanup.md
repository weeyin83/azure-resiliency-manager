# Costs and cleanup

## Pricing assumptions

- **Date:** 10 December 2026. **Region:** UK South. Pay-as-you-go **list** prices, before any agreement discounts, credits or VAT.
- Microsoft's pages mostly show **USD**:
  - The Retail Prices API couldn't be reached from my research tools.
  - VM hourly rates come from a third-party mirror of the Retail Prices API (AzureSpeed, checked 1 December 2026).
  - Other prices come from Microsoft's pricing pages at their default region, which may not be UK South.
- GBP uses **£1 = $1.3006** (FT, 08:20 GMT, 10 December 2026). Microsoft converts at its own monthly rate, so treat the pounds as indicative.
- For exact GBP, run `python3 04-demo-environment/scripts/get-lab-prices.py`.
- Every figure below was calculated with code, using 730 hours a month.

## 1. The lab itself (charges while deployed)

| Resource | List price used | Per day | Per week |
|---|---|---|---|
| 3 x `Standard_B2ats_v2` Linux (storefront) | $0.0106/hour each | $0.76 | $5.34 |
| 2 x `Standard_B2als_v2` Linux (ledger, API) | $0.0425/hour each | $2.04 | $14.28 |
| 5 x Standard SSD E4 LRS OS disks | $2.40/month each | $0.39 | $2.76 |
| Standard Load Balancer (up to 5 rules) | $0.025/hour | $0.60 | $4.20 |
| 2 x Standard static public IPv4 (storefront, NAT) | $0.005/hour each | $0.24 | $1.68 |
| NAT gateway | $0.045/hour + $0.045/GB processed | $1.08 | $7.56 |
| Private DNS zone | $0.50/month + $0.40 per million queries | $0.02 | $0.12 |
| Azure SQL Database Basic | $4.8971/month | $0.16 | $1.13 |
| 2 x storage accounts (empty), Recovery Services vault (empty), Automation (under 500 free minutes), VNet, NSGs | free at this size | $0 | $0 |
| **Lab total** | | **$5.30 (about £4.07)** | **$37.07 (about £28.50)** |

The NAT gateway costs more than any single VM, and it's there to make a point about shared dependencies. Its data charge stays small: the booking subnet has a storage service endpoint, so Site Recovery's replication traffic doesn't go through the NAT gateway.

## 2. Extras once you start stages B and C

| Item | Cost | Per day | Per week |
|---|---|---|---|
| Site Recovery, 2 protected VMs | $25/month each, **free for the first 31 days** | $0 | $0 |
| Site Recovery replica disks, 2 x E4 equivalent | $2.40/month each | $0.16 | $1.10 |
| Cache storage and recovery point snapshots | Per GB used. Tiny for 30 GB disks with little churn | pennies | pennies |
| Health model `hm-tix-zone-demo`, 3 metric signals (**only if you build it**; reusing `hm-ceilidh-tickets` costs nothing extra here) | $0.30 per signal per month. Resource Health signals are free | $0.03 | $0.21 |
| Log Analytics (created by the drill) | $2.30/GB after 5 GB a month free per billing account | ~$0 | ~$0 |
| Automation runbook minutes | 500 free minutes a month. A DNS runbook run takes about a minute | $0 | $0 |
| Chaos Studio, **if** IRM drill faults meter through it (not documented) | $0.10 per action-minute. About 4 fault targets x 10 minutes = **$4.00 (about £3.08) per run**. At 30 minutes it's $12 | $4 per run | $8 for 2 runs |
| **IRM usage plan** | **Rate not published where I could read it.** Charged hourly at a monthly rate per enrolled service group | monthly rate x 0.0329 | monthly rate x 0.2301 |

**Lab plus extras, excluding IRM and Chaos:** about **$5.48 (£4.22) a day**, or **$38.38 (£29.51) a week**.

**For the 3.5-day recording window** (Day 0 afternoon to Day 3 evening): about **$19.21 (£14.77)**, plus Chaos if it applies, plus IRM.

**With the health models demo's monitoring pieces** (deployed with the lab by default): drop the $0.03 `hm-tix-zone-demo` line and add about $1.02 (£0.78) a day for the availability test and about 30 metric signals. That makes about **$6.47 (£4.98) a day**, **$45.31 (£34.84) a week**, or **$22.66 (£17.42)** for the 3.5-day window, plus Chaos and IRM. Set `deployMonitoring = false` if you only want the IRM demo.

**IRM:** enrol on the morning of Day 2 and unenrol when Day 3's restore is done. That's about 31 hours, or **0.0425 of a month**. At a monthly rate of R, that's R x 0.0425. Only Ceilidh Tickets is enrolled. The parent and platform groups keep their goals for free.

## 3. The cost of fixing gaps (talking points, not lab spend)

| Gap | Fix | Cost |
|---|---|---|
| Ledger and API | Site Recovery zone-to-zone | $25 per VM per month after 31 days, plus replica disks and snapshots. For two VMs, $50 (about £38) a month |
| | Or redesign as a scale set across zones | More VMs, and the app has to cope with more than one ledger. That's an application change, not a setting |
| NAT gateway | StandardV2 NAT gateway | **Same price as Standard**, plus a StandardV2 public IP. Can't be upgraded in place, so it's a rebuild and a subnet swap |
| SQL Basic | A tier that supports zone redundancy | General Purpose serverless on the pricing page's default region: $0.0001450 per vCore-second locally redundant, $0.0002319 zone redundant. About 1.6 times the compute price, before you count the jump from Basic |
| LRS storage | ZRS | More per GB than LRS. Check the cost indicator on the recommendation |

The IRM charge and the underlying resource costs are **separate**. IRM bills for drills and recovery plans existing. Your resources bill for being zone resilient.

## 4. How long you'll need the lab

| Phase | Time |
|---|---|
| Deploy, publish runbooks, check | 45 minutes |
| Service groups, goals, before posture | 1 to 2 hours, plus waiting for discovery |
| Recommendations | A few hours after goals. Capture them before enabling Site Recovery |
| Site Recovery initial replication (2 VMs) | 30 to 60 minutes. Overnight is safest for posture to refresh |
| Paid set-up: usage plan, health model, plan, drill (providers take 15 to 20 minutes) | 2 to 3 hours |
| Rehearsal drill and restore to baseline | 2 to 3.5 hours |
| Recorded drill and restore | 2 to 3.5 hours |
| **Total** | **3 working days**. Budget a week in case of retakes |

## 5. Keeping spend down

- **Enrol in the usage plan as late as possible** (Day 2) and **unenrol the same day you finish** (Day 3). Enrolment plus goals is enough to be billed.
- Enrol **only** Ceilidh Tickets.
- Record all the free stages first.
- Keep the drill at 10 minutes unless the rehearsal says otherwise (section 5.5 of the runbook).
- Between sessions you *can* deallocate the storefront scale set (`az vmss deallocate -g rg-tix-web -n vmss-tix-web`). **Don't** deallocate the booking VMs while Site Recovery is protecting them before the drill: replication health suffers.
- Delete everything within 31 days of enabling Site Recovery, so it never starts charging.
- Set a budget alert on the lab, for example £40 for the month.

## 6. Things that keep charging if left behind

| Resource | Where | Why it's easy to miss |
|---|---|---|
| **Usage plan enrolment** with goals | Ceilidh Tickets service group / `rg-tix-resilience` | Billed with goals alone, even after you delete the drill and plan |
| Drill or recovery plan | Ceilidh Tickets service group | Each is a billable artifact while it exists |
| NAT gateway and its public IP | `rg-tix-platform` | Bills by the hour even with no traffic |
| VMs, disks, load balancer, public IP | `rg-tix-web`, `rg-tix-booking` | The obvious ones |
| **Failed-over VMs and their disks** | `rg-tix-failover` | Easy to forget if the last thing you did was a failover |
| Replica disks and cache storage | `rg-tix-resilience` / wherever Site Recovery put them | Created by Site Recovery, not by Bicep |
| Chaos Workspace, Log Analytics, Automation | `AzureResilienceManagementDrills` (or the group you chose) | Created by the drill |
| Health model metric signals | `rg-tix-monitoring` for `hm-ceilidh-tickets`, or `rg-tix-resilience` if you built `hm-tix-zone-demo` | Small, but monthly |
| Availability test, Application Insights, Log Analytics workspace | `rg-tix-monitoring` | The test bills every run until it's deleted. `cleanup.sh` removes this group in stage 4 |
| SQL Basic | `rg-tix-data` | Small, but monthly |

## 7. Cleanup order

Run `04-demo-environment/scripts/cleanup.sh` with `INITIALS=<i>`. It asks before every step. The order matters:

1. **Back to baseline first.** The booking VMs should be running in zone 1 in `rg-tix-booking`, not in `rg-tix-failover`. Don't delete anything you'd need to restore while a failover is half done.
2. **Stop IRM billing:** end any drill run and delete the drill, delete the recovery plan, remove the usage plan enrolment, delete the usage plan resource.
3. **Undo Site Recovery:** disable replication on both VMs. A vault with replicated items can't be deleted, and disabling removes the replica disks.
4. **Delete the service groups**, children first: Ceilidh Tickets and Shared platform, then Events business. This never deletes member resources.
5. **Delete the resource groups:** monitoring, web, booking, failover and data first, then resilience and platform. The app's NICs sit on the platform VNet, so platform goes last.
6. **Drill assets group:** check it only holds this lab's resources, then delete it.
7. **Leftovers:**
   - role assignments for deleted identities (shown as *Identity not found*)
   - your temporary presenter roles
   - the local SSH key `~/.ssh/tixlab_ed25519`
   - Cost Management the next day

8. **Monitoring:** `cleanup.sh` removes the health model's role assignments in stage 1 and `rg-tix-monitoring` in stage 4, so run it only once both videos are recorded.

Manual equivalents for each step are in the script's comments.
