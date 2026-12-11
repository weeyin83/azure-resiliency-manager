# YouTube script: Does your Azure app survive losing a zone?

**Working title:** Does Your Azure App Survive Losing a Zone? | Infrastructure Resiliency Manager Tested
**Channel:** Techielass (Sarah Lean) · **Target length:** about 10 minutes · **Written:** 10 December 2026 (replaces the 1 December version) · **Updated:** 11 December 2026: the drill now watches `hm-ceilidh-tickets`, the health model from the health models video

## Why this version is longer

The first script ran about six and a half minutes and only explained recovery plans. This one demos all three of the bigger features:
- service groups, with a hierarchy and a shared resource
- a recovery plan with ordered groups, a manual step and DNS runbooks
- a drill where something breaks, comes back and gets measured

That takes about three more minutes. You've confirmed a 10-minute video is fine, so it stays as one video.

## Length (measured with code)

| | |
|---|---|
| Spoken words (lines marked SARAH, excluding [directions] and the ALT lines) | **1,244** |
| Speech only at 140 / 150 words per minute | 8:53 / 8:18 |
| Demo-only moments (title card, form fills, time-lapse, report) | 87 seconds |
| Estimated runtime | **10:20** at 140 wpm · **9:45** at 150 wpm |
| ALT lines (not counted; use only if they match the footage) | 131 words |

| Time (140 wpm) | Section | Words | Speech | Demo-only |
|---|---|---|---|---|
| 0:00 to 0:44 | Hook | 91 | 39 s | 5 s |
| 0:44 to 1:16 | What it is | 65 | 28 s | 4 s |
| 1:16 to 1:52 | The lab | 75 | 32 s | 4 s |
| 1:52 to 3:02 | Service groups | 131 | 56 s | 14 s |
| 3:02 to 4:11 | Goals and posture | 143 | 61 s | 8 s |
| 4:11 to 5:13 | Recommendations | 129 | 55 s | 6 s |
| 5:13 to 6:21 | Recovery orchestration | 145 | 62 s | 6 s |
| 6:21 to 8:53 | The drill | 270 | 116 s | 36 s |
| 8:53 to 9:49 | Costs and limits | 132 | 57 s | 0 s |
| 9:49 to 10:20 | Close | 63 | 27 s | 4 s |

## The thread through the video

The hook plants three questions, and each part of the video pays one off:

1. **Which bits would survive losing zone one?** Service groups and goals give the posture.
2. **What do I do about the bits that wouldn't?** Recommendations give four decisions, plus Site Recovery and a recovery plan.
3. **How do I prove it?** The drill, with measured downtime and lost bookings.

The NAT gateway is planted in the hook. It comes back as a shared dependency in service groups, gets handed to the platform team in recommendations, and turns up as the gap the drill never tested in the limits section.

## How to read this script

- **SARAH:** lines are spoken. Everything else is a direction.
- **[ON SCREEN]** is a graphic, caption or lower third added in the edit.
- **[DEMO]** is a screen recording to capture. Speed up form filling and waiting in the edit.
- **[CUT TO]** is a hard cut. **[SPLIT SCREEN]** is two recordings side by side.
- **[ALT]** and **[VERIFY ON THE DAY]** lines depend on what your lab shows. Say only what the footage shows.
- **[X]**, **[Y]** and **[N]** are filled in from `traffic-check.py`'s summary after the recorded drill.
- Timestamps are estimates at 140 words per minute. Re-time them after the edit for the YouTube chapters.

---

### [0:00] Hook

[ON SCREEN] Full-screen browser on the Ceilidh Tickets storefront: the big zone number changes with each refresh, the green "Bookings open" panel shows the ticket count climbing.

[SPLIT SCREEN] Right-hand third: `traffic-check.py` scrolling "web OK z1 | booking OK #1204 api z1 ledger z1".

