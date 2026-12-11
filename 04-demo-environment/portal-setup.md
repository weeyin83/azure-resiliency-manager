# IRM demo: portal setup (everything Bicep doesn't do)

This is the Infrastructure Resiliency Manager demo. The health models demo on the same lab has its own guide: [health-models-setup.md](health-models-setup.md).

Work through this in order after `deploy.sh` and `publish-runbook.sh` finish. The stages are split by cost:

| Stage | What | IRM cost | Approval needed |
|---|---|---|---|
| A | Service group hierarchy, goals, posture, recommendations, exclusion | Free | No |
| B | Protect the ledger and API with Site Recovery zone-to-zone | Site Recovery is free for the first 31 days per VM. Replica disks cost a few pence a day | No |
| C | Usage plan, health model, recovery plan, drill definition | **IRM billing starts at enrolment** | **Yes: check the rate first** |
| D | Executing the drill | **Shuts down VMs and fails over real VMs** | **Yes: see the demo runbook, section 5** |

Portal labels come from Microsoft Learn (pages dated October and November 2026). If a label has moved, the step usually still exists nearby. Note the change in the runbook's issue log.

Replace `<i>` with your initials throughout. Service group IDs must be unique across **every** Microsoft Entra tenant and can't be changed, so if one's taken, add a digit.

---

## Post-deployment checklist

- [ ] `deployment-outputs.json` exists and lists the URLs and names.
- [ ] `traffic-check.py <trafficCheckBaseUrl> --count 20` shows the storefront in **zones 1, 2 and 3**, and every booking OK with **api z1 ledger z1**.
- [ ] The storefront page in your browser says **Bookings open** and the ticket count goes up while the checker runs.
- [ ] `vm-tix-ledger` and `vm-tix-api` show **Zone 1** on their Overview blades. `ng-tix-shared` shows **Zone 1** too.
- [ ] Every lab resource has the tag `project=irm-youtube-demo`.
- [ ] In `aa-tix-recovery`, the runbooks `Update-TixDns-Ledger`, `Update-TixDns-Api` and `Update-TixDns-All` are **Published**. Start `Update-TixDns-All` with **DryRun = True**. Expect "already points at" for both records and "DNS records match the running VMs."
- [ ] `preflight.sh` shows `Microsoft.AzureResilienceManagement` and `Microsoft.Management` as **Registered**. Register Chaos, Insights, OperationalInsights and Automation before stage C.
- [ ] You know your logical-to-physical zone mapping (from `preflight.sh`). Write it in the runbook. The recovery plan asks for a **physical** zone.
- [ ] Screen recording set-up: portal zoom 125%, notifications off, a browser profile with no other tenants.

---

## Stage A: service groups, goals and posture (free)

### A1. Look before you group (B-roll)

1. Portal search: **Resiliency**, then **Overview > Resource resiliency**.
2. Note the **Zonally Resilient** tile and the **Recent Resources** table. This is the subscription-wide view, with no idea which resources make up an application.

### A2. Build the hierarchy

You'll end up with this:

```
Root service group (tenant ID, or a parent your admin delegated)
|-- Events business        sg-<i>-events     parent, no direct members
|   `-- Ceilidh Tickets    sg-<i>-tickets    rg-tix-web, rg-tix-booking, rg-tix-data,
|                                            + ng-tix-shared (individual resource)
`-- Shared platform        sg-<i>-platform   rg-tix-platform
```

Why it's built this way:

- **Everything operational sits on `sg-<i>-tickets`, which holds its resources directly.** That's the goal you'll fix against, the usage plan, the recovery plan and the drill. Microsoft documents that a parent's posture includes its children. It doesn't say whether drills or recovery plans reach into child groups, so don't rely on it.
- **The parent is for the roll-up view.** It shows what a portfolio owner sees across several apps. There's one app in this lab, and you say so.
- **The NAT gateway is in two groups.** It's in the platform group through its resource group, and in the app group as an individual member. That's how you model a shared dependency. A resource in two groups is assessed against the **higher** criticality tier.

Steps:

