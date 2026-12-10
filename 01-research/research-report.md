# Azure Infrastructure Resiliency Manager: research report

Research date: **1 December 2026**, re-checked **10 December 2026** (section 0). Sources are Microsoft Learn (en-us), Microsoft Tech Community posts written by Microsoft, azure.microsoft.com and Microsoft-owned GitHub repos. Every claim has a numbered source in [sources.md](sources.md), shown as **[S#]**. Anything not confirmed is listed in [verified-vs-uncertain.md](verified-vs-uncertain.md).

Use the **en-us** Learn pages. Several localised copies (Thai, Ukrainian, older en-gb) still describe the preview-era Basic/Standard usage plan tiers and old role names.

---

## 0. Update, 10 December 2026: what changed for the bigger demo

I re-checked the docs on 10 December so the video can demo service groups, recovery plans and drills in full on a bigger lab. **No IRM page has changed since 10 to 11 November.** New API versions have appeared, and Microsoft has published new posts. These are the findings that shaped the new design. New sources are **S50 to S69**.

**Service groups**
- A parent group's posture **includes its child groups' resources**, "with each resource counted only once" [S6]. That makes a parent useful as a roll-up view.
- A resource in two service groups is assessed against the **higher (more critical) tier** [S6]. That's how the lab's shared NAT gateway is modelled.
- **Tier 0 automatically gets the zonal goal.** It's in the docs and in Microsoft's 2 December post [S6, S61].
- **Nothing documents whether drills, recovery plans or usage plan enrolment reach a child group's resources.** So the lab keeps everything operational on the group that holds the resources directly [S3, S32].
- Enrolment and billing are **per service group**, even when groups share a usage plan [S10]. Only the app group needs enrolling.
- The membership API's current version (`2026-08-01`) puts the service group in **`sourceId`**. Older how-tos still show `targetId` [S62]. The CLI is `az relationship service-group-member create --source-id` [S63].
- Microsoft's 2 December post mentions **automatic discovery (preview)**, which proposes application boundaries. It also says discovery doesn't set recovery order [S61]. Not used in the video.

**Recovery orchestration plans**
- From the `2026-10-01` schema [S56]:
  - plan names are 5 to 24 characters
  - group order values run from 0 to 15 (so probably at most 16 groups)
  - action names are 3 to 24 characters
  - action timeouts go up to 10,000 minutes
- **Not documented:**
  - what the plan passes to a runbook
  - which runbook types are allowed
  - what happens when a runbook fails
  - whether a job can be cancelled
  - whether the plan has a test failover

  So the lab's runbooks take no parameters, and you rehearse with a full drill.
- Failback appears only as the drill's **Failover (Reverse)** and **Reprotect (Reverse)** stages [S2].
- The plan adds failed-over VMs back to the service group if its identity has permission. Otherwise it flags `FailedOverResourceNeedsToBeAddedToServiceGroupAndRecoveryPlan`. The role isn't named [S33].
- Site Recovery zone-to-zone (all [S34]):
  - A failed-over VM keeps its source IP only if the IP is static **and** the source VM is shut down during failover. Otherwise you need a different free IP in the subnet. This is why the app uses private DNS, and why the plan runs DNS runbooks.
  - A load balancer backend pool can be reused. Microsoft suggests re-adding the VM with a recovery plan script [S42].
- Site Recovery creates a crash-consistent recovery point every **5 minutes**, with no RPO SLA [S68]. Which recovery point the plan uses isn't documented, so the lab measures lost bookings from the customer's side.

**Drills**
- Microsoft's What's new page says drills use the recovery plan to fail over **"after fault injection completes"** [S22]. Whether VMs restart at the end of the fault window isn't documented. Chaos Studio's Workspaces shutdown action stops "when the duration ends" [S58]. The rehearsal has to answer this (runbook 5.2).
- **Flexible scale sets:** the IRM docs don't say whether the scale set zone fault supports Flexible orchestration. Chaos Studio's classic scale set fault was Uniform-only [S49]. Each Flexible instance is a VM, so the VM fault should still apply. Check the fault designer.
- Load balancer admin state needs a health probe and works per backend instance [S41].
- **SQL forced failover:** Chaos Studio describes its "Compute Zone Down + SQL DB Failover" scenario as a geo-replication failover [S59]. Don't present SQL forced failover as zone-specific until you've tested it. This is one reason the lab has no zone-redundant database.
- **App Service:** zone redundancy needs at least two instances on Premium v2 to v4 [S65]. The Chaos Workspaces catalogue has no zonal stop action for App Service, so how IRM stops "instances in a single zone" is unclear [S58]. Not used in the lab.
- **New drill API versions:** `2026-11-30-preview` and `2026-12-30-preview` [S57]. The latest allows at most two SLIs (one availability, one latency) and has an `rbacSetupMode` setting. Fault design and execution aren't deployable.
- **Fault coverage:** the GA post says native faults cover **20** Azure services [S24]. The drills support matrix lists 11 resource types [S4]. Don't quote a count.
- **Chaos Workspaces status:** I recorded it as GA on 1 December [S29]. Microsoft's 2 December post calls it preview [S61]. Treat it as preview.
- **Role names differ between pages:** "Recovery Plan Contributor" in the drills support matrix, "Azure Resilience Management Recovery Contributor" on the recovery plan pages [S4, S31]. Check your tenant.

**Networking and tooling used by the new lab**
- **NAT gateway:**
  - The Standard SKU is single-zone.
  - StandardV2 is zone redundant at the **same price** and has been GA since January 2026. It needs StandardV2 public IPs.
  - Standard can't be upgraded to StandardV2 in place [S50, S52, S53].
- **Azure Automation:** PowerShell 7.1 and 7.2 are out of support. Runbooks should use 7.4 or 7.6 through runtime environments [S54, S55].

**Still not found:** the IRM usage plan rate. The Learn billing page links to a pricing page that returned no content again on 10 December. I couldn't reach the Retail Prices API either.

---

## 1. The short version

- Infrastructure Resiliency Manager (IRM) sits under **Resiliency** in the Azure portal. The current release focuses on **zone resilience** [S1].
- It is a **global, non-regional service** that can manage resources in any Azure region [S1].
- Microsoft announced **general availability on 17 November 2026** [S24]. The Learn overview no longer labels IRM as preview [S1]. Some pieces are still preview:
  - the Azure Copilot Resiliency Agent (preview) [S1, S21]
  - the GitHub Copilot integration (limited preview) [S1]
  - Azure **service groups** themselves (public preview) [S12]
  - regional resiliency (described as "private preview" in one post and "gated preview" in another) [S24, S25]
- The marketing product page still says "PREVIEW" and "no additional charge during the preview" [S27]. It's out of date. Don't quote it.
- **Free:** at-scale posture, goals and recommendations [S1, S10].
- **Paid:** Availability Zone Down Drills and Recovery Orchestration Plans. Both need the service group enrolled in a **usage plan**. Charging started **1 December 2026** [S10, S3].
- Usage plans **don't have tiers** [S1]. The current API only accepts `Standard` as a plan type [S28].
- **The per-service-group rate wasn't published anywhere I could read.** The Learn billing page links to a pricing page that returned no content [S10]. Check the rate before you enrol anything.

---

## 2. What problem it's built to solve

Most teams can tell you which resources they deployed "with zones". Fewer can tell you whether a whole application survives losing one zone, because:

- Zone resilience is configured differently for every service: a scale set spans zones, a storage account picks ZRS, SQL ticks "zone redundant", a single VM needs Site Recovery between zones, and so on.
- Looking at resources one at a time doesn't show the application. IRM's answer is **service groups**: "Understand gaps and misses at an application level rather than reviewing individual resources in isolation" [S1].
- Configuration doesn't prove recovery. Microsoft is explicit: "Drill and recovery-plan configuration alone doesn't guarantee successful recovery" [S1].

IRM groups this into three journeys [S1]:

| Journey | What you do | IRM capabilities |
|---|---|---|
| Start Resilient | Design resilience in before deployment | Resiliency Agent architecture guidance and resilient IaC (Bicep, ARM, Terraform) |
| Get Resilient | Assess and improve what's already running | Application discovery, at-scale posture, goals and recommendations |
| Stay Resilient | Keep it resilient and prove recovery | Availability Zone Down Drills, recovery orchestration plans |

---

## 3. Capabilities in detail

### 3.1 At-scale resilience posture (free)

- Portal: **Resiliency > Overview** with tabs *Get started*, *Resource resiliency* and *Service group resiliency* [S1].
- Under **Infrastructure resiliency** in the left menu: Infrastructure resiliency overview, Resources, Service groups, Recommendations, Recovery plans, Drills and Usage plans [S1].
- **Resource resiliency** works before you create any service group. It shows the percentage and counts of zone-resilient and not-zone-resilient resources, backup coverage, top recommendations by impact, and a recent resources table [S1].
- "A resource is considered zone-resilient when a zone resilience solution is detected" [S1].
- Backup is reported separately and doesn't count as zone resilience: "Backup protection is separate from zone resilience" [S1].
- **Service group resiliency** shows criticality and goals, resilience state, and drill and recovery plan state across service groups [S1].
- Microsoft warns that drill and recovery plan *configuration* indicators "don't, by themselves, confirm that an application can recover successfully" [S1].

### 3.2 Service groups

- A service group is a tenant-level grouping in `Microsoft.Management` that can span subscriptions and resource groups "without changing the existing resource hierarchy" [S12].
- Members can be individual resources, resource groups or subscriptions. A resource can belong to more than one service group, which is how you model shared resources [S1, S12].
- Membership is an extension resource on the member: `Microsoft.Relationships/serviceGroupMember` [S13].
- Access on a service group **doesn't** grant access to the member resources. Role assignments on a service group inherit to child service groups only [S12].
- Up to **10 levels** of nesting under the root service group. The root's ID is the tenant ID [S12].
- Limits: 2,000 service group members per subscription and 10,000 service groups per tenant [S12]. IRM adds its own limit: **500 resources** per service group for goals and drills [S5, S4].
- The service group ID can't be changed later and must be globally unique across Microsoft Entra tenants [S14].
- **No native tag-based membership.** Microsoft documents an Azure Policy `deployIfNotExists` workaround and a script approach [S16].
- **Status: public preview** [S12]. Custom RBAC roles aren't supported during the preview [S12].
- Ways to create one: from **Resiliency > Overview > Resource resiliency > Create service group** [S1, S17], from the **Service Groups** blade [S14], with the `az service-group` CLI (preview extension) [S18], REST, or Bicep at **tenant scope** (`Microsoft.Management/serviceGroups@2026-08-01`) [S19].
- Some resource types are filtered out automatically when you add a subscription or resource group: NICs, NSGs, route tables, private endpoints, private DNS zones, managed identities, Log Analytics workspaces, alerts, Automation accounts, VM extensions, storage and database sub-resources, availability sets, SSH keys and usage plans, among others [S5].

### 3.3 Goals

- The current release supports **zone resilience goals** and optional **availability and latency SLIs** from Azure Monitor [S6].
- Assigning a goal: service group > **Goals and Recommendations** > **Assign goals**, set the **criticality tier**, tick **Track this service group against a zonal resiliency goal**, optionally link one Availability SLI and one Latency SLI, then **Review + Assign** [S6]. The quickstart describes a shorter "Assign goals > Save" flow [S17]. Check the live UI.
- Criticality tiers: Tier 0 Mission-critical, Tier 1 Business-critical, Tier 2 Business-operational, Tier 3 Administrative. IRM doesn't detect criticality. Setting Tier 0 assigns the zone resilience goal automatically [S6].
- If a resource sits in several service groups, it's judged against the goals of the most critical one [S6].
- What a goal does and doesn't do: assigning a goal "evaluates your resources and provides recommendations. It doesn't automatically enable zone redundancy, configure protection, or make your application zone-resilient" [S6].
- Timing: discovery "might take a few minutes". **Newly added resources aren't picked up automatically**: run **Rediscover** [S6]. Recommendations can lag by "a few hours" [S6].
- Rediscovery only sees resources the person running it can read [S6].

### 3.4 How IRM decides "zone resilient"

Resource states [S6]:

| State | Meaning |
|---|---|
| **Zone resilient** | An Azure-recommended zone resilience solution was detected, or you manually attested a custom solution |
| **Non zone-resilient** | No zone resilience solution was detected |
| **Not evaluated** | Excluded by you, or the resource type isn't supported. Unsupported types are excluded automatically and can't be included |

Detection works per resource type against a fixed list of recognised solutions. For VMs there are three ways to pass [S5]:

1. **VM in a multi-zone scale set**
2. **VM with cross-zone recovery** (Site Recovery zone-to-zone replication)
3. **Zone-pinned VM with ZRS data disks**

A standalone VM in one zone with LRS disks fails. So do two standalone VMs in different zones behind a load balancer: IRM can't see that design, which is exactly what **manual attestation** is for [S6]. The full list is in section 4.1.

### 3.5 Exclusions and manual attestation

Both use the same dialog: resource list > select the resource > **Include/Exclude Resources** > Target State **Excluded** > pick a reason [S6]:

| Reason | Result in posture | Use it when |
|---|---|---|
| *Zone resiliency not required for this resource* | Exemption status **Excluded**, counted under **Not evaluated** | The resource doesn't need to survive a zone outage |
| *Ensuring zone resilience via custom solution* | Exemption status **Manually attested**, counted under **Zone resilient** | You've built resilience IRM can't detect |

- Microsoft's caution: "Only attest a resource after verifying that your custom solution meets your resilience requirements" [S6].
- Needs **Service Group Contributor** (or Azure Resilience Management Goals Contributor for attestation) [S5, S6].
- There's a choice of two fixed reasons. I found no free-text justification field and no approval workflow.

### 3.6 Recommendations

- Each recommendation lists impacted resources, the rationale, step-by-step remediation guidance and cost implications where available [S7].
- Grouped by **high, medium and low impact** [S1]. Cost indicators are qualitative: **High, Medium, Low or No cost impact** [S22].
- IRM narrows Azure Advisor's reliability guidance to zone resilience and adds goal tracking. Recommendations resolved in IRM are also reflected in Advisor [S20].
- Postponing or dismissing a recommendation needs **Contributor** on the target resource [S5].
- Fixing a gap has its own cost: enabling zone resilience for a service "might incur more charges based on that service's own pricing" [S6]. Example: the Azure SQL pricing page states zone redundancy on General Purpose "incurs an additional cost" [S36].

### 3.7 Resiliency Agent (Azure Copilot, preview)

- Conversational helper across the same journeys: discover applications and propose service group boundaries, explain gaps, prepare drills and plans [S1, S21].
- For resource types that support in-place conversion it "can enable zone resilience after you confirm the change". For resources that need redeployment, such as VMs, it gives migration guidance and scripts instead [S21].
- It **doesn't** run drills, failover or reprotect, enable Site Recovery, or create SLIs, health models or runbooks [S11, S21].
- Access is controlled by your Azure Copilot admin settings [S21]. It works with your own RBAC permissions [S21].
- **Verdict for the video:** optional B-roll only. It's preview, access varies by tenant, and the core story works without it.

### 3.8 Availability Zone Down Drills (paid)

**What a drill does.** IRM simulates zone outages "on individual resources" by injecting faults [S2]. It doesn't take an Azure availability zone offline. The faults are "powered by Azure Chaos Studio" [S4].

**Fault behaviour per resource type** [S4]:

| Resource type | Fault |
|---|---|
| Virtual Machines | Shuts down the virtual machine |
| Virtual Machine Scale Sets | Shuts down all VMs in the scale set within a single zone |
| Azure Kubernetes Service | Shuts down node pools in a single zone |
| PostgreSQL flexible server | Forced failover to switch the server's active zone |
| MySQL flexible server | Forced failover to switch the server's active zone |
| Azure SQL Database | Forced failover to switch the server's active zone |
| Azure SQL Managed Instance | Forced failover to switch the active zone |
| Azure Load Balancer | Disables readiness probes in the selected zone using admin override |
| Azure Cache for Redis | Restarts the primary node of the cache |
| App Service | Stops App Service instances in a single zone |
| Network Security Group | Applies an NSG rule to simulate an outage of any Azure service (Application Gateway, public IP, Firewall, NAT Gateway, Key Vault and others) |

Other resource types need a **custom fault** written as an Azure Automation runbook that accepts `ResourceIds`, `Duration` and `FaultLocation` [S3].

**Defining a drill** [S3]:

1. Service group > **Resiliency > Drills > + Create drill**.
2. Basics: subscription and region for the **Chaos Studio Workspace** and **Log Analytics workspace** (can differ from the service group's).
3. Permissions: system-assigned or user-assigned identity.
4. One drill per service group.
5. Drill scope: resources with a native zone resilience solution are included automatically. VMs that need active failover (Site Recovery) come in through the **recovery plan**. Non-resilient and undetectable resources are excluded but can be added back.
6. Fault designer: every resource starts in **Needs Attention**. Choose **Include and prepare for fault injection** per resource type. Default fault duration is **10 minutes**.
7. Monitoring: pick an **Azure Monitor health model** or an **SLI**. "One of either ... is mandatory for drill execution" [S3].
8. **Resync and check readiness** until the status shows **Ready**.

**Running a drill** [S11]:

1. Drill > **Overview > Execute drill**.
2. After Recovery Plan readiness completes, choose the **source region and zone**, then **Execute fault injection**.
3. The run goes through **Fault Injection**, **Failover** and **Reprotection**. You press **Mark step as complete** to move between stages.
4. Watch the **health model** and **SLI** status on the run details page.
5. **End execution** and complete the attestation. Download the **HTML report**.

The About page also lists **Failover (Reverse)** and **Reprotect (Reverse)** to get back to where you started [S2].

**Prerequisites** [S3, S4]:

- Service group enrolled in a usage plan.
- A recovery plan for the service group.
- `Microsoft.Chaos`, `Microsoft.Insights`, `Microsoft.OperationalInsights` and `Microsoft.Automation` registered in the drill's subscription. Allow **15 to 20 minutes** [S3].
- A health model or SLI.

**Where drills work:** every Azure region with availability zones, except sovereign clouds [S4]. The Chaos Studio Workspace itself must live in a supported Workspaces region, and **UK South is one** [S29]. Fault injection can target resources in any region [S4].

### 3.9 Recovery orchestration plans (paid)

**The key point:** "The Recovery Orchestration Plan orchestrates recovery and doesn't protect individual resources. To protect resources, configure Azure Site Recovery for Virtual Machines (VMs) or use Highly Available (HA) solutions for other resources" [S30].

**What it orchestrates** [S31]:

| Resource type | Protection | Failover |
|---|---|---|
| Virtual Machines | Azure Site Recovery | **Active failover** orchestrated by the plan |
| Virtual Machine Scale Sets | Azure Site Recovery | **Active failover** orchestrated by the plan |
| SQL Database, SQL MI, Cosmos DB, PostgreSQL, MySQL, Service Bus, ACR, AKS, Storage (ZRS/GZRS), Load Balancer, App Gateway, public IP, Firewall, App Service, ExpressRoute, Redis | Zone-redundant configuration | **Automatic**: the service fails over itself, so the plan excludes it |

**Structure** [S32]:

- Resources go into **recovery groups**. A Default Group is created for you.
- Resources in the same group fail over **in parallel**. Groups fail over **in sequence**. Reorder with the up and down arrows.
- Each group can have **pre- and post-actions**:
  - **Azure Automation runbooks**, with a timeout that defaults to 60 minutes
  - **Manual steps**, which pause the job until someone acknowledges them
- **Readiness checks** run every 24 hours, or on demand from the Execute menu. They are an *Application Modification* check and a *Protection health* check [S33].
- The plan doesn't include resources automatically. You include each one. For Site Recovery VMs you also provide the **cache storage account** used for reprotect [S31, S32].

**Operations** [S33]:

- **Execute > Failover**: choose the region and the active **physical** zone. **Review zone mapping** shows how logical zones map to physical ones. You can fail over all or some of the resources.
- **Execute > Reprotect**: re-enables replication in the other direction. Microsoft says to reprotect as soon as possible to keep the unprotected window short.
- Portal-only for the agent: "Execute drills, failover, and reprotect operations from the portal, not through the agent" [S1]. The CLI and PowerShell also expose failover and reprotect [S28].

**Zonal versus regional:** "This capability supports only zone recovery and doesn't support regional recovery" [S30]. Regional resiliency is in limited preview and not part of this video [S24, S25].

**Site Recovery zone-to-zone, the protection layer underneath** [S34]:

- The VM must already be in an availability zone.
- VMs with ZRS managed disks aren't supported.
- You must fail over to a **different resource group**.
- The vault can be in another region and holds metadata only.
- The RTO SLA is up to one hour, and there's no RPO SLA.
- Trusted launch Linux VMs created after 1 April 2024 are supported. Ubuntu 24.04 is on the list [S35].

---

## 4. Support matrices

### 4.1 Goals and recommendations: detected zone resilience solutions [S5]

| Resource type | Detected solution |
|---|---|
| App Service Environment | App Service Environment zone redundancy |
| App Service Plan | App Service Plan zone redundancy |
| Application Gateway | App Gateway zone redundancy |
| Azure API Management | API Management zone redundancy |
| Azure Cache for Redis | Redis zone redundancy |
| Azure Cognitive Services | Cognitive Services zone redundancy |
| Azure Container Registry (and replications) | ACR zone redundancy |
| Azure Cosmos DB | Cosmos DB zone redundancy |
| Azure Data Explorer | Data Explorer zone redundancy |
| Azure Firewall | Firewall zone redundancy |
| Azure HDInsight cluster | HDInsight zone redundancy |
| Azure Kubernetes Service | AKS zone redundancy |
| Azure Load Balancer | Load Balancer zone redundancy |
| Azure Managed Grafana | Grafana zone redundancy |
| PostgreSQL flexible server / elastic cluster | PostgreSQL zone redundancy |
| Azure SQL Database | SQL DB zone redundancy |
| Azure SQL elastic pool | Elastic pool zone redundancy |
| Azure SQL Managed Instance | SQL MI zone redundancy |
| Azure Web PubSub | Web PubSub zone redundancy |
| Container Apps environment | Managed environment zone redundancy |
| Event Hubs cluster and namespace | Event Hubs zone redundancy |
| ExpressRoute Gateway | Zone-redundant ExpressRoute gateway |
| Host group | Host group zone redundancy |
| Managed Disk | Zone-redundant storage for managed disk |
| MySQL Flexible Server | Zone-redundant high availability |
| NAT Gateway | NAT Gateway zone redundancy |
| Public IP Address | Standard SKU zone redundancy |
| Public IP Prefix | Public IP prefix zone redundancy |
| Service Fabric cluster and managed cluster | Service Fabric zone redundancy |
| SQL virtual machine | SQL VM zone redundancy |
| Storage Account | Zone-redundant storage |
| Virtual Machine | VM in multi-zone VMSS / VM with cross-zone recovery / zone-pinned VM with ZRS data disks |
| Virtual Machine Scale Set | VMSS zone-redundant deployment |

Not on the list, so **Not evaluated**: virtual networks, Recovery Services vaults, SQL logical servers and anything else not shown. The matrix names the solution but not the exact property checked (for example, which load balancer frontend setting counts). The GA post says "41 Azure services" while the matrix has 36 types [S24, S5]. Avoid quoting a count on camera.

### 4.2 Drills: see the fault table in section 3.8 [S4]

### 4.3 Recovery plans: see the table in section 3.9 [S31]

---

## 5. Permissions, identities and resource providers

### 5.1 People (least privilege)

| Task | Minimum documented role | Scope | Source |
|---|---|---|---|
| View posture counts | Service Group Reader | Service group | S5 |
| View resource-level posture and recommendations | Service Group Reader + Reader | Service group + resources | S5 |
| Create a service group, add or remove members | Service Group Contributor + `Microsoft.Relationship/ServiceGroupMember/write` | Parent service group + member resources | S5 |
| Assign goals | Service Group Contributor (or Azure Resilience Management Goals Contributor) + `ServiceGroupMember/read` | Service group + resources | S5, S6 |
| Include, exclude or attest | Service Group Contributor | Service group | S5 |
| Rediscover | Service Group Contributor + `ServiceGroupMember/read` | Service group + resources | S5 |
| Postpone or dismiss recommendations | Contributor | Target resources | S5 |
| Create a usage plan | Write access to the resource group holding it (not documented as a named role) | Usage plan RG | S10 |
| Create, update and execute drills | Azure Resilience Management Drills Administrator | Service group | S4 |
| Manage the drill's Chaos Workspace and Automation account | Azure Resilience Management Drills Assets Administrator | Drill subscription | S4 |
| Drill monitoring setup (Log Analytics, DCE, DCR) | Log Analytics Contributor + Monitoring Contributor + User Access Administrator | Monitoring subscription | S4 |
| Create, manage and execute recovery plans | Azure Resilience Management Recovery Contributor or Recovery Administrator | Service group | S32 |
| Enable Site Recovery on a VM | Site Recovery Contributor (vault) + VM Contributor | Vault + VM | S34 |
| Create a health model | Contributor | Health model RG | S37 |

The Resilience Management role definitions weren't on the Learn built-in roles page when I checked. Look them up in your tenant (**Access control (IAM) > Roles**) before filming.

### 5.2 Managed identities

| Identity | Where | Needs |
|---|---|---|
| Drill identity (system- or user-assigned) | Drill > Permissions | Read service group resources, execute recovery plans, manage metrics. `rbacSetupMode` can automate built-in role assignment [S3, S28] |
| Recovery plan identity (system-assigned by default) | Recovery plan > Management | **Automation Job Operator** on the Automation account for runbook actions [S32]. Permission to add failed-over resources back to the service group and plan [S32] |
| Health model identity (system-assigned) | Health model > Identity | **Reader** on the resources it represents. Not assigned automatically [S37] |
| Lab Automation account (this project) | Created by Bicep | Reader on the lab resource groups (assigned by Bicep) |

### 5.3 Resource providers

| Namespace | Why | Source |
|---|---|---|
| `Microsoft.AzureResilienceManagement` | Usage plans, goals, drills and recovery plans | S10, S28 |
| `Microsoft.Management` | Service groups (tenant level) | S12 |
| `Microsoft.Relationships` | Service group membership | S13 |
| `Microsoft.Chaos` | Chaos Studio Workspace for drills | S3 |
| `Microsoft.Insights`, `Microsoft.OperationalInsights` | Drill monitoring | S3 |
| `Microsoft.Automation` | Drill custom faults; recovery plan runbooks | S3 |
| `Microsoft.CloudHealth` | Azure Monitor health models (resource type; registration not documented) | S37 |
| `Microsoft.RecoveryServices` | Site Recovery | S34 |

---

## 6. Status, preview and limitations

| Item | Status on 1 Dec 2026 |
|---|---|
| IRM posture, goals, recommendations, drills, recovery plans | GA (announced 17 Nov 2026) [S24]; Learn overview not labelled preview [S1] |
| Azure service groups | Public preview [S12] |
| Resiliency Agent in Azure Copilot | Preview [S1, S21] |
| Resiliency Agent in GitHub Copilot | Limited preview [S1] |
| Regional resiliency (goals, drills, plans) | Private or gated preview, depending on which Microsoft post you read [S24, S25]. Recovery plans: "Regional recovery No (not supported at this time)" [S31] |
| Azure Monitor health models | GA (17 Nov 2026) [S37] |
| Azure Monitor SLIs | Unclear: one API version, which is a preview version [S38] |
| Chaos Studio Workspaces | GA [S29] |

**Limitations worth saying out loud:**

- Zone resilience only. No regional recovery.
- 500 resources per service group for goals and drills [S5, S4].
- One drill per service group [S3].
- New resources need **Rediscover**. Recommendations can lag by a few hours [S6].
- Rediscovery sees only what the person running it can read [S6].
- Detection covers a fixed list of solutions. Custom designs need manual attestation [S6].
- A recovery plan only actively fails over Site Recovery-protected VMs and scale sets [S31].
- Drills need a health model or SLI, a recovery plan and a usage plan before they'll run [S3].
- The Resiliency Agent can't execute drills or failovers [S21].

---

## 7. Usage plans and pricing

**How billing works** [S10]:

- A usage plan is an ARM resource that names the subscription IRM charges go to. Several service groups can share one plan.
- A service group is billed only when **both** are true:
  1. it's enrolled in a valid usage plan
  2. it has at least one resiliency artifact: **goals, a recovery plan or a drill**
- **Goals plus enrolment is billable** even with no drill or plan.
- Billing is calculated **hourly** at a published **monthly** rate, and prorated if every artifact is deleted.
- Running a drill or a failover doesn't change the IRM charge. It depends on the artifacts existing.
- Charges show against the **usage plan's** resource ID in Cost Management, with tags identifying the service group.
- To keep the free features without charges, **remove the service group's enrolment**.

| Enrolled? | Artifacts | Charged? |
|---|---|---|
| No | Goals | No |
| Yes | None | No |
| Yes | Goals only | **Yes** |
| Yes | Drill or recovery plan | **Yes** |

**Rate:** not found. The pricing page linked from Learn returned nothing on 1 December 2026, and the Retail Prices API couldn't be reached from my research tools. Run `scripts/get-lab-prices.py`, or check the portal enrolment blade, before enrolling.

**Underlying resource costs are separate.** IRM's charge covers IRM. Zone-redundant SKUs, Site Recovery ($25 per protected instance per month after the first 31 days free [S39]), replica disks, Chaos Studio ($0.10 per action-minute list price [S40]; whether IRM drills meter through it isn't documented), Log Analytics and Automation are billed by their own services.

---

## 8. What you can automate

| Capability | Bicep/ARM | CLI | Portal |
|---|---|---|---|
| Service group | `Microsoft.Management/serviceGroups@2026-08-01`, **tenant scope** [S19] | `az service-group` (preview extension) [S18] | Yes |
| Membership | `Microsoft.Relationships/serviceGroupMember` (property shape changed between `2023-09-01-preview` and `2026-08-01`) [S13, S28] | `az rest` | Yes |
| Goal assignment | `Microsoft.AzureResilienceManagement/goalAssignments@2026-10-01`, extension on the service group [S28] | `az resiliency goal-assignment` [S28] | Yes |
| Exclude / attest | POST action only, not a deployable resource [S28] | `az resiliency goal-assignment update-goal-resource` [S28] | Yes |
| Usage plan + enrolment | `usagePlans` and `usagePlans/enrollments@2026-10-01`, resource group scope [S28] | `az resiliency usage-plan` [S28] | Yes |
| Drill | `drills@2026-10-01` [S28] | `az resiliency drill` [S28] | Yes |
| Recovery plan | `recoveryPlans@2026-10-01` [S28] | `az resiliency recovery-plan` [S28] | Yes |
| Site Recovery zone-to-zone | Complex ARM (fabrics, containers, policies). **Azure CLI not supported** [S34] | No | Yes (simplest) |
| Health model | `Microsoft.CloudHealth/healthmodels@2026-11-01` + quickstart template [S37] | n/a | Yes |

**Terraform:** no `azurerm` resources found. Everything would need `azapi_resource`.

**Decision for this lab: Bicep for the infrastructure, portal for IRM.**
- Bicep is Azure-native, and every lab resource has a stable resource type.
- Terraform has no real advantage here: the IRM pieces would need AzAPI either way.
- Service groups need **tenant-scope** deployment rights, which most people don't hold.
- The IRM API surface is days old, and the membership schema just changed.
- Putting goals or enrolment in IaC would **start billing on deploy**.
- And the video is about the portal experience.

---

## 9. The distinctions the video has to get right

1. **Posture measures configuration.** A green resource means IRM found a recognised configuration. It doesn't test your app's dependencies, DNS, connection retry logic, capacity in the surviving zones or the people in your runbook.
2. **A drill injects faults into your own resources.** It works one resource type at a time, through Chaos Studio, while Azure's zones carry on running. It proves the scenario you designed.
3. **Recovery plans orchestrate; other things protect.** Site Recovery or a zone-redundant SKU provides the protection. The recovery plan sequences failover for the things that need an active failover.
4. **Everything here is zonal.** It handles losing one zone in one region. Regional disaster recovery is a different design, and IRM's regional features aren't generally available.

---

## 10. Feasibility verdict (updated 10 December 2026)

| Part | Feasible? | Notes |
|---|---|---|
| Service group hierarchy (parent, app, platform), shared NAT gateway, goals, posture, roll-up | **Yes, free** | Needs Service Group Contributor at the root, or a delegated parent. Keep drills and plans on the group with direct members |
| Recommendations, exclusion | **Yes, free** | Capture booking VM recommendations **before** enabling Site Recovery |
| Fix with Site Recovery zone-to-zone (ledger and API) | **Yes** | Free for 31 days per VM. Allow an overnight posture refresh |
| Recovery plan with two ordered groups, a manual step and DNS runbooks | **Yes, paid** | Runbook behaviour inside the plan isn't documented. The runbooks need no parameters, and there's a manual fallback |
| Availability Zone Down Drill with measured downtime and lost bookings | **Yes, paid, with care** | Isolated lab only. Several behaviours are undocumented (runbook section 5.2), so rehearse once. **Needs your explicit approval before each run** |
| PaaS forced failover (SQL, PostgreSQL, App Service) | Possible, not recommended for this video | Extra cost, unclear zone semantics for SQL, and the app wouldn't use it |
| Resiliency Agent | Optional | Preview and tenant-dependent |

**Recommendation:**
1. Record the free story on Day 1.
2. Enable Site Recovery overnight.
3. Enrol only the app group on Day 2, once you've confirmed the rate.
4. Run one rehearsal drill and one recorded drill.
5. Unenrol and clean up on Day 3.