**SARAH:** This is Ceilidh Tickets, a little booking site I've built in UK South. The storefront runs across three availability zones, so each refresh can come from a different zone. Behind it, though, the booking API and the ledger it writes to are two VMs in zone one, sharing a NAT gateway that's in zone one too. So I've got three questions. Which bits would survive losing zone one? What do I do about the bits that wouldn't? And how do I prove it before a real outage proves it for me?

[CUT TO] Title card: "Does your Azure app survive losing a zone?"

### [0:44] What it is

[DEMO] Portal search "Resiliency" > Overview. Hover down the menu: Service groups, Goals and recommendations, Recovery plans, Drills, Usage plans.

[ON SCREEN] Lower third, 5 seconds: "I work at Microsoft. This video is my own testing and opinions."

**SARAH:** Azure Infrastructure Resiliency Manager is built for those questions. It went generally available in November 2026, lives under Resiliency in the portal, and right now it's all about zones. It shows your resiliency posture, gives you goals and recommendations, runs zone down drills and orchestrates recovery. Posture, goals and recommendations are free, while drills and recovery plans cost money, and I'll come back to that.

### [1:16] The lab

[ON SCREEN] The architecture diagram from `04-demo-environment/README.md`, built up block by block: storefront (green), booking engine (red), shared platform (amber), data (grey).

**SARAH:** Here's the lab. The storefront is a scale set behind a load balancer. The booking engine is the legacy part: a ledger VM holding every booking on disk and an API in front of it, both in zone one, finding each other through private DNS. The platform team owns the network, the DNS zone and that NAT gateway. I've added two storage accounts and a small SQL database so there's a realistic spread of gaps.

### [1:52] Service groups

**SARAH:** These resources sit in three resource groups, and one of them belongs to another team, so the first job is telling Azure they're one application. That's what a service group is for.

[DEMO] Resource resiliency > Create service group: `Events business` under the root. Then `Ceilidh Tickets`: parent Events business, Tier 1, Members tab with rg-tix-web, rg-tix-booking, rg-tix-data and the resource ng-tix-shared. Then `Shared platform`, Tier 0, with rg-tix-platform. Speed up the form filling 2x.

**SARAH:** Ceilidh Tickets goes under a parent called Events business, with the three resource groups plus the NAT gateway on its own. A Shared platform group gets the platform resource group, so the NAT gateway sits in both. That's how you model a shared dependency, and a resource in two groups gets assessed against the more critical one.

[DEMO] Service Groups blade, tree expanded: Events business > Ceilidh Tickets, and Shared platform alongside.

**SARAH:** Service groups sit outside your management groups and subscriptions, can pull from any subscription in the tenant, and don't give anyone access to their members. They're still in public preview. With the app grouped, I can tell IRM what good looks like.

### [3:02] Goals and posture

[DEMO] Ceilidh Tickets > Goals and Recommendations > Assign goals > tick "Track this service group against a zonal resiliency goal" > Assign.

**SARAH:** A zonal resiliency goal changes nothing on the resources. It sets the bar they're measured against. The parent gets one too, and the platform group got its goal automatically because it's Tier 0.

[CUT TO] Posture view a few minutes later. Zoom on the resilience summary, then the resource list.

**SARAH:** That answers my first question. The scale set, load balancer, public IP and ZRS storage are zone resilient. The ledger, the API, the NAT gateway, the LRS storage and the database aren't, and the NAT gateway shows up in the platform group too. The parent rolls it all up, counting each resource once. Anything IRM doesn't assess sits under Not evaluated, and that's still on you.

[ON SCREEN] Callout: "A VM passes if it's in a multi-zone scale set, replicated to another zone with Site Recovery, or zone-pinned with ZRS data disks."

**SARAH:** A VM has three ways to pass. If you've built something IRM can't detect, you can attest it, and if something doesn't need to survive a zone outage, you exclude it. My exports storage only holds files I can regenerate, so out it goes.

[DEMO] Exports storage account > Include/Exclude Resources. Open the reason dropdown so both reasons are visible. Choose "Zone resiliency not required for this resource". Save.

