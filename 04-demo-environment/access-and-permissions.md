# Access and permissions for the lab

The aim is least privilege: give each person and identity only the role it needs, at the narrowest scope, for as long as the lab exists.

Role names come from Microsoft Learn (October to November 2026), and the docs aren't consistent. The drill support matrix says "Recovery Plan Contributor", while the recovery plan pages say "Azure Resilience Management Recovery Contributor". **Check the exact names in your tenant** under **Access control (IAM) > Roles** before assigning anything.

## Your account (the presenter)

| Task | Role | Scope | Temporary? |
|---|---|---|---|
| Deploy the Bicep (7 resource groups and their resources, including `rg-tix-monitoring` for the health models demo) | **Contributor** | Lab subscription. Or ask an admin to pre-create the seven resource groups and grant Contributor on those only | Yes |
| Bicep assigns Reader and Private DNS Zone Contributor to the Automation identity | **Role Based Access Control Administrator**, constrained to those two roles if your org uses conditions | `rg-tix-booking`, `rg-tix-failover`, the `tix.internal` zone | Yes. Or set `assignAutomationRoles = false` and have an admin do it |
| Register resource providers | Contributor covers `*/register/action` | Lab subscription | No, one-off |
| Create the three service groups | **Service Group Contributor** on the parent you create under. Creating children of `Events business` is covered once you own it | Root, or a delegated parent | Yes |
| Add members | `Microsoft.Relationships/serviceGroupMember/write` on each member (Contributor on the lab resource groups includes it) **plus** Service Group Contributor on the group | Lab resource groups + service groups | Covered |
| Assign goals, exclude, attest, rediscover | **Service Group Contributor**, or Azure Resilience Management Goals Contributor for goals and attestation. Rediscovery only finds what *you* can read | Each service group | Yes |
| View posture and recommendations | Service Group Reader + Reader on the resources | Service groups + lab resource groups | Covered |
| Create the usage plan and enrol | Write on `rg-tix-resilience` (Contributor) | `rg-tix-resilience` | Yes |
| Enable Site Recovery on the ledger and API | **Site Recovery Contributor** on the vault + **Virtual Machine Contributor** on the VMs + write on `rg-tix-failover` | `rg-tix-resilience`, `rg-tix-booking`, `rg-tix-failover` | Covered by Contributor on those groups |
| Create, configure and run the recovery plan | **Azure Resilience Management Recovery Contributor** (or Recovery Administrator) | Ceilidh Tickets service group | Yes |
| Create and run the drill | **Azure Resilience Management Drills Administrator** | Ceilidh Tickets service group | Yes |
| Drill assets (Chaos Workspace, Automation account) | **Azure Resilience Management Drills Assets Administrator** | Drill subscription, or the drill RG if your admin can scope it | Yes |
| Drill monitoring setup (Log Analytics, DCE, DCR) | **Log Analytics Contributor + Monitoring Contributor + User Access Administrator** | Monitoring subscription | Yes. Remove **User Access Administrator** first |
| Create the health model | Contributor | `rg-tix-resilience` | Covered |

**Creating a service group under the tenant root is the awkward one.** Access to the root service group has to be granted by someone with `Microsoft.Authorization/roleAssignments/write` at tenant level. In a corporate tenant, ask an admin to create a parent such as `sg-labs` and give you Service Group Contributor on that, rather than granting anything at the root. Build `Events business` and `Shared platform` under it.

## Managed identities

