#!/usr/bin/env python3
"""
Pull current pay-as-you-go list prices for the IRM lab from the public Azure
Retail Prices API (no sign-in needed), in GBP for UK South by default.

    python3 get-lab-prices.py
    python3 get-lab-prices.py --currency USD --region uksouth

Prints a table you can paste into the cost section, plus any meters it can
find for Infrastructure Resiliency Manager and Chaos Studio. List prices only:
no EA/MCA discounts, credits or VAT. Standard library only.
"""
import argparse
import json
import urllib.parse
import urllib.request

API = "https://prices.azure.com/api/retail/prices"


def query(currency, odata_filter, max_pages=10):
    params = {"currencyCode": f"'{currency}'", "$filter": odata_filter}
    url = API + "?" + urllib.parse.urlencode(params, quote_via=urllib.parse.quote)
    items, pages = [], 0
    while url and pages < max_pages:
        with urllib.request.urlopen(url, timeout=30) as response:
            data = json.load(response)
        items.extend(data.get("Items", []))
        url, pages = data.get("NextPageLink"), pages + 1
    return [i for i in items if i.get("type", "Consumption") == "Consumption"]


def show(title, items, keep=lambda i: True):
    rows = [i for i in items if keep(i)]
    print(f"\n## {title}")
    if not rows:
        print("   (no matching meters found)")
        return
    for i in rows:
        print(f"   {i['retailPrice']:>10.4f} {i['currencyCode']}  per {i['unitOfMeasure']:<12} "
              f"{i.get('productName', '')} | {i.get('skuName', '')} | {i.get('meterName', '')}")


def linux_payg(i):
    product, sku = i.get("productName", ""), i.get("skuName", "")
    return "Windows" not in product and "Spot" not in sku and "Low Priority" not in sku


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--currency", default="GBP")
    parser.add_argument("--region", default="uksouth")
    parser.add_argument("--web-size", default="Standard_B2ats_v2")
    parser.add_argument("--booking-size", default="Standard_B2als_v2")
    a = parser.parse_args()
    r, c = a.region, a.currency

    for size in (a.web_size, a.booking_size):
        show(f"VM {size} (Linux, pay as you go)",
             query(c, f"serviceName eq 'Virtual Machines' and armRegionName eq '{r}' and armSkuName eq '{size}'"),
             linux_payg)

    for sku in ("E4 LRS", "E4 ZRS"):
        show(f"Managed disk {sku}",
             query(c, f"serviceName eq 'Storage' and armRegionName eq '{r}' and skuName eq '{sku}'"),
             lambda i: "Disk" in i.get("meterName", ""))

    show("Load Balancer (Standard)",
         query(c, f"serviceName eq 'Load Balancer' and armRegionName eq '{r}'"),
         lambda i: "Standard" in i.get("skuName", "") or "Standard" in i.get("meterName", ""))

    show("Public IP (Standard static IPv4)",
         query(c, f"serviceName eq 'Virtual Network' and armRegionName eq '{r}' and productName eq 'IP Addresses'"),
         lambda i: "Standard" in i.get("meterName", "") and "IPv4" in i.get("meterName", ""))

    show("Blob storage GPv2 hot, LRS vs ZRS (data stored)",
         query(c, f"serviceName eq 'Storage' and armRegionName eq '{r}' and productName eq 'General Block Blob v2'"),
         lambda i: i.get("skuName") in ("Hot LRS", "Hot ZRS") and "Data Stored" in i.get("meterName", ""))

    show("NAT gateway (Standard and StandardV2 are the same price)",
         query(c, f"serviceName eq 'NAT Gateway' and armRegionName eq '{r}'"))

    show("Private DNS (zones and queries)",
         query(c, f"serviceName eq 'Azure DNS' and armRegionName eq 'Zone 1'")
         + query(c, f"serviceName eq 'Azure DNS'"),
         lambda i: "Private" in i.get("meterName", "") or "Private" in i.get("productName", ""))

    show("Azure SQL Database (Basic and S0 DTU)",
         query(c, f"serviceName eq 'SQL Database' and armRegionName eq '{r}' and productName eq 'SQL Database Single Basic'")
         + query(c, f"serviceName eq 'SQL Database' and armRegionName eq '{r}' and productName eq 'SQL Database Single Standard' and skuName eq 'S0'"))

    show("Azure Site Recovery",
         query(c, f"serviceName eq 'Azure Site Recovery' and armRegionName eq '{r}'"))

    show("Azure Automation",
         query(c, f"serviceName eq 'Automation' and armRegionName eq '{r}'"),
         lambda i: "Job" in i.get("meterName", "") or "Runtime" in i.get("meterName", ""))

    # Service names for the newer services aren't documented; try likely ones.
    for name in ("Azure Chaos Studio", "Chaos Studio"):
        show(f"Chaos Studio (serviceName '{name}')", query(c, f"serviceName eq '{name}'"))
    for name in ("Infrastructure Resiliency Manager", "Azure Infrastructure Resiliency Manager",
                 "Azure Resilience Management", "Resiliency", "Azure Resiliency"):
        show(f"IRM usage plan (serviceName '{name}')", query(c, f"serviceName eq '{name}'"))

    print("\nIf the IRM sections are empty, check the rate on the Infrastructure Resiliency Manager"
          " pricing page, or look for the usage plan meter in Cost Management after one day.")


if __name__ == "__main__":
    main()