[ALT, only if the storefront OS disks show red] **SARAH:** The scale set's OS disks show up too. They belong to stateless instances, so I'm excluding those as well.

### [4:11] Recommendations

[DEMO] Recommendations tab. Open the booking VM recommendation, then the NAT gateway, then the SQL database. Zoom on rationale, remediation steps and the cost indicator.

**SARAH:** The red resources get recommendations showing what's affected, why it matters, how to fix it and a rough cost. The NAT gateway's fix is the StandardV2 SKU, zone redundant at the same price, though it can't be upgraded in place. The database is on Basic, which can't be zone redundant, so fixing it means a new tier and a proper jump in cost.

[ON SCREEN] Four cards: FIX (ledger and API: Site Recovery to zone 2) · HAND OVER (NAT gateway: platform team, StandardV2) · EXCLUDE (exports storage) · ACCEPT (SQL Basic: known risk).

**SARAH:** So I protect the booking VMs with Site Recovery into zone two, hand the NAT gateway to the platform team, and write the database down as a known risk. That's my second question answered.

[CUT TO] Posture after Site Recovery and a rediscover: ledger and API green, "VM with cross-zone recovery".

**SARAH:** Once replication's healthy and I rediscover, both VMs go green. Replication only gives me a copy in zone two, though. Something still has to bring those copies up in the right order.

### [5:13] Recovery orchestration

[DEMO] Ceilidh Tickets > Recovery Plans > rp-tix-zonal > Resources: ledger and API included with Azure Site Recovery; scale set, load balancer, public IP and ZRS storage marked as excluded automatically.

**SARAH:** That's the job of a recovery orchestration plan, and this is the bit people mix up. The plan orchestrates recovery and leaves protection to something else. For my VMs that's Site Recovery, and zone-redundant services like the load balancer fail over by themselves, so the plan leaves them out.

[DEMO] Manage groups: `ledger` first, `booking-api` second. Zoom on the actions: pre-step manual `confirm-zone1-down`, post-steps `dns-ledger` and `dns-api`.

**SARAH:** Groups run in order and everything inside a group runs together, so the ledger comes back before the API that needs it. First, a manual step pauses the job until someone confirms the zone one ledger is stopped, because two ledgers taking bookings would be worse than the outage. After each group, a runbook repoints DNS, since a failed-over VM gets a new IP unless you plan for it.

[DEMO] Execute > Plan readiness check (on demand) > Ready.

**SARAH:** Readiness checks run daily or whenever you ask. It's zonal only, too, with no regional recovery in this release. That leaves question three, which is proving it.

### [6:21] The drill

[ON SCREEN] Table, built row by row: VM, shut down · Scale set, its instances in that zone shut down · Load balancer, that zone taken out of rotation · Databases, forced failover. Footer: "Powered by Azure Chaos Studio".

**SARAH:** An Availability Zone Down Drill simulates losing a zone by injecting faults into your own resources with Azure Chaos Studio. VMs shut down, a scale set loses that zone's instances, the load balancer stops sending traffic there and databases get a forced failover. Anything outside the drill's scope carries on as normal, which matters later.

[DEMO] Drill definition, quick cuts: Basics (UK South Chaos Workspace) · Drills scope (ledger and API "via recovery plan") · Fault designer (public IP fault set to Exclude) · Monitoring (`hm-ceilidh-tickets` selected) · Overview showing Ready.

**SARAH:** It needs a usage plan, a recovery plan, and a health model or SLI to measure health. I'm reusing one that goes red when customers can't book, and I'll show how I built it in a separate video. My booking VMs come in through the recovery plan, and I've excluded the public IP's network rule fault, because that would block every zone at once.

[ALT, if the health models video is already out] **SARAH:** I'm reusing the health model from my health models video, linked up here, which goes red when customers can't book.

