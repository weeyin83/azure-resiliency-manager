# Demo runbook

For recording the Ceilidh Tickets demo: service groups, goals, recommendations, a recovery plan and an Availability Zone Down Drill.

> **Safety first.**
> - The drill shuts down real VMs and fails over real VMs. Run it in the isolated lab only.
> - Nothing here runs automatically. Every disruptive step is a button **you** press after recording your approval in section 5.3.
> - Never point the drill at a service group that contains anything outside the `rg-tix-*` groups.

Shot numbers (S01 to S31) refer to `02-video-plan/video-plan.md`. Portal steps refer to `04-demo-environment/portal-setup.md`.

## 1. Before recording day

- [ ] Lab deployed with `deploy.sh`. Runbooks published and tested with DryRun.
- [ ] `traffic-check.py <trafficCheckBaseUrl> --count 20` is all green.
- [ ] Usage plan **rate confirmed** and written in the cost log (section 9). If you can't find it, decide whether to go ahead before Day 2.
- [ ] You can create service groups under the root or a delegated parent (try creating `sg-<i>-events` on Day 1 first thing).
- [ ] Logical-to-physical zone mapping noted from `preflight.sh`.
- [ ] Screen recorder set to 4K, with an on-screen clock for the drill sessions.
- [ ] Terminal: large font, dark theme, `traffic-check.py` ready to paste.
- [ ] Browser profile with only the lab tenant. Notifications off.
- [ ] `hm-ceilidh-tickets` built (`04-demo-environment/health-models-setup.md`), with the root Healthy and the availability test passing from all five locations.
- [ ] Mail notifications muted for the drill sessions. The model emails `ag-tix-lab` on every state change, so expect a Sev1 and a resolve per drill.
- [ ] Two days blocked for the drill sessions, with nothing urgent after the rehearsal.

## 2. Recording schedule

See the table in `02-video-plan/video-plan.md`. In short:

| Day | Free or paid | Main risk |
|---|---|---|
| Day 0 | Lab costs only | Deployment errors: see `04-demo-environment/README.md` |
| Day 1 | Free (plus lab) | Recommendations slow to appear. Capture them before enabling Site Recovery |
| Day 2 | **Paid from the moment you enrol** | Rehearsal drill uncovers undocumented behaviour. That's what it's for |
| Day 3 | Paid until you unenrol | Recorded drill. Unenrol and clean up the same day |

## 3. Step-by-step recording instructions

### Session 1: hook and overview (S01 to S04)

1. Start `traffic-check.py` in the terminal. It makes a booking every second, so the ticket count climbs on camera.
2. Record the storefront refreshing through zones 1, 2 and 3 with "Bookings open". *(S01, S02)*
3. Record Resiliency > Overview and the subscription-wide Resource resiliency tab. *(S03, S04)*

### Session 2: service groups and goals (S05 to S09)

Follow portal-setup **A2 and A3**. Record the forms at normal speed; you'll speed them up in the edit. Capture the tree view slowly. *(S07)*

### Session 3: before posture, exclusion, recommendations (S10 to S16)

1. Wait until posture shows the booking VMs. If recommendations are empty, wait longer. They can lag by hours.
2. Follow **A4 to A6**.
3. **Write down the exact wording** of the booking VM, NAT gateway and SQL recommendations. The fact-check table needs it.

### Session 4: Site Recovery (S17)

Follow **B1 to B5**. Ledger first, then the API. Leave it overnight.

### Session 5: after posture (S18)

Follow **B6**. Both booking VMs green, "VM with cross-zone recovery".

### Session 6: paid set-up (after confirming the rate)

Follow **C1 to C3**. Capture S19 to S23. Run the plan readiness check last and make sure it's **Ready**.

### Session 7: drill definition (S24)

Follow **C4** until **Ready**. Capture every pane as B-roll.

### Session 8: rehearsal drill (Gate 1)

Run section 5 in full. **Record it anyway.** If the take goes wrong tomorrow, rehearsal footage with a clear caption is better than nothing. Restore to baseline (5.7) and answer the questions in 5.2.

### Session 9: recorded drill (Gate 2, S25 to S30)

Run section 5 again, with the choices the rehearsal taught you. Copy the `traffic-check.py` summary into the results log (section 9).