**Monitoring selection:** leave monitoring disabled for all three service groups in this stage, which skips SLIs. If **Yes** is checked, the wizard requires an **Azure Monitor Workspace** and blocks creation when none is selected. Clear the checkbox rather than creating a workspace. Monitoring can be configured later from the service group's monitoring settings.

1. **Resource resiliency > Create service group** (or the **Service Groups** blade > **+ Create**).
   - **Service group ID:** `sg-<i>-events`. **Display name:** `Events business`.
   - **Parent:** the root service group, or the parent an admin delegated to you.
   - **Criticality:** Tier 1.
   - **Members:** none.
   - **Monitoring:** clear the **Yes** checkbox beside **Monitoring settings**.
   - **Review + Create > Create.**
2. Create `sg-<i>-tickets`, display name `Ceilidh Tickets`.
   - **Parent:** `Events business`.
   - **Criticality:** **Tier 1**.
   - **Members:** the resource groups `rg-tix-web`, `rg-tix-booking` and `rg-tix-data`, plus the **resource** `ng-tix-shared` from `rg-tix-platform`.
   - Leave `rg-tix-resilience` and `rg-tix-failover` out. They're recovery plumbing, not the app.
   - **Monitoring:** clear the **Yes** checkbox beside **Monitoring settings**.
   - **Review + Create > Create.**
3. Create `sg-<i>-platform`, display name `Shared platform`.
   - **Parent:** root.
   - **Criticality:** **Tier 0**. Tier 0 assigns the zonal goal automatically, which is worth seeing once.
   - **Members:** the resource group `rg-tix-platform`.
   - **Monitoring:** clear the **Yes** checkbox beside **Monitoring settings**.
   - **Review + Create > Create.**
4. Open **Service Groups** and expand the tree. Capture it: it's the shot that explains the hierarchy.

**Spanning subscriptions:** members can come from any subscription in the same tenant. If you have a second lab subscription, add a resource group from it to `sg-<i>-tickets` to show it. Don't move lab resources between subscriptions: a NIC has to be in the same subscription as its VNet.

**CLI alternative:** `INITIALS=<i> scripts/servicegroup-cli.sh` builds the same tree. It's untested. Set criticality in the portal afterwards.

> **Talking points:**
> - A service group sits outside the management group and subscription hierarchy. It changes nothing about who can do what to the resources: access on a service group doesn't grant access to its members.
> - Service groups are still in **public preview**.
> - There's no tag-based membership. Microsoft documents an Azure Policy workaround.

### A3. Assign goals

1. On **Ceilidh Tickets**: **Resiliency > Goals and Recommendations > Assign goals**. Confirm Tier 1, tick **Track this service group against a zonal resiliency goal**, skip SLIs, then **Assign**.
2. On **Events business**: the same. This gives the roll-up.
3. On **Shared platform**: check the zonal goal is already there because of Tier 0. Note it for the video.
4. Wait a few minutes for discovery.

### A4. Read the posture (capture the "before" footage)

Expected on **Ceilidh Tickets** (verify; IRM decides, not this table):

| Resource | Expected | Why |
|---|---|---|
| `vmss-tix-web` and its 3 VMs | Zone resilient | Scale set across zones ("VM in multi-zone VMSS") |
| `lbe-tix-web` | Zone resilient (verify) | Standard LB on a zone-redundant frontend |
| `pip-tix-web` | Zone resilient | Standard SKU, zones 1-3 |
| `stassets...` (ZRS) | Zone resilient | ZRS |
| `vm-tix-ledger`, `vm-tix-api` | **Non zone-resilient** | Single zone, no recovery |
| `ng-tix-shared` | **Non zone-resilient** | Standard NAT gateway is single-zone |
| `stexport...` (LRS) | **Non zone-resilient** | LRS |
| `sqldb-tix-reporting` | **Non zone-resilient** | Basic tier |
| OS disks (LRS) | Possibly non zone-resilient. Note what you see | Managed disks are evaluated for ZRS |
| SQL server | Not evaluated | Not on the support matrix |
| VNet, NSGs, NICs, private DNS zone | Not listed or not evaluated | Filtered out of discovery |

Then check:

