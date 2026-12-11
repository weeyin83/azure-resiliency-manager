# Azure Infrastructure Resiliency Manager: Techielass video project

Everything for a 9 to 10 minute YouTube video answering one question:

> **How do I know whether my Azure application is actually resilient to an Availability Zone outage, and what can I do about the gaps?**

First prepared 1 December 2026. **Rebuilt 10 December 2026** so the video demos service groups, recovery plans and drills in full, on a bigger lab.

## Start here

### Development container

Open this repository in GitHub Codespaces or use **Dev Containers: Reopen in Container**
in VS Code (requires Docker and the Dev Containers extension locally).
After pulling container configuration changes, use **Dev Containers: Rebuild Container**.

The Ubuntu 24.04 container includes Azure CLI with Bicep, Python 3, jq,
PowerShell with PSScriptAnalyzer, Terraform, GitHub CLI, Git, Bash, curl and
the OpenSSH client. The Python scripts use only the standard library.
Startup checks require Python 3.8 or later and verify jq alongside the existing
infrastructure tools. Existing editor extensions and port 5500 forwarding are retained.

Container setup does not sign in to Azure or deploy resources. Before using the
lab, run `az login`, select your isolated lab subscription with
`az account set --subscription <subscription-id>`, and follow the
[demo prerequisites and deployment steps](04-demo-environment/README.md#deploy).
Azure CLI extensions needed for optional CLI workflows must be installed explicitly;
automatic extension installation remains disabled.

| Folder | What's in it | Open first |
|---|---|---|
| `01-research` | What IRM does, support matrices, permissions, status, pricing, sources, what's verified versus uncertain. Section 0 has the 10 December findings | `research-report.md` |
| `02-video-plan` | Title, the three-question narrative, timings, 3-day recording order, shot list, YouTube description | `video-plan.md` |
| `03-youtube-script` | The spoken script with directions, ALT lines and measured length (1,244 words, about 9:45 to 10:20) | `youtube-script.md` |
| `04-demo-environment` | The Ceilidh Tickets lab: one Bicep deployment for both demos, the app, the DNS runbook, scripts, a portal guide per demo, least-privilege access | `README.md`, then `portal-setup.md` (IRM) or `health-models-setup.md` (health models) |
| `05-demo-runbook` | Recording steps, validation, the safe drill plan with approval gates and rehearsal questions, fallbacks, troubleshooting, costs and cleanup | `demo-runbook.md` |

## Seven things to know before you start

1. **IRM went GA on 17 November 2026.** Service groups and the Resiliency Agent are still in preview.
2. **Posture, goals and recommendations are free.** Drills and recovery plans need a usage plan, billed hourly **per enrolled service group since 1 December 2026**. Enrolled with goals alone still counts.
3. **I still couldn't find the usage plan rate** (checked again on 10 December). Confirm it before you enrol.
4. **The lab is bigger:**
   - seven resource groups (one holds the health models demo's monitoring) and three service groups
   - two single-zone VMs that fail over in order
   - a shared single-zone NAT gateway

   It costs about **£4.20 a day** before IRM.
5. **Nothing here has been deployed to Azure.** The three-tier app and the traffic checker were run locally, including a simulated failover with lost bookings. The Bicep was structure-checked but not compiled. The PowerShell runbook hasn't been run.
6. **Drills shut down and fail over real VMs.** The runbook has approval gates, nine rehearsal questions the docs don't answer, and a restore plan. Use an isolated lab only.
7. **Plan three days,** mostly waiting for posture, replication and reprotect.

## The demo in one paragraph

**Ceilidh Tickets** is a small booking app in UK South:
- a **storefront** on a scale set across three zones, behind a Standard Load Balancer
- a **legacy booking engine**: a ledger VM and an API VM, both in zone 1, finding each other through private DNS
- a **shared platform**: a Standard NAT gateway in zone 1 that the app team doesn't own

The video goes through the features in order:
1. **Service groups** give IRM the app's shape: a parent, the app, and a platform group that shares the NAT gateway.
2. **The zonal goal** shows the gaps, and the **recommendations** lead to four decisions:
   - fix the booking VMs with Site Recovery
   - hand the NAT gateway to the platform team
   - exclude the regenerable storage
   - accept the SQL cost
3. **A recovery plan** brings the ledger back before the API. It has a manual split-brain check, and runbooks that repoint DNS to the failed-over VMs' new IPs.
4. **An Availability Zone Down Drill** takes zone 1 away. The storefront stays up and bookings go down until the plan brings them back in zone 2. A traffic checker measures the booking outage and how many confirmed bookings didn't make it across.

## A second demo on the same lab

The lab also runs an **Azure Monitor health models** demo: a health model built from the same Ceilidh Tickets service group, with an availability test that only passes when a customer can book. Its monitoring pieces deploy with the rest of the lab, and its guide is [04-demo-environment/health-models-setup.md](04-demo-environment/health-models-setup.md). The IRM drill can use the same health model as its monitor.