### Session 10: talking head

Fill **[X]**, **[Y]** and **[N]** in the script from the results log. Pick the ALT lines that match what happened. Then record the hook, costs and limits, and the close.

## 4. Validation checklist (what you should see)

| Step | Expected | If not |
|---|---|---|
| After deploy | Storefront zones 1, 2, 3; bookings OK; api z1, ledger z1 | README troubleshooting |
| Service groups | Tree: Events business > Ceilidh Tickets; Shared platform beside it | Check the parent you picked |
| Goals | Zonal goal on Ceilidh Tickets and Events business; auto on Shared platform | If Tier 0 didn't auto-assign, assign it by hand and drop that line from the script |
| Before posture | Booking VMs, NAT gateway, LRS storage and SQL red; scale set, LB, web public IP and ZRS storage green | Rediscover, wait 15 minutes |
| NAT gateway | Red in Ceilidh Tickets **and** Shared platform | Check it was added as a member of Ceilidh Tickets |
| Parent | Events business counts the Ceilidh Tickets resources | Wait; check the goal is assigned on the parent |
| Exclusion | `stexport...` Excluded, under Not evaluated | |
| Site Recovery | Both VMs Protected, Healthy, recovery point less than 15 minutes old | Section 7 |
| After posture | Both VMs green | Rediscover, wait a few hours |
| Plan | 2 resources included; HA resources excluded automatically; ledger group first; 3 actions; readiness **Ready** | Section 7 |
| Drill | Scope shows the 2 VMs via the plan; public IP fault excluded; Monitoring set; status **Ready** | Section 7 |
| Runbooks | `Update-TixDns-All` with DryRun reports both records "already points at" | Check the Automation identity's roles |

## 5. Safe drill execution plan

### 5.1 Blast radius

| Resource | Fault | Expected effect | Recovers how |
|---|---|---|---|
| Storefront instance in zone 1 | Shut down (VM or VMSS fault) | 1 of 3 storefront VMs off. Storefront keeps serving | Restarts at the end of the fault window (**verify**), or `az vm start` |
| Load balancer, zone 1 backends | Admin state Down | Traffic only to zones 2 and 3 | Reset at the end (**verify**), or set Admin state back to None |
| `vm-tix-ledger`, `vm-tix-api` (zone 1) | Shut down, then failover through the plan | **Bookings down** until the plan brings both up in zone 2, in `rg-tix-failover` | Reprotect, then fail back and reprotect again |
| Private DNS records | Changed by the runbooks | Point at the zone 2 copies | `Update-TixDns-All` after failback |
| Public IP, NAT gateway, SQL, storage | **Excluded** | None | n/a |

Nothing outside the `rg-tix-*` groups and the drill's assets group should be touched. If the drill scope or run lists anything else, **stop**.

### 5.2 What the rehearsal has to find out

Microsoft's docs don't cover these. Write the answers in the issue log. Several decide which ALT line you use.

| # | Question | Why it matters |
|---|---|---|
| Q1 | Does the Flexible scale set's zone 1 instance get a fault at all (VMSS or VM fault)? | If not, use fallback F2 for the storefront |
| Q2 | When the fault window ends, do the **booking VMs restart in zone 1** on their own? | If they restart before the failover stage, bookings come back by themselves and the failover moves running VMs. See 5.5 |
| Q3 | Can you mark Fault Injection complete and start Failover **while the window is still open**? Microsoft's What's new page says the drill fails over "after fault injection completes", so expect the answer to be no | Decides the fault duration (5.5) |
| Q4 | Do the plan's **manual step and runbooks run inside the drill's failover stage**? | If not, use fallback F3 and the ALT line |
| Q5 | Are the failed-over VMs added back to the service group, or do they show `FailedOverResourceNeedsToBeAddedToServiceGroupAndRecoveryPlan`? | If they're flagged, add them by hand (F4) before Reprotect |
| Q6 | Where do **Failover (Reverse)** and **Reprotect (Reverse)** appear in the run? | Your failback route |
| Q7 | In `hm-ceilidh-tickets`, does the Storefront go degraded with the probe at about two thirds? How many minutes after bookings stop does Customer can book go red? Do the shut-down booking VMs show Unhealthy or Unknown? | The "about two thirds" and "a few minutes later" lines, and the edit note on the split screen |
| Q8 | How many confirmed bookings were lost? | It depends on which recovery point the plan uses, and the docs don't say |
| Q9 | Does a Chaos Studio charge appear the next day? | Cost log |
| Q10 | Does the drill's **Monitoring** tab offer `hm-ceilidh-tickets`? It lives in `rg-tix-monitoring`, not `rg-tix-resilience`. Answer this at drill definition (session 7), before the rehearsal | If not, build `hm-tix-zone-demo` (portal-setup C2) and use the script's FALLBACK and ALT lines |