- **Shared platform** shows `ng-tix-shared` as non-resilient too. It's the same resource, counted in both groups.
- **Events business** shows the Ceilidh Tickets resources in its count. Microsoft says each resource is counted once.

### A5. Recommendations

1. **Goals and Recommendations > Recommendations** on Ceilidh Tickets. Recommendations can take **a few hours** to catch up with posture. Do this the next morning if they're empty.
2. Open the recommendations for:
   - the **booking VMs**
   - the **NAT gateway**
   - the **SQL database**
   - the **exports storage**
3. For each, record:
   - the impacted resources
   - the rationale
   - the remediation steps
   - the **cost indicator**
4. Don't postpone or dismiss anything. That needs Contributor on the resource, and it hides the gap.

You'll act on them like this:

| Gap | Decision | Where it happens |
|---|---|---|
| Ledger and booking API | **Fix** with Site Recovery zone-to-zone, then orchestrate with a recovery plan | Stages B and C |
| NAT gateway | **Hand to the platform team.** The fix is a new StandardV2 NAT gateway (zone redundant, same price as Standard, can't be upgraded in place) | Talk only |
| Exports storage | **Exclude.** The exports can be rebuilt | A6 |
| Reporting database | **Accept** as a known, costed risk | Talk only |

### A6. Exclude the exports storage account

1. Open the resilience summary tile, then the resource list. Select `stexport...`.
2. **Include/Exclude Resources**. Target state **Excluded**, reason **Zone resiliency not required for this resource**. Save.
3. Expect **Excluded**, counted under **Not evaluated**.

If the storefront OS disks show as non-resilient, exclude them the same way. They belong to stateless instances in a multi-zone scale set.

> Don't use **Ensuring zone resilience via custom solution** on anything in this lab. Nothing here has a custom solution, and attesting it would be untrue. Show the dropdown and explain when you'd use it.

---

## Stage B: protect the booking engine with Site Recovery zone-to-zone

Do the **ledger first**, then the API. Use the same vault and cache storage account for both.

1. Open `vm-tix-ledger`. Go to **Operations > Disaster recovery**.
2. **Basics:** disaster recovery between availability zones? **Yes**. Target availability zone: **2**.
3. **Advanced settings:**
   - Target resource group: **`rg-tix-failover`**. Failover has to go to a different resource group.
   - Target virtual network: `vnet-tix`, subnet `snet-booking`. The same VNet is fine for zone-to-zone.
   - Target IP: leave the default. If it shows the source IP, change it to a free address such as `10.42.2.20` (ledger) or `10.42.2.21` (API). Microsoft's guidance is that you need a free IP that differs from the source. **The runbooks handle whichever IP it gets.**
   - Vault: `rsv-tix-z2z` in `rg-tix-resilience`.
   - Replication policy: default.
   - Cache storage: let Site Recovery create one, in `rg-tix-resilience` if it offers a choice. **Note its name.** The recovery plan asks for it.
4. **Review + Start replication.** Repeat for `vm-tix-api`.
5. Wait until both show replication health **Healthy** and status **Protected**, each with at least one recovery point. Allow 30 to 60 minutes.
6. Back on Ceilidh Tickets: **Goals and Recommendations > Rediscover resources**. Then give posture and recommendations a few hours. Both VMs should become **Zone resilient** ("VM with cross-zone recovery").

Capture the posture change. It's the payoff for the recommendation.

If enabling replication fails on the agent or kernel, check the Site Recovery supported kernel list for Ubuntu 24.04. Redeploy the booking VMs on Ubuntu 22.04 if needed by changing `offer` and `sku` in `booking-vm.bicep`.

---

## Stage C: paid set-up (needs your approval)

> **Gate:** confirm the current IRM usage plan rate using the pricing page, the enrolment blade or `scripts/get-lab-prices.py`. Write the hourly cost into the runbook's cost log. From the moment you enrol, **Ceilidh Tickets** is billed hourly, because it already has goals. Enrol **only** Ceilidh Tickets. The parent and platform groups keep their goals for free as long as they aren't enrolled.

### C1. Usage plan

1. Ceilidh Tickets > **Resiliency > Usage Plans > Create and Upgrade > New usage plan**.
2. Subscription: the lab subscription. Resource group **`rg-tix-resilience`**. Name `up-tix-lab` (3 to 24 letters, numbers and hyphens).
3. Confirm. This creates the plan and enrols the service group.
4. If it seems stuck, check that `Microsoft.AzureResilienceManagement` is registered, then retry.

### C2. Health model (the drill needs one, or an SLI)

> **Built `hm-ceilidh-tickets` for the health models demo?** Use it on the drill's Monitoring tab (C4) and skip this step. See [health-models-setup.md](health-models-setup.md). It already has Reader on `rg-tix-failover`.

1. Portal search: **Health models > Create**.
   - Resource group: `rg-tix-resilience`.
   - Name: `hm-tix-zone-demo`.
   - Region: any the drop-down offers.
   - Keep the **system-assigned identity** on.
2. Grant that identity **Reader** on `rg-tix-web`, `rg-tix-booking` and `rg-tix-failover`. It isn't assigned automatically. Include the failover group so it can see the failed-over VMs.
3. **Discovery > Add > Service group**, then select Ceilidh Tickets. Turn on recommended signals if offered.
4. Add three metric signals:
   - `lbe-tix-web`: **Health Probe Status** (average). During a zone 1 drill it should drop from 100% to about 67%. This shows the storefront losing a zone and carrying on.
   - `vm-tix-ledger` and `vm-tix-api`: **VM Availability** (or the closest availability metric offered). These show the back end going down.
5. Wait about 5 minutes (discovery runs every 5 minutes) and check the entities appear.

Cost: Resource Health signals are free. Metric signals are about $0.30 per signal per month at list price.

### C3. Recovery orchestration plan

**Create it:**

1. Ceilidh Tickets > **Resiliency > Recovery Plans > Create recovery plan**.
2. **Basics:**
   - Name: `rp-tix-zonal` (5 to 24 letters, numbers and hyphens).
   - Plan type: **Zonal**.
   - Description: `Zone recovery for Ceilidh Tickets booking` (5 to 50 characters).
3. **Management:** system-assigned identity (the default). Create.

**Give the plan's identity what it needs:**

- **Automation Job Operator** on `aa-tix-recovery`, so it can run the runbooks. Go to **Access control (IAM) > Add role assignment > Automation Job Operator > Managed identity**, then search for `rp-tix-zonal`.
- **Adding failed-over VMs back to the service group.** Microsoft documents the behaviour but not the role. Pick one:
  - **Option A (default, least privilege):** grant nothing extra. After failover the VMs show the Needs Attention code `FailedOverResourceNeedsToBeAddedToServiceGroupAndRecoveryPlan`. You add them to the service group by hand during the drill. It takes 30 seconds and makes a good talking point.
  - **Option B:** grant **Service Group Contributor** on Ceilidh Tickets plus **Contributor** on `rg-tix-failover` only, because it's an empty group that exists to receive failovers. Remove both at cleanup.

**Include resources:**

1. **Resources**: include `vm-tix-ledger` and `vm-tix-api`, protection solution **Azure Site Recovery**, each with the **cache storage account** from stage B.
2. Check that zone-redundant resources show as **excluded automatically**. That covers the scale set, load balancer, public IP and ZRS storage. This is the orchestration-versus-protection point on screen: they recover by themselves, so the plan leaves them alone.
3. Select **Update** on the Review + Update tab. Inclusion changes aren't saved until you do.

**Groups and order:**

1. **Manage groups > Add New Group** twice:
   - `ledger`, description `Bookings data first`
   - `booking-api`, description `API after the ledger is back`
2. Move each VM into its group with the **...** menu. Use the arrows so **`ledger` is first**. If the portal won't remove the Default Group, leave it empty.
3. Resources in the same group fail over **in parallel**. Groups run **in sequence**: group 2 doesn't start until everything in group 1 has finished.

**Actions:**

| Group | When | Type | Name | Details |
|---|---|---|---|---|
| `ledger` | Pre | **Manual step** | `confirm-zone1-down` | Description: `Confirm the zone 1 ledger is stopped so only one copy takes bookings` |
| `ledger` | Post | **Script** | `dns-ledger` | Subscription > `aa-tix-recovery` > `Update-TixDns-Ledger`. Timeout **10 minutes** |
| `booking-api` | Post | **Script** | `dns-api` | Subscription > `aa-tix-recovery` > `Update-TixDns-Api`. Timeout **10 minutes** |

The manual step does real work. It's the split-brain check you'd do in a real outage: make sure the old copy of your data store is down before you bring up the new one.

**Finish:**

1. **Review + update.**
2. **Execute > Plan readiness check (on demand).** Expect **Ready**, with both VMs and no Needs Attention. Readiness also runs every 24 hours.

> Don't run **Execute > Failover** on its own here. The drill runs failover as one of its stages, so you rehearse it there (runbook Gate 1). A standalone failover is real: it moves the VMs.

### C4. Drill definition (no execution yet)

1. Register `Microsoft.Chaos`, `Microsoft.Insights`, `Microsoft.OperationalInsights` and `Microsoft.Automation` if `preflight.sh` showed them unregistered. Allow 15 to 20 minutes.
2. Ceilidh Tickets > **Resiliency > Drills > + Create drill**.
3. **Basics:**
   - Name: `drill-tix-zone`.
   - Subscription: the lab subscription.
   - Region: **UK South**, for the Chaos Workspace and Log Analytics. It's one of the supported Chaos Workspace regions.
   - Resource group: if you're offered one, pick `rg-tix-resilience`. Otherwise it defaults to `AzureResilienceManagementDrills`.
4. **Permissions:** system-assigned identity. Use the same identity for fault injection.
5. **Review + create.**
6. **Settings > Identity and permissions > View details.** If anything's red, select **Assess role assignment readiness**. Screenshot what's assigned. That's the blast radius, and it's your cleanup list.
7. **Settings > Drills scope > Resiliency solutions.** Expected (verify):
   - Included automatically: the scale set and its VMs, the load balancer, the public IP, ZRS storage.
   - In through the **recovery plan**: `vm-tix-ledger` and `vm-tix-api`.
   - Excluded: the NAT gateway, SQL database, LRS storage. **Leave them out.**
8. **Fault designer:** for each resource type, **Edit fault** to review it, then **Include and prepare for fault injection**. Expected:

   | Target | Fault | Keep it? |
   |---|---|---|
   | Scale set / its VMs | Shut down the VMs in the selected zone | Yes. Check that a Flexible scale set gets a fault at all (see the note in `web-tier.bicep`) |
   | Load balancer | Admin state Down for the zone's backends | Yes |
   | Ledger and API VMs | VM shutdown, then failover through the plan | Yes |
   | Public IP | NSG rule-based outage | **Exclude from fault injection.** The IP is zone redundant. An NSG rule blocks traffic to every zone, which simulates a full outage, and that isn't this test |
   | ZRS storage | None expected | n/a |

   Fault duration: **10 minutes** (the default) for the rehearsal. The runbook explains when to change it.
9. **Settings > Monitoring:** select `hm-ceilidh-tickets` if you built it for the health models demo, otherwise `hm-tix-zone-demo`. Use the same model for the rehearsal and the recording. The two measure downtime differently: `hm-ceilidh-tickets` goes unhealthy when customers can't book, while `hm-tix-zone-demo` follows the load balancer and VM signals, so the drill's numbers won't match if you switch.
10. **Overview > Resync and check readiness.** Fix anything listed until the status shows **Ready**. Refresh after every edit.
11. **Stop here.** Execution is in the demo runbook and needs your go-ahead on the day.

Capture B-roll of these screens. It's your fallback footage if the run itself misbehaves:
- the Basics tab
- the scope list, with the plan-managed VMs
- the fault designer
- the Monitoring pane
- the Ready status

---

## Optional: Resiliency Agent B-roll

If Azure Copilot shows the Resiliency Agent in your tenant, try:

- "Why is ng-tix-shared not zone resilient, and what would fixing it involve?"
- "Summarise the resilience gaps in the Ceilidh Tickets service group."

Don't let it change anything. Decline any confirmation prompt. It's preview, so label it on screen. Microsoft says drills and failovers run from the portal, not through the agent.
