# Health models demo: portal setup

The second demo on the Ceilidh Tickets lab. It builds an Azure Monitor health model from the same **Ceilidh Tickets** service group the IRM demo uses, gives it the app's shape, adds one signal from the customer's side, and breaks the app twice to see what it catches.

The lab deployment (`scripts/deploy.sh`) already created everything this demo needs in `rg-tix-monitoring`:

| Resource | What it's for |
|---|---|
| `log-tix-lab` | Log Analytics workspace behind Application Insights |
| `appi-tix-storefront` | Application Insights, holding the availability test and its Availability metric |
| `avail-tix-booking` | Standard availability test: `GET /zone` from five locations every 5 minutes. Passes only if the page contains `booking=ok` |
| `ag-tix-lab` | Action group that emails you when the model changes state |
| Rule `Allow-HTTP-From-AppInsights-Availability` on `nsg-tix-web` | Lets the test agents reach port 80 (service tag `ApplicationInsightsAvailability`) |

`/zone` always returns HTTP 200. It says `booking=ok` only when the storefront can reach the booking API **and** the API can reach the ledger; otherwise it says `booking=down reason=api-unreachable` or `reason=ledger-unreachable`. A status-code check would pass during an outage. The content match fails, which is the point of the demo.

The health model itself is built here, in the portal, because the designer is what the video shows. Allow about **90 minutes**, most of it waiting for discovery and the availability test.

Shot numbers (H06 and so on) and the Q and F numbers refer to the health models video plan and runbook. The fallbacks you're most likely to need are at the end of this page.

Check before you start:

- [ ] The lab is deployed and `python3 scripts/traffic-check.py <trafficCheckBaseUrl> --count 10` is all green.
- [ ] The **Ceilidh Tickets** service group exists, with `rg-tix-web`, `rg-tix-booking`, `rg-tix-data` and `ng-tix-shared` as members (`portal-setup.md`, stage A2).
- [ ] `rg-tix-monitoring` exists (`deployMonitoring = true`, the default), and `appi-tix-storefront` > **Availability** shows the test passing from all five locations.
- [ ] `scripts/break-fix.sh status` shows `booking=ok`.
- [ ] No IRM drill or failover is running. The booking VMs are in `rg-tix-booking`, not `rg-tix-failover`.

## 1. Create the model (record it: H06, H07)