### 5.3 Go/no-go (Gate 1 for the rehearsal, Gate 2 for the take)

All must be true:

- [ ] The subscription holds no production workloads, and the drill scope lists lab resources only.
- [ ] Drill readiness is **Ready**, and the plan readiness check is **Ready**.
- [ ] Both booking VMs: replication **Healthy**, recovery point under 15 minutes old.
- [ ] `traffic-check.py` running: storefront zones 1, 2, 3, bookings OK with api z1 ledger z1.
- [ ] `hm-ceilidh-tickets` is green, and `scripts/break-fix.sh status` shows every service running. No `break-fix.sh` until the run has ended and you're back at baseline.
- [ ] You know how to restore (5.7) and have **3 hours** free.
- [ ] Today's cost is logged and accepted.
- [ ] **Sarah's explicit approval recorded:**

| Gate | Approved by | Date and time (UK) | Zone | Fault duration | Notes |
|---|---|---|---|---|---|
| 1 (rehearsal) | | | 1 | 10 min | |
| 2 (recorded) | | | 1 | | |

### 5.4 Execution (portal only)

1. Start screen recording on **both** the portal and the terminal, with a clock visible in both.
2. Terminal: `python3 traffic-check.py <trafficCheckBaseUrl> --csv drill-run-<n>.csv`. Let it run for a minute so the "before" state is on record.
3. Second browser tab: the storefront page, which refreshes itself every 2 seconds.
4. Drill > **Overview > Execute drill**. Wait for the recovery plan readiness check to complete.
5. Select region **UK South**, zone **1**. If you're shown physical zones, use your mapping from `preflight.sh`. Select **Execute fault injection**.
6. **Fault Injection stage.** Watch for:
   - the zone 1 storefront instance stopping
   - the Storefront going **degraded** in `hm-ceilidh-tickets`, with the probe signal at about two thirds
   - a few minutes later, **Customer can book** going red and the Sev1 email arriving (note the time for the results log)
   - the checker showing the storefront only from zones 2 and 3
   - bookings going **DOWN** (api-unreachable)
   - the storefront page saying "Bookings unavailable"

   When the stage completes (or as soon as you're allowed, see 5.5), select **Mark step as complete**.
7. **Failover stage**
   1. The recovery job pauses at `confirm-zone1-down`. **Do what it says:** check `vm-tix-ledger` in `rg-tix-booking` shows **Stopped** or **Stopped (deallocated)**. Then acknowledge.
   2. Group `ledger` fails over. In `aa-tix-recovery` > **Jobs**, open `Update-TixDns-Ledger` and capture the output line "ledger.tix.internal: 10.42.2.10 -> ...". *(S27)*
   3. Group `booking-api` fails over, then `Update-TixDns-Api` runs.
   4. Within about 10 seconds of the API record changing, the checker shows bookings **OK** with **api z2 ledger z2**.
   5. If a VM shows the Needs Attention code from Q5, add it to the service group now (F4).
   6. Select **Mark step as complete**.
8. **Reprotection stage.** Wait for it to finish. This is replication running zone 2 to zone 1, and it can take a while. Then **Mark step as complete**.
9. **Failover (Reverse)** and **Reprotect (Reverse)**, if the run offers them, put the booking VMs back in zone 1. After the reverse failover, run `Update-TixDns-All` if the runbooks didn't run (Q4).
10. Select **OK**, then **End execution**, and complete the attestation. **Download report.** *(S30)*
11. Stop `traffic-check.py` with Ctrl+C. Copy the summary into the results log: storefront outages, booking outage start, end and duration, ledger zone path, and the DATA LOSS line. *(S29)*

**Expected timings (estimates; log the real ones):**

| Stage | Expected duration |
|---|---|
| Fault window | 10 minutes (default), or 30 if 5.5 says so |
| Failover of both groups, including the manual step and runbooks | 10 to 25 minutes |
| Reprotect | 30 to 60 minutes |
| Failover (Reverse) and Reprotect (Reverse) | The same again |
| **Total, including back to baseline** | **2 to 3.5 hours** |

### 5.5 Choosing the fault duration

Use the rehearsal's answers to Q2 and Q3:

| Rehearsal showed | For the recorded run |
|---|---|
| You can start Failover while the fault window is open | Set the duration to **30 minutes**, so the failover happens while zone 1 is "down". Use the "thirty minutes" ALT line |
| Failover only starts after the window, and the booking VMs **stay off** | Keep 10 minutes. The story works as it is |
| Failover only starts after the window, and the booking VMs **restart in zone 1** | Keep 10 minutes, but say so honestly: "When the fault window ended the original VMs came back in zone one, and the failover then moved them." The data-loss number will probably be zero |

Whatever happens, the runbook refuses to repoint DNS if it finds **two** running copies of a VM. If that happens, stop the copy you don't want (section 5.7, step 4) and re-run `Update-TixDns-All`.

### 5.6 Abort criteria

Stop and restore if any of these happen:

- Anything outside the lab appears in the drill run.
- Faults hit resources you excluded (NAT gateway, public IP, SQL, storage).
- `traffic-check.py` shows the **storefront** failing from all zones for more than 60 seconds. That means something other than a zone 1 simulation is happening.
- A stage errors and the portal offers no clear retry. The CLI has `az resiliency recovery-plan recovery-job retry`. Check its `--help` before using it.

IRM's docs don't describe cancelling a run mid-stage. Use **End execution** if it's available, then restore by hand (5.7). Log what happened.

### 5.7 Restore to baseline (manual)

1. **Storefront instance.** Check the zone 1 instance came back. If it didn't:
   ```bash
   az vm list -g rg-tix-web --query "[].{name:name, zone:zones[0]}" -o table
   az vm start -g rg-tix-web -n <zone-1 instance name>
   ```
2. **Load balancer.** Portal: `lbe-tix-web` > **Backend pools** > `bep-web`. Each instance's **Admin state** should be **None**. Set it back if it isn't.
3. **Booking VMs.** If they're still running in `rg-tix-failover`:
   - Use the drill's reverse steps, or recovery plan > **Execute > Failover**, choosing zone 1's physical zone.
   - Then **Reprotect**, so replication runs zone 1 to zone 2 again.
   - Check both VMs show replication **Healthy**.
4. **No split brain.** Run `az vm list -d --query "[?contains(name,'tix-ledger') || contains(name,'tix-api')].{name:name, rg:resourceGroup, zone:zones[0], power:powerState}" -o table`. There must be exactly **one running** ledger and **one running** API. If both copies of one are running, stop the one that isn't where you want it.
5. **DNS.** Start `Update-TixDns-All` (no DryRun). Expect "DNS records match the running VMs."
6. **Check.** The traffic check shows the storefront in zones 1, 2 and 3, and bookings OK with **api z1 ledger z1**. The health model is green.
7. Note the elapsed time and anything odd in the issue log.

---

## 6. Fallback demonstrations

Use these if something doesn't behave. Always tell viewers what was and wasn't tested.

| # | Problem | Fallback |
|---|---|---|
| F1 | The drill never reaches **Ready**, or you decide not to pay for the usage plan | Show the free half for real, then the plan and drill set-up from B-roll or Microsoft Learn screenshots, and say plainly that you didn't run it. Or publish the free half as a shorter video first, and follow up with the drill once it works |
| F2 | The Flexible scale set gets no fault | Keep the drill for the booking engine. For the storefront, stop its zone 1 instance by hand during the fault window (`az vm stop -g rg-tix-web -n <zone-1 instance>`, then `az vm start` afterwards). Say on camera that you did it by hand. **This needs the same approval** |
| F3 | The manual step and runbooks don't run inside the drill | When group 1 finishes, start `Update-TixDns-Ledger` by hand, then `Update-TixDns-Api` after group 2. Use the ALT line in the script |
| F4 | Failed-over VMs flagged `FailedOverResourceNeedsToBeAddedToServiceGroupAndRecoveryPlan` | Ceilidh Tickets > **Members > + Add**, select both VMs in `rg-tix-failover` > **Add**. Then update the plan if it asks. A good 10-second talking point |
| F5 | Recommendations still empty | Record them the next morning. If needed, show posture and point to the goals support matrix on screen |
| F6 | Site Recovery won't enable (kernel or agent) | Redeploy the booking VMs on Ubuntu 22.04 (`booking-vm.bicep`: offer `0001-com-ubuntu-server-jammy`, sku `22_04-lts-gen2`). This costs half a day |
| F7 | You can't create a service group under the root | Ask an admin for a delegated parent (`sg-labs`) with Service Group Contributor, and build the tree under it |

## 7. Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| Service group create fails with an authorisation error | No rights on the root service group | F7 |
| Posture doesn't list new members | Discovery hasn't run since you added them | **Rediscover resources**, wait 15 minutes. Rediscovery only sees what you can read |
| Usage plan enrolment seems stuck | Provider not registered | Register `Microsoft.AzureResilienceManagement`, retry |
| Site Recovery replication **Critical** | Agent can't reach the service | Check the NAT gateway is on `snet-booking` and outbound 443 isn't blocked |
| Plan readiness **Needs Attention** | Replication unhealthy, or new resources in the group | Fix replication; re-run the readiness check; read the code shown |
| Runbook fails "No running copy of vm-tix-ledger" | It ran before the VM started, or the Automation identity can't read `rg-tix-failover` | Check the role assignments; re-run the runbook |
| Runbook fails "More than one running copy" | Both zone 1 and zone 2 copies running | 5.7 step 4, then re-run |
| Runbook fails on `Get-AutomationVariable` | Variables missing | Redeploy with `deploy.sh` at baseline (it creates them) |
| Runbook job doesn't start from the plan | Plan identity lacks **Automation Job Operator** | portal-setup C3 |
| Bookings stay down after the API record changes | DNS cache, or the API's own ledger lookup | Wait 10 seconds (TTL). Check the ledger record too. Restart `tix-api` with run-command if needed |
| Drill readiness lists missing roles | Drill identity not set up | **Assess role assignment readiness**, then refresh |
| Health model shows nothing | Its identity has no Reader | `hm-ceilidh-tickets`: `scripts/grant-healthmodel-access.sh`. `hm-tix-zone-demo`: portal-setup C2 step 2 |
| Customer can book is red before the drill starts | A service is still stopped, or the availability test's NSG rule is missing | `scripts/break-fix.sh restore`, then `status`. If `nsg-tix-web` has no `Allow-HTTP-From-AppInsights-Availability` rule, rerun `deploy.sh` at baseline |

## 8. Cleanup

Run `04-demo-environment/scripts/cleanup.sh` the same day you finish, after restoring to baseline. The order, the leftover-charge list and the cost table are in `costs-and-cleanup.md`.

`cleanup.sh` also removes `rg-tix-monitoring` and the health model's role assignments, so run it only once both videos are recorded.

## 9. Logs to fill in

### Approval log

Section 5.3.

### Cost log

| Date | Item | Rate | Hours | Cost | Notes |
|---|---|---|---|---|---|
| | IRM usage plan, Ceilidh Tickets | per month: | | | Enrolled at: Unenrolled at: |
| | Lab resources | about £4.20 a day | | | |
| | Chaos Studio (if it shows up) | $0.10 per action-minute | | | |

### Results log (fills the script)

| Run | Storefront outages | Booking outage (start, end, duration) | Customer can book red (time, minutes after bookings stopped) | Ledger zone path | Lost bookings | Notes |
|---|---|---|---|---|---|---|
| Rehearsal | | | | | | |
| Recorded | | | | | | |

### Issue log (answers to 5.2 and anything else the docs didn't predict)

| # | What happened | What I did | Use in video? |
|---|---|---|---|
| Q1 | | | |
| Q2 | | | |
| Q3 | | | |
| Q4 | | | |
| Q5 | | | |
| Q6 | | | |
| Q7 | | | |
| Q8 | | | |
| Q9 | | | |
| Q10 | | | |
