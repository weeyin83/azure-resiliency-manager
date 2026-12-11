# Video plan

Updated 10 December 2026. This version demos service groups, the recovery plan and the drill in full, on the bigger "Ceilidh Tickets" lab.

## Title

**Recommended:** Does Your Azure App Survive Losing a Zone? | Infrastructure Resiliency Manager Tested

Alternatives, in the patterns your channel already uses:

1. Azure Infrastructure Resiliency Manager Explained | Service Groups, Recovery Plans and Zone Down Drills
2. I Took a Zone Away From My Azure App | Zone Down Drill and Recovery Plan Demo
3. What is Azure Infrastructure Resiliency Manager? | Find and Fix Your Zone Gaps
4. Azure Recovery Orchestration Plans and Zone Down Drills, Tested

**Thumbnail idea:**
- Sky-blue (#98D8F0) background with three cut-out server racks labelled 1, 2 and 3.
- Rack 1 is greyed out with a red plug pulled.
- A small "Tickets" sign glows green on rack 2.
- Deep ink (#2A1A7A) text: "ZONE 1 DOWN. STILL SELLING?"
- Your face bottom right.

## The central question, split into three

> How do I know whether my Azure application is actually resilient to an Availability Zone outage, and what can I do about the gaps?

The hook turns it into three questions, and each third of the video answers one:

| Question in the hook | Answered by | Where |
|---|---|---|
| Which bits would survive losing zone one? | Service groups + zonal goal = posture | 1:52 to 4:11 |
| What do I do about the bits that wouldn't? | Recommendations: fix, hand over, exclude, accept. Site Recovery + recovery plan | 4:11 to 6:21 |
| How do I prove it before a real outage does? | Availability Zone Down Drill, with measured downtime and lost bookings | 6:21 to 8:53 |

The **NAT gateway** is the thread that ties it together:
- **Hook:** it's mentioned as sitting in zone one.
- **Service groups:** it's a shared dependency.
- **Recommendations:** it's handed to the platform team.
- **Limits:** it's the gap the drill never tested.

## Narrative

1. **Hook.** The storefront looks zone resilient because the page bounces between zones. The booking engine behind it doesn't. Three questions.
2. **What IRM is.** One sentence each on posture, goals and recommendations, drills and recovery. Free versus paid, with a promise to come back to cost.
3. **The lab.** Storefront (HA), booking engine (legacy, zone 1), shared platform (NAT gateway, DNS), data examples.
4. **Service groups.** Why the app needs one: three resource groups and another team's resource. Hierarchy, the shared NAT gateway in two groups, the higher-tier rule, preview status.
5. **Goals and posture.** A goal changes nothing; it sets the bar. Green, red, Not evaluated. The parent roll-up and Tier 0 auto-goal. The three ways a VM passes. Attest versus exclude, with the exports storage excluded.
6. **Recommendations.** Four decisions: fix (Site Recovery), hand over (StandardV2 NAT gateway), exclude, accept (SQL cost). The "after" posture, then the bridge: replication alone doesn't bring anything back.
7. **Recovery orchestration.**
   - Orchestration versus protection, with HA resources excluded automatically.
   - Groups in order, ledger before API.
   - The manual split-brain check, and the DNS runbooks that fix the new-IP problem.
   - Readiness checks. Zonal only.
8. **The drill.**
   - What faults do, the prerequisites, and why the public IP fault is excluded.
   - Zone 1 goes down: the storefront stays up and bookings stop.
   - The failover stage runs the plan and bookings come back.
   - The measured numbers, then reprotect, failback and the report.
9. **Costs and limits.**
   - Billing per enrolled service group since 1 December 2026, and the goals-plus-enrolment catch.
   - Site Recovery and database costs, and the limits.
   - The NAT gateway callback: a drill only tests what's in scope.
10. **Close.** Back to the three questions, a three-step recap, start with the free posture view, and questions in the comments.

## Section timings

Measured from the script with code, at 140 words per minute, plus demo-only moments.

| Time | Section | Spoken words |
|---|---|---|
| 0:00 | Hook | 91 |
| 0:44 | What it is | 65 |
| 1:16 | The lab | 75 |
| 1:52 | Service groups | 131 |
| 3:02 | Goals and posture | 143 |
| 4:11 | Recommendations | 129 |
| 5:13 | Recovery orchestration | 145 |
| 6:21 | The drill | 270 |
| 8:53 | Costs and limits | 132 |
| 9:49 | Close | 63 |
| **10:20** | **End** (about 9:45 at 150 wpm) | **1,244** |

**Length confirmed:** one video of about 10 minutes (Sarah, 10 December 2026). No split.

## Demonstration sequence

### Record in this order (it isn't the edit order)

Some states only exist once:
- "before" posture
- recommendations for the booking VMs, before Site Recovery fixes them
- zone 1 before the drill

Posture and recommendations take hours to refresh. The paid stage should be as short as possible.

| When | Session | What you capture | Edit section |
|---|---|---|---|
| Day 0, afternoon | Deploy | `deploy.sh`, `publish-runbook.sh`, traffic check passes. The same deployment creates the health models demo's monitoring pieces: check the availability test is passing. Nothing recorded except optional B-roll of the storefront | n/a |
| Day 1, morning | 1 | Storefront bouncing between zones with bookings climbing; Resiliency overview; subscription-wide Resource resiliency tab | Hook, What it is |
| Day 1, morning | 2 | Create the three service groups and members; tree view; assign goals on Ceilidh Tickets and Events business; check the Tier 0 auto-goal | Service groups, Goals |
| Day 1, after a few hours | 3 | **Before** posture on all three groups; parent roll-up; exclude the exports storage; **recommendations** for the booking VMs, NAT gateway and SQL | Goals, Recommendations |
| Day 1, late afternoon | 4 | Enable Site Recovery zone-to-zone on the ledger, then the API (B-roll, sped up). Leave it to replicate overnight | Recommendations (fix) |
| Day 2, morning | 5 | Rediscover; **after** posture (both VMs green, "VM with cross-zone recovery") | Recommendations (after) |
| Day 2, morning | 6 | **Paid starts.** Usage plan; recovery plan (resources, groups, actions, readiness). No health model to build: the drill reuses `hm-ceilidh-tickets` | Recovery orchestration |
| Day 2, midday | 7 | Drill definition until Ready (B-roll of every pane) | Drill set-up |
| Day 2, afternoon | 8 | **Rehearsal drill** (approval gate 1), full run, then fail back and reprotect to baseline. Note every behaviour the docs don't cover | Not used, or B-roll |
| Day 3, morning | 9 | **Recorded drill** (approval gate 2), split screen with the traffic check; runbook job output; report | Drill, Recovery orchestration |
| Day 3 | 10 | Talking-head pieces: hook, costs and limits, close. Fill [X] and [Y] first | Throughout |
| Day 3 | 11 | Restore, unenrol and clean up the same day | n/a |

Allow three days. Most of that is waiting for posture, replication and reprotect, not your time.

**Recording the health models video too?** Build `hm-ceilidh-tickets` and record that video on Day 1, before Site Recovery goes on in session 4 (see the health models video plan). Keep the model: it's the drill's monitor on Day 2. From Day 2 onwards, use only `break-fix.sh status` and `restore`, never its breaking commands.

## Shot list

| # | Shot | Notes |
|---|---|---|
| S01 | Storefront refreshing: zones 1, 2, 3, "Bookings open", count climbing | Full-screen browser, 125% zoom |
| S02 | `traffic-check.py` in a terminal, large font, dark background | All green, api z1 ledger z1 |
| S03 | Resiliency > Overview, menu expanded | Slow mouse movement |
| S04 | Resource resiliency tab before any service group | The subscription-wide view |
| S05 | Create service group: Events business, then Ceilidh Tickets members tab with 3 RGs + NAT gateway | Blur your tenant ID in the parent field |
| S06 | Create Shared platform, Tier 0 | |
| S07 | Service Groups tree view, expanded | The hierarchy shot |
| S08 | Assign goals pane with the zonal checkbox | Close-up on the checkbox |
| S09 | Platform group showing the goal already assigned | Tier 0 auto-goal |
| S10 | Posture summary and resource list on Ceilidh Tickets (before) | Hold 3 seconds on each state |
| S11 | NAT gateway red in Shared platform too | The shared dependency |
| S12 | Events business posture (roll-up) | |
| S13 | Include/Exclude dialog with the reason dropdown open | Both reasons readable |
| S14 | Booking VM recommendation | Capture the exact wording for the fact check |
| S15 | NAT gateway recommendation | Does it name StandardV2? Note it |
| S16 | SQL recommendation: rationale, steps, cost indicator | Zoom on the cost indicator |
| S17 | Site Recovery: between availability zones = Yes, target RG rg-tix-failover | B-roll, sped up |
| S18 | Posture after: ledger and API "VM with cross-zone recovery" | Proof the fix registered |
| S19 | Usage plan "Create and Upgrade" | Blur the subscription ID |
| S20 | `hm-ceilidh-tickets` Graph view: root, Storefront and Customer can book, all healthy, then Storefront degraded and Customer can book red | Before and during the drill. Built for the health models video, so there's nothing to set up |
| S21 | Recovery plan Resources: 2 VMs included, HA resources excluded automatically | The orchestration-versus-protection shot |
| S22 | Manage groups: ledger first, booking-api second; actions listed | Zoom on the manual step's description |
| S23 | Plan readiness check: Ready | |
| S24 | Drill Basics, Scope, Fault designer (public IP excluded), Monitoring, Ready | Quick cuts |
| S25 | Execute drill: region and zone selection | |
| S26 | Drill run through each stage; recovery job paused at the manual step; acknowledge | Screen-record the whole run; time-lapse in the edit |
| S27 | Runbook job output "ledger.tix.internal: 10.42.2.10 -> ..." | Automation > Jobs |
| S28 | Storefront page showing "Bookings unavailable", then "Bookings open, ledger zone 2" | The customer view |
| S29 | `traffic-check.py` summary: outages, ledger zone change, DATA LOSS line | Same clock as S26 |
| S30 | Drill HTML report | The audit trail |
| S31 | Talking head: hook, costs, close | |

**Privacy:** before publishing, blur:
- subscription IDs
- tenant IDs
- your public IP (in the NSG rule and the traffic-check URL)
- any email addresses

## Key points to land

1. **A service group is how IRM knows what your application is.** It can span resource groups and subscriptions and include another team's resource. A shared resource counts against the more critical group.
2. **Posture measures configuration.** A green resource means IRM recognised a zone resilience setup. It doesn't test dependencies, DNS, capacity in the surviving zones, or the people doing the recovery.
3. **Not evaluated means unchecked.** Treat it as unknown.
4. **Exclusion and attestation are decisions.** Exclude what doesn't need zone resilience. Attest only what you've proven.
5. **Some fixes aren't yours.** The NAT gateway belongs to the platform team, which is exactly why it's worth seeing in the app's posture.
6. **Replication isn't recovery.** Site Recovery gives you a copy. The recovery plan brings copies up in order and runs the steps around them, like the split-brain check and DNS.
7. **A drill injects faults into your own resources.** Azure's zones keep running. It tests what you put in scope, and nothing outside it.
8. **Measure from the customer's side.** Downtime and lost bookings are numbers the app owner understands. A green tick isn't.
9. **Zonal only.** Regional disaster recovery is a different design and isn't in this release.
10. **Billing.** Free features need no usage plan. Enrolment plus any artifact, goals alone included, is billed hourly per service group.

## Deliberately left out

- **Resiliency Agent.** Preview and tenant-dependent. Optional B-roll only. Could be its own short.
- **SLIs.** They need an Azure Monitor workspace and metric plumbing. The health model is simpler for the demo.
- **Custom runbook faults** for unsupported resource types. Mention in the description.
- **PaaS forced failover** (zone-redundant SQL or PostgreSQL). The cheapest zone-redundant options add roughly £6.50 to £7.70 a day at list price, for something the app wouldn't use. On top of that, Chaos Studio describes its SQL failover template as a geo-replication failover rather than a zone one, so I'd want to test it before filming. It's a good follow-up video.
- **Logical versus physical zones.** It's in the runbook. If you have five spare seconds in the drill section, show the "Review zone mapping" pane.
- **Regional resiliency.** Not generally available.

## YouTube description template

```
Can your Azure app survive losing an availability zone? I built a small ticket-booking
app in UK South with a highly available storefront and a single-zone back end, then
pointed Azure Infrastructure Resiliency Manager at it: service groups, zonal goals,
recommendations, a recovery orchestration plan and an Availability Zone Down Drill.
Then I took zone one away and measured what customers would have seen.

Disclosure: I work at Microsoft. This video is my own testing and my own opinions.

CHAPTERS
0:00 Would it survive losing a zone?
0:44 What Infrastructure Resiliency Manager does
1:16 The lab
1:52 Service groups
3:02 Goals and resiliency posture
4:11 Recommendations
5:13 Recovery orchestration plans
6:21 Availability Zone Down Drill
8:53 Costs and limitations
9:49 Wrap up
(re-time after the edit)

LINKS
Lab code (Bicep): <repo link>
Infrastructure Resiliency Manager overview: https://learn.microsoft.com/en-us/azure/resiliency/infrastructure-resiliency-manager-overview
Billing and pricing: https://learn.microsoft.com/en-us/azure/resiliency/infrastructure-resiliency-manager-pricing
Service groups: https://learn.microsoft.com/en-us/azure/governance/service-groups/overview
Goals support matrix: https://learn.microsoft.com/en-us/azure/resiliency/goals-recommendations-support-matrix
Recovery plans: https://learn.microsoft.com/en-us/azure/resiliency/recovery-orchestration-plan-about
Drills support matrix: https://learn.microsoft.com/en-us/azure/resiliency/availability-zone-down-drills-support-matrix
Site Recovery between zones: https://learn.microsoft.com/en-us/azure/site-recovery/azure-to-azure-how-to-enable-zone-to-zone-disaster-recovery
NAT gateway StandardV2: https://learn.microsoft.com/en-us/azure/nat-gateway/nat-overview

MORE FROM ME
What is Chaos Engineering? https://www.techielass.com/what-is-chaos-engineering/
Deploying an Azure VM into an Availability Zone with Terraform: https://www.techielass.com/azure-vm-in-availability-zone-terraform/
Azure Monitor health models, with the same app: <link once live>

#Azure #Resiliency #AvailabilityZones
```

Your Techielass blog posts were checked for links: the two above are the closest existing content. I found nothing of yours on IRM, service groups or Site Recovery.