1. Portal search: **Health models > Create** (it's also under Azure Monitor).
2. **Basics:**
   - Resource group: `rg-tix-monitoring`.
   - Name: `hm-ceilidh-tickets` (3 to 44 characters, starts with a letter, letters, numbers and hyphens).
   - Region: **the lab's region (`location` in `bicep/main.bicepparam`) if the list offers it.** Microsoft doesn't publish a region list. If it isn't there, pick the nearest one offered and note it; it's where the model resource lives, and the model doesn't copy your telemetry.
3. **Identity:** leave the **system-assigned** identity on.
4. **Review + create.** Microsoft says it typically takes under a minute.
5. Check: **Provisioning state: Succeeded**, then **Health > Designer** shows the root entity on its own.

## 2. Give the identity read access (H08)

```bash
./scripts/grant-healthmodel-access.sh
```

Reader on the six lab resource groups. Azure doesn't do this for you, and without it discovery returns nothing. Wait 5 minutes for the roles to apply.

## 3. Discover from the service group (H09, H10)

1. **Discovery > Add** (or **Add discovery** in the designer).
2. Type: **Service group**. Select **Ceilidh Tickets**.
3. Parent entity: leave it empty. A new generic entity is created for the rule. Rename it **Ceilidh Tickets (service group)** afterwards.
4. **Add recommended signals:** on. **Resource Health:** on (free). **Discover relationships:** on, and note what it does (runbook Q3).
5. Open the **Query** view for a couple of seconds on camera: this is the Resource Graph query the portal built from the service group.
6. Save, then wait at least one 5-minute cycle (two is safer).
7. **Entities** view: write down what appeared (runbook Q1). You want the load balancer, the five VMs, the scale set, the NAT gateway, the SQL database and the two storage accounts. Count the signals for the cost log (runbook Q7).

**If you got resource groups instead of resources (or nothing):** see fallback F1 in the runbook. The fix is to edit the rule's query so it returns the resources inside those groups.

## 4. Give it a shape (H11 to H13)

1. Select the root, then **Add entity > Generic** three times:
   - **Storefront**
   - **Bookings**
   - **Shared platform**
2. Add relationships (an entity can have several parents, so the discovered entities keep their link to the discovery branch):
   - Storefront → `lbe-tix-web` and the three storefront VMs
   - Bookings → `vm-tix-api` and `vm-tix-ledger`
   - Shared platform → `ng-tix-shared`
3. Impact (entity editor, **General** tab):

   | Entity | Impact | Effect |
   |---|---|---|
   | Each storefront VM | **Limited** | One VM unhealthy makes the Storefront degraded, not unhealthy |
   | Shared platform | **Limited** | A NAT gateway problem shows as degraded at the root |
   | Ceilidh Tickets (service group) | **Suppressed** | The inventory stays visible but doesn't decide the app's health |
   | Everything else | Standard (default) | |

   If the portal won't let you change the discovery entity's impact, note it (runbook Q2) and use fallback F2.
4. Leave every entity's dependencies setting on **Worst of**.
5. Select the root > **General > Health objective: 99.9%**. Degraded time doesn't count against it and Unhealthy time does, which the script mentions in Break one.
6. **Save changes.** Use **Arrange** to tidy the canvas before you record it.

## 5. Check the resource signals

Recommended signals vary by resource type and Microsoft doesn't publish the list, so check what you got and add or fix these. Remove recommended signals you don't need: each metric signal is $0.30 a month.

| Entity | Signal (metric) | Aggregation, time grain | Degraded | Unhealthy |
|---|---|---|---|---|
| `lbe-tix-web` | Health Probe Status (`DipAvailability`) | Average, 1 minute | below 100 | below 34 |
| `lbe-tix-web` | Data Path Availability (`VipAvailability`) | Average, 1 minute | below 100 | below 90 |
| Five VMs | VM Availability Metric (`VmAvailabilityMetric`) | Average, 1 minute | none | below 1 |
| `ng-tix-shared` | Datapath Availability (`DatapathAvailability`) | Average, 5 minutes | below 100 | below 90 |

Refresh interval: 1 minute (the default) for all of them. These thresholds are mine, chosen for the lab; Microsoft doesn't publish recommended values.

## 6. Add the customer's view (H14, H15)

1. Select **Bookings > Add entity > Azure resource**, pick `appi-tix-storefront`, display name **Customer can book**.
2. **Signals > Add > Azure resource metric:**
   - Namespace: `microsoft.insights/components`. Metric: **Availability** (`availabilityResults/availabilityPercentage`).
   - Aggregation: **Average**. Time grain: **5 minutes**. Refresh: **1 minute**.
   - Degraded: **less than 100**. Unhealthy: **less than 50**.
3. Remove any other recommended signals on this entity, so it's measuring one thing.
4. Save.

This is the only signal in the model that measures a booking. With five locations every five minutes, there's roughly one test a minute, so a 5-minute window holds about five results.

## 7. Alert on the root

1. Select the **root** entity > **Alerts**.
2. **Unhealthy:** on, severity **Sev1**, action group `ag-tix-lab`, description "Ceilidh Tickets customers can't book".
3. **Degraded:** on, severity **Sev3**, same action group. (Optional; it makes Break one send an email too.)
4. Save. Alerts fire once per state change and resolve themselves when the root is healthy again.

Don't add a separate alert on the availability test: you'd get two emails for one outage.

## 8. Settle

Wait until the root has been **Healthy** for 15 minutes. Then open **Graph**, **Timeline** and the root's **Entity details** once so you know where everything is before recording.

## Optional: one log signal

If you want to show a KQL signal (not in the script):

1. `./scripts/grant-healthmodel-access.sh --with-logs` (Monitoring Reader on `log-tix-lab`).
2. On **Customer can book**, add a **Log Analytics workspace** signal against `log-tix-lab`, refresh every 5 minutes ($1.50 a month):

   ```kusto
   AppAvailabilityResults
   | where TimeGenerated > ago(10m)
   | where Name == "Customer can book (Ceilidh Tickets)"
   | summarize SuccessPercent = 100.0 * countif(Success == true) / count()
   ```

   Check the column names in the Logs preview first. The query must return one number. Degraded below 100, Unhealthy below 50.

Remember the preview runs as you, and evaluation runs as the model's identity, so a role problem shows up as Unknown, not as an error in the preview.

## Using this model in the IRM demo

On the drill's **Monitoring** tab (`portal-setup.md`, C4), select `hm-ceilidh-tickets` instead of creating `hm-tix-zone-demo`. The model already has Reader on `rg-tix-failover`, so it can see the failed-over VMs.

Running both demos on one lab:

- **Record this demo with the app at home.** `break-fix.sh` targets `rg-tix-booking`, so it can't reach the booking VMs while they're failed over.
- **Never run `break-fix.sh` during a drill.** From the day Site Recovery protects the ledger, use only `status` and `restore`, and keep any `ledger-vm-stop` short: Site Recovery raises error 153007 if it can't make a recovery point for 60 minutes.
- **Expect alert emails during a drill.** The zone 1 drill takes bookings down until failover, so the root goes Unhealthy and `ag-tix-lab` emails you once per state change. Mute mail while recording.
- **Cleanup is one script.** `scripts/cleanup.sh` removes the model's role assignments and `rg-tix-monitoring` along with the rest of the lab.

## If something goes wrong

| # | Symptom | What to do |
|---|---|---|
| F1 | Discovery returns resource groups, or nothing | 1) Check the Reader roles (`scripts/grant-healthmodel-access.sh`) and wait 10 minutes. 2) Edit the rule's **Query** so it returns the resources in those groups, for example: `resources \| where resourceGroup in~ ('rg-tix-web','rg-tix-booking','rg-tix-data') or name =~ 'ng-tix-shared' \| where type in~ ('microsoft.compute/virtualmachines','microsoft.compute/virtualmachinescalesets','microsoft.network/loadbalancers','microsoft.network/natgateways','microsoft.sql/servers/databases','microsoft.storage/storageaccounts') \| where name != 'master' \| project id`. The query must return an `id` column |
| F2 | You can't set the discovery entity to Suppressed, or your relationships disappear | Set the discovery rule's parent to a generic entity you created yourself ("Inventory"), set that to Suppressed, and add the Storefront, Bookings and Shared platform relationships again. If relationships still vanish, add those resources as entities by hand (designer > Add entity > Azure resource) |
| F3 | The availability test fails from every location at baseline | Check `nsg-tix-web` has the rule `Allow-HTTP-From-AppInsights-Availability` (rerun `scripts/deploy.sh` if not), that `/zone` contains `booking=ok` from your laptop, and that the storefront's public IP hasn't changed. Config changes to a test can take 20 minutes to apply |
| F6 | The lab's region isn't offered for the model | Use the nearest region offered, and say so on camera or in the description |
| F7 | Recommended signals added lots of noise (CPU or disk going degraded) | Delete them or set Limited impact on those entities. Fewer signals also costs less: each metric signal is $0.30 a month at list price |
