# Filming plan: Thursday 10 December 2026

## Today's objective

Capture the working application, service group hierarchy, goal assignment and any available **before** posture. Allow 45-60 minutes. You do not need to finish the whole video today.

The lab is in **Sweden Central**, not UK South. Use Sweden Central in any narration; the current main script still mentions UK South.

**Do not enable Site Recovery, exclude resources, enrol in a usage plan, or run a drill today.** First preserve the unmodified posture and recommendations. Existing Azure resources still incur costs while you wait.

## 1. Prepare the recording (5 minutes)

- [ ] Enable Do Not Disturb and close unrelated browser tabs.
- [ ] Use a browser profile signed into only the lab tenant.
- [ ] Set browser zoom to about 125% and increase the terminal font size.
- [ ] Record a 10-second test, then play it back to check readability and audio.
- [ ] Save recordings locally, outside the Git repository.
- [ ] Avoid showing SSH keys, passwords or credentials. Mark footage containing subscription IDs, tenant IDs, email addresses or public IPs for blurring.

Record each numbered session as a separate clip. Leave the screen still for five seconds before and after each action. Silent screen recordings are fine; narration can be added later.

## 2. Working application: browser and terminal (10 minutes)

**Shots S01-S02. Suggested clip name: `01-working-application`.**

1. In the VS Code terminal, run:

   ```bash
   cd /workspaces/azure-resiliency-manager/04-demo-environment/scripts
   BASE_URL=$(jq -er '.trafficCheckBaseUrl.value | strings | select(length > 0)' ../deployment-outputs.json) && python3 traffic-check.py "$BASE_URL" --count 60
   ```

2. Open the storefront URL in your browser: use the same base URL shown after `Checking` in the terminal.
3. Record 20-30 seconds of the page refreshing. Capture **Bookings open**, the ticket count increasing and, if they appear, zones **1, 2 and 3**. Zone selection is not guaranteed to rotate in order.
4. Record 15-20 seconds of terminal output showing `web OK` and `booking OK`, with `api z1 ledger z1`. Use side-by-side windows if both remain readable; otherwise record them separately.
5. Let the command finish. Record the summary with no failed checks.

**Optional voiceover:** "The storefront serves customers across three zones in Sweden Central. But the booking API and ledger both live in zone one."

**Check before moving on:** the page is healthy, bookings succeed and footage shows more than one storefront zone. If checks fail, pause filming and investigate rather than presenting it as a healthy baseline.

## 3. Resiliency overview (5 minutes)

**Shots S03-S04. Suggested clip name: `02-resiliency-overview`.**

1. In Azure Portal, search for **Resiliency** and open it.
2. Record **Overview** with the navigation visible.
3. Open **Resource resiliency**, if available, and record its subscription-wide summary and resource list.
4. Hold each useful view for five seconds.

You have already created service groups. Present this as the subscription-wide view, not as footage taken before the groups existed.

## 4. Service group hierarchy and membership (10 minutes)

**Shots S05-S07. Suggested clip name: `03-service-groups`.**

Do not delete or recreate existing service groups just to film their creation. Capture the finished configuration instead.

1. Open **Service groups** and expand the hierarchy:
   - **Events business**
     - **Ceilidh Tickets**
   - **Shared platform**
2. Hold the expanded tree for five seconds.
3. Open **Ceilidh Tickets > Members**. Record:
   - `rg-tix-web`
   - `rg-tix-booking`
   - `rg-tix-data`
   - the individual resource `ng-tix-shared`
4. Open **Shared platform > Members**. Record `rg-tix-platform`.
5. If you still need to add the NAT gateway to Ceilidh Tickets, record that action:
   - Choose the option to add individual resources rather than resource groups.
   - Select the lab subscription and resource group `rg-tix-platform`.
   - Find the **NAT gateways** resource `ng-tix-shared`, select it and save.

If any group has not yet been created, follow [portal setup A2](../04-demo-environment/portal-setup.md#a2-build-the-hierarchy) while recording. On **Monitoring**, clear the **Yes** checkbox beside **Monitoring settings**. Do not create a workspace for this stage.

**Optional voiceover:** "The service group brings together the application resources and a shared dependency, even though they live in different resource groups."

## 5. Assign zonal goals (5-10 minutes)

**Shots S08-S09. Suggested clip name: `04-zonal-goals`.**

1. Open **Ceilidh Tickets > Resiliency > Goals and recommendations**.
2. If the goal is not yet assigned, click **Assign zonal goal** in the **Zonal resiliency insights** card.
3. Record the assignment pane. Confirm **Tier 1** if prompted and complete the assignment.
4. Repeat for **Events business**.
5. Open **Shared platform** and record whether its Tier 0 zonal goal is already assigned.
6. Leave **Assign monitoring goal** alone. Do not enrol in a usage plan.

If goals are already assigned, film their existing settings or status. Do not remove and reassign them for a shot. If the platform goal is missing, record that state rather than claiming the automatic assignment worked.

**Optional voiceover:** "A zonal goal sets the standard Azure assesses. It does not change the resources or make them resilient."

## 6. Capture the before state, if available (10 minutes)

**Shots S10-S12 and S14-S16. Suggested clip name: `05-before-posture`.**

1. Return to **Ceilidh Tickets > Goals and recommendations**.
2. Refresh. If enabled and needed, use **Rediscover resources** once.
3. If assessment results are available, record the summary and resource list. Look for:

   | Resource | What to capture |
   |---|---|
   | Storefront scale set, load balancer and public IP | Actual reported resiliency state |
   | `vm-tix-api` and `vm-tix-ledger` | Their state before Site Recovery |
   | `ng-tix-shared` | The single-zone shared dependency |
   | Storage accounts and SQL database | Actual reported gaps |

4. Open **Shared platform** and capture the NAT gateway's reported state.
5. Open **Events business** and capture any parent roll-up results.
6. If recommendations are available, open the booking VM, NAT gateway and SQL recommendations. Record the exact wording, impacted resources, remediation and any displayed cost indicator. Hold each view long enough to read.

**Do not exclude, dismiss or fix anything yet.** The expected states in the main guide are a checklist to verify, not results to assume.

### If results are still empty

- Record five seconds of the empty state and the **48-72 hours** recommendation-update notice.
- Confirm the zonal goals were assigned, then stop refreshing repeatedly.
- Defer posture and recommendation shots until results appear.
- Do not describe an empty list as proof that the app has no resiliency gaps.

## 7. Finish and preserve the baseline (5 minutes)

- [ ] Play back each clip and confirm the text is readable.
- [ ] Confirm the application clip shows successful bookings.
- [ ] Confirm hierarchy, membership and goal footage is saved.
- [ ] Back up the recordings and note which shots still need capturing.
- [ ] Leave the application configuration unchanged for the before/after comparison.
- [ ] Review the cost of leaving the lab deployed until the next session.

## What waits until the next filming session

1. Capture any missing before-posture and recommendation footage.
2. Record exclusions only after their original state is captured.
3. Enable Site Recovery and wait for healthy replication.
4. Record the after posture once it updates.
5. Confirm current pricing before enrolling in a usage plan.
6. Configure recovery and drill prerequisites, rehearse, restore the baseline, then record the final drill.

**Sunday 13 December is a provisional filming day, not a readiness guarantee.** Recommendations, replication and recovery readiness determine when the main drill can be recorded. Save the final downtime/data-loss narration until you have measured results.