[FALLBACK: if the Monitoring tab doesn't offer `hm-ceilidh-tickets`, build `hm-tix-zone-demo` (portal-setup C2), drop the health model sentence above and use the `hm-tix-zone-demo` ALT line in the fault window.]

[DEMO] Execute drill > region UK South, zone 1 > Execute fault injection.

[SPLIT SCREEN] Left: drill run details, then `hm-ceilidh-tickets` in the Graph view (Storefront degraded, then Customer can book and the root unhealthy). Right: `traffic-check.py`. Time-lapse the fault window to about 15 seconds, with an on-screen clock.

[EDIT NOTE: the model turns red a few minutes after the checker shows bookings down. The availability test runs about once a minute across its five locations, retries before it reports a failure, and the signal averages over 5 minutes. Keep "Bookings stop straight away" over the checker, cut to the model when Customer can book changes, and leave the clock on screen so viewers see the gap.]

**SARAH:** This is an isolated lab, never production. I'm taking out zone one, and on the right a script checks the storefront and makes a booking every second. The storefront keeps answering from zones two and three, so the health model only marks it degraded, with the load balancer's probe health down to about two thirds. Bookings stop straight away, and a few minutes later the customer can book check goes red.

[ALT, if you used `hm-tix-zone-demo`] **SARAH:** The storefront keeps answering from zones two and three, and the load balancer's probe health drops to about two thirds. Bookings stop straight away.

[VERIFY ON THE DAY: keep "about two thirds" only if the Storefront's Health Probe Status signal shows it, and "a few minutes later" only if Customer can book goes red while bookings are still down. Write the delay in the runbook's results log.]

[DEMO] Mark step as complete > Failover stage. Recovery job pauses at the manual step > acknowledge > group 1 completes > `dns-ledger` output "ledger.tix.internal: 10.42.2.10 -> ..." > group 2 > `dns-api` output. Speed up the waits.

**SARAH:** The failover stage runs my recovery plan. It waits at the manual step, I confirm, the ledger comes up in zone two, the runbook moves its DNS record, and the API follows.

[ALT, if the group actions didn't run inside the drill] **SARAH:** In my testing the runbooks didn't fire inside the drill, so I ran them by hand, and that's worth knowing before you rely on them.

[ALT, if you lengthened the fault window in rehearsal] **SARAH:** I set the fault window to thirty minutes so the failover happens while zone one is still down.

[CUT TO] Terminal summary, zoomed: "Storefront: no failed checks", the booking outage line, the ledger zone change and the DATA LOSS line.

[VERIFY ON THE DAY: say only what the checker's summary shows.]

**SARAH:** And that answers question three. The storefront didn't drop a request. Bookings were down for [X] minutes, and [Y] confirmed bookings didn't make it across, which is my real recovery point from a customer's side.

[ALT, if the storefront dropped requests] **SARAH:** The storefront dropped [N] requests while the load balancer caught up, then carried on.

[ALT, if no bookings were lost] **SARAH:** Bookings were down for [X] minutes, and every confirmed booking made it across.

[DEMO] Reprotection stage > Failover (Reverse) and Reprotect (Reverse) if the run offers them > End execution > attestation > Download report. Open the HTML report for two seconds.

**SARAH:** Then you reprotect, fail back when you're ready, end the run and download the report.

### [8:53] Costs and limits

[ON SCREEN] Three columns. FREE: posture, goals, recommendations. PAID (usage plan, hourly per service group): drills, recovery plans. WATCH OUT: enrolled + goals = billed.

**SARAH:** Now the money. Drills and recovery plans need a usage plan, billed hourly per service group since the first of December 2026. A group enrolled with only goals still gets billed, so enrol just the group you're drilling and unenrol it afterwards, and check the pricing page for the rate. Protection costs extra too: Site Recovery is twenty-five dollars per VM per month at list price after thirty-one free days.

**SARAH:** A few limits are worth knowing: five hundred resources and one drill per service group, new resources need a rediscover, and recommendations can lag by hours. And remember the NAT gateway. The drill never touched it, so this run tells me nothing about it. A drill tests what's in scope, and your dependencies and the people following the runbook need testing too.

### [9:49] Close

[ON SCREEN] Recap: 1. Group the app and set a zonal goal. 2. Fix, hand over, exclude or accept every gap. 3. Orchestrate the recovery and drill it.

**SARAH:** So, back to those three questions. Posture showed me what would survive, the recommendations told me what to do about the rest, and the drill proved it with numbers. Group your app, set a zonal goal, deal with every gap on purpose, then drill it. The posture view's free, so start there. The Bicep's linked below, and drop your questions in the comments.

[ON SCREEN] End screen with the Techielass logo, links and a related-video slot (the health models video once it's live).

---

## Fact check for every claim in the narration

Source names refer to `01-research/sources.md`.

| Line | Source | Status |
|---|---|---|
| GA in November 2026, under Resiliency in the portal, focused on zones | Tech Community GA post (17 Nov 2026); IRM overview | Documented |
| Posture, goals and recommendations free; drills and recovery plans paid | IRM overview; Billing and pricing | Documented |
| Service groups sit outside the hierarchy, span subscriptions in a tenant, grant no access to members, public preview | Service groups overview | Documented |
| A resource in two groups is assessed against the more critical one | Assign goals and view posture ("follows the higher tier") | Documented |
| Parent posture includes child groups' resources, counted once | Assign goals and view posture | Documented |
| Tier 0 assigns the zonal goal automatically | Assign goals and view posture | Documented; **check it happens in your tenant** |
| A goal doesn't change resources; Not evaluated | Assign goals and view posture | Documented |
| Three ways a VM passes | Goals and recommendations support matrix | Documented |
| Attest custom solutions; exclude what doesn't need zone resilience | Assign goals and view posture | Documented |
| Recommendations show impacted resources, rationale, remediation, cost | Review recommendations | Documented |
| Standard NAT gateway is single-zone; StandardV2 zone redundant, same price, no in-place upgrade | NAT gateway overview; NAT gateway pricing; Azure update 547772 | Documented |
| SQL Basic can't be zone redundant | **Check against the recommendation text in your lab** | Verify |
| Plan orchestrates, protection comes from Site Recovery or HA; HA resources excluded automatically | About Recovery Orchestration Plan; support matrix | Documented |
| Groups in sequence, resources in a group in parallel; manual steps pause; runbook pre/post steps | Create and configure; Execute failover and reprotect | Documented |
| Failed-over VM gets a new IP unless planned (static IP, source shut down) | Site Recovery zone-to-zone page | Documented |
| Readiness checks every 24 hours and on demand; zonal only | Execute failover and reprotect; support matrix | Documented |
| Faults per resource type; Chaos Studio underneath | Drills support matrix | Documented |
| Usage plan, recovery plan, and health model or SLI needed | Define a zone down drill | Documented |
| Reusing a health model that goes red when customers can't book | Health models video lab: `hm-ceilidh-tickets` and its Customer can book availability test | Lab design. **Check the drill's Monitoring tab offers it** (runbook Q10) |
| Runbooks and manual step run inside the drill's failover stage | Not documented | **Verify in rehearsal** (ALT line ready) |
| Storefront only degraded; probe health drops to about two thirds | Expected from 1 of 3 instances down; the model's thresholds (degraded below 100, unhealthy below 34) | **Verify on the day** |
| Customer can book goes red a few minutes after bookings stop | Availability test every 5 minutes from 5 locations, retries before failing; 5-minute signal window | **Verify on the day** (runbook Q7) |
| Downtime [X], lost bookings [Y] | `traffic-check.py` summary from the recorded run | Fill in |
| Billing from 1 December 2026, hourly per service group; goals + enrolment billed | Billing and pricing | Documented. **Rate not published where I could read it** |
| Site Recovery $25 per protected VM per month after 31 days free | Site Recovery pricing | Documented (list price, USD) |
| 500 resources per service group; one drill per service group; rediscover; recommendations lag | Goals support matrix; Define a drill; Assign goals | Documented |