| Identity | Created by | Needs | Scope |
|---|---|---|---|
| `aa-tix-recovery` (system-assigned) | Bicep | **Reader** | `rg-tix-booking`, `rg-tix-failover` (Bicep assigns it) |
| | | **Private DNS Zone Contributor** | The `tix.internal` zone only (Bicep assigns it) |
| Recovery plan `rp-tix-zonal` (system-assigned) | Portal | **Automation Job Operator** | `aa-tix-recovery` |
| | | To add failed-over VMs back to the service group: role not documented. **Option A:** nothing, and add them by hand. **Option B:** Service Group Contributor on Ceilidh Tickets + Contributor on the empty `rg-tix-failover` | See portal-setup C3 |
| Drill `drill-tix-zone` (system-assigned) | Portal | Whatever **Assess role assignment readiness** assigns. It reads service group resources, runs the recovery plan, writes monitoring data and injects faults | **Review the list before execution** |
| Health model `hm-tix-zone-demo`, or `hm-ceilidh-tickets` if you built it for the health models demo (system-assigned) | Portal | **Reader** (not assigned automatically) | `rg-tix-web`, `rg-tix-booking`, `rg-tix-failover`. For `hm-ceilidh-tickets`, see the health models section below |

Review what the drill assigned: drill > **Settings > Identity and permissions > View details**. Screenshot it for the runbook. It's useful evidence of the blast radius, and it's your list for cleanup.

### Why the runbook doesn't get more

The DNS runbook could have been simpler with Contributor on everything. Instead it can:
- read VMs and NICs in two resource groups
- change records in one DNS zone

It can't start, stop or change a VM, so a bug in it can't make an outage worse.

## Health models demo

Everything above covers the lab and the IRM demo. The health models demo needs much less.

| Task | Role | Scope |
|---|---|---|
| Create and edit the health model | Contributor (Microsoft Learn's minimum for create and manage) | `rg-tix-monitoring` |
| View the model | Reader | The model |
| Grant the model's identity its roles (`scripts/grant-healthmodel-access.sh`) | Owner or Role Based Access Control Administrator | The lab resource groups |
| Save a signal's data source in the designer | At least Reader on the target resource | Each resource |
| `scripts/break-fix.sh` (run-command, VM stop and start) | Virtual Machine Contributor (or Contributor) | `rg-tix-web`, `rg-tix-booking` |

Microsoft Learn says the model's identity needs **Reader** on the resources it represents and **Monitoring Reader** on any Log Analytics or Azure Monitor workspace its signals query, and that **Azure doesn't assign these automatically**.

| Identity | Role | Scope | Why |
|---|---|---|---|
| `hm-ceilidh-tickets` (system-assigned) | Reader | `rg-tix-web`, `rg-tix-booking`, `rg-tix-data`, `rg-tix-platform` | Discovery and metric signals |
| | Reader | `rg-tix-monitoring` | The Application Insights Availability metric |
| | Reader | `rg-tix-failover` | So the model still sees the booking VMs after an IRM drill fails them over |
| | Monitoring Reader (optional) | `log-tix-lab` | Only for the optional log signal |

`scripts/grant-healthmodel-access.sh` does all of this (`--with-logs` adds Monitoring Reader). Role assignments can take a few minutes to apply, and discovery runs every 5 minutes, so allow 10 minutes before deciding something's wrong. Microsoft doesn't document whether the identity also needs a role on the service group itself; if discovery stays empty, see fallback F1 in `health-models-setup.md`.

The health models demo doesn't need the IRM usage plan, or any Site Recovery or Automation roles. Health models are billed by Azure Monitor, per signal.

## Making it temporary

- **If you have Privileged Identity Management (PIM):** make the presenter roles *eligible* with a time limit (for example 8 hours) and activate them on recording day.
- **Without PIM:** give each assignment a description such as `IRM lab - remove by 2026-12-31`, and remove them at cleanup.

```bash
# List your lab-related assignments (run before and after cleanup)
az role assignment list --assignee "$(az ad signed-in-user show --query id -o tsv)" --all \
  --query "[?contains(scope, 'rg-tix') || contains(scope, 'serviceGroups')].{role:roleDefinitionName, scope:scope}" -o table

# Remove one
az role assignment delete --assignee "<object-id>" --role "<role name>" --scope "<scope>"
```

Deleting the resource groups removes role assignments scoped to them. Assignments at **subscription** or **service group** scope stay behind, as do assignments for identities that no longer exist (shown as *Identity not found*). `cleanup.sh` reminds you to check both.
