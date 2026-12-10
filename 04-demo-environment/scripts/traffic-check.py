#!/usr/bin/env python3
"""
Independent availability and data-loss check for the Ceilidh Tickets lab
(Python 3.8+, standard library only).

Every interval it does two things against the storefront:
  1. GET  /zone  -> is the storefront up, and which zone answered?
  2. POST /book  -> can a customer actually book a ticket?

It prints one line per tick, writes everything to a CSV file, and when you
press Ctrl+C it prints a summary:
  - storefront outages and booking outages (start, end, duration)
  - the zone the ledger and booking API answered from, before and after
  - DATA LOSS: if the ledger comes back with booking ids it already handed
    out, the confirmed bookings in between were lost in the failover. That's
    your measured recovery point, from the customer's side.

    python3 traffic-check.py http://<public-ip>
    python3 traffic-check.py http://<public-ip> --interval 1 --csv drill-run1.csv
    python3 traffic-check.py http://<public-ip> --no-book      # read-only

This is one client's view from one machine. It complements the drill's
health model view; it doesn't replace it.
"""
import argparse
import csv
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone

DIRECT = urllib.request.build_opener(urllib.request.ProxyHandler({}))
COLOURS = {"1": "\033[95m", "2": "\033[94m", "3": "\033[92m"}
RED, GREEN, RESET = "\033[91m", "\033[92m", "\033[0m"


def fields(text):
    return dict(part.split("=", 1) for part in text.split() if "=" in part)


def get_zone(base, timeout):
    """Storefront check. Returns (ok, fields_or_error)."""
    try:
        with DIRECT.open(base + "/zone", timeout=timeout) as response:
            return True, fields(response.read().decode("utf-8", "replace"))
    except (urllib.error.URLError, TimeoutError, ConnectionError, OSError) as exc:
        return False, {"error": type(exc).__name__}


def book(base, timeout):
    """Booking check. Returns (ok, fields_or_error)."""
    request = urllib.request.Request(base + "/book", data=b"{}", method="POST",
                                     headers={"Content-Type": "application/json"})
    try:
        with DIRECT.open(request, timeout=timeout) as response:
            return True, fields(response.read().decode("utf-8", "replace"))
    except urllib.error.HTTPError as exc:
        return False, fields(exc.read().decode("utf-8", "replace")) or {"error": "HTTP{}".format(exc.code)}
    except (urllib.error.URLError, TimeoutError, ConnectionError, OSError) as exc:
        return False, {"error": type(exc).__name__}


class Outages:
    """Tracks windows of consecutive failures for one check."""

    def __init__(self, name):
        self.name, self.windows, self.start, self.last_fail = name, [], None, None

    def record(self, ok, when):
        if not ok:
            self.start = self.start or when
            self.last_fail = when
        elif self.start is not None:
            self.windows.append((self.start, when))
            self.start = None

    def close(self, when):
        if self.start is not None:
            self.windows.append((self.start, when, "still down"))
            self.start = None

    def report(self):
        if not self.windows:
            return ["  {}: no failed checks".format(self.name)]
        lines = ["  {}: {} outage(s)".format(self.name, len(self.windows))]
        for window in self.windows:
            start, end = window[0], window[1]
            note = " ({})".format(window[2]) if len(window) > 2 else ""
            lines.append("    {} -> {}  {:.0f}s{}".format(start.strftime("%H:%M:%S"), end.strftime("%H:%M:%S"),
                                                         (end - start).total_seconds(), note))
        return lines


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("base_url", help="storefront base URL, for example http://203.0.113.10")
    parser.add_argument("--interval", type=float, default=1.0, help="seconds between ticks (default 1)")
    parser.add_argument("--timeout", type=float, default=3.0, help="request timeout in seconds (default 3)")
    parser.add_argument("--csv", default="traffic-{:%Y%m%d-%H%M%S}.csv".format(datetime.now()), help="CSV output file")
    parser.add_argument("--count", type=int, default=0, help="stop after N ticks (0 = until Ctrl+C)")
    parser.add_argument("--no-book", action="store_true", help="don't make bookings, only check the storefront")
    parser.add_argument("--no-colour", action="store_true", help="plain output")
    args = parser.parse_args()

    base = args.base_url.rstrip("/")
    if base.endswith("/zone"):
        base = base[: -len("/zone")]
    colour = sys.stdout.isatty() and not args.no_colour
    web, booking = Outages("Storefront"), Outages("Bookings")
    zones_seen = {"api": [], "ledger": []}
    highest_confirmed = 0
    losses = []
    ticks = 0

    def paint(text, code):
        return "{}{}{}".format(code, text, RESET) if colour and code else text

    with open(args.csv, "w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["utc_time", "web_ok", "web_zone", "booking_ok", "booking_id",
                         "api_zone", "ledger_zone", "detail"])
        print("Checking {} every {}s. Ctrl+C to stop. Logging to {}".format(base, args.interval, args.csv))
        try:
            while args.count == 0 or ticks < args.count:
                ticks += 1
                now = datetime.now(timezone.utc)
                web_ok, w = get_zone(base, args.timeout)
                web.record(web_ok, now)
                web_part = paint("web OK z{}".format(w.get("zone", "?")), COLOURS.get(w.get("zone"), "")) \
                    if web_ok else paint("web FAIL {}".format(w.get("error")), RED)

                b_ok, b, b_id = None, {}, ""
                if not args.no_book:
                    b_ok, b = book(base, args.timeout)
                    booking.record(b_ok, now)
                    if b_ok:
                        b_id = int(b.get("id", 0))
                        for key in ("api", "ledger"):
                            zone = b.get(key + "_zone")
                            if zone and (not zones_seen[key] or zones_seen[key][-1][1] != zone):
                                zones_seen[key].append((now, zone))
                        if highest_confirmed and b_id <= highest_confirmed:
                            # The ledger is handing out ids it already confirmed: those bookings were lost.
                            losses.append((now, highest_confirmed, b_id))
                            highest_confirmed = b_id
                        highest_confirmed = max(highest_confirmed, b_id)
                        book_part = paint("booking OK #{} api z{} ledger z{}".format(
                            b_id, b.get("api_zone"), b.get("ledger_zone")), GREEN)
                    else:
                        book_part = paint("booking DOWN {}".format(b.get("reason") or b.get("error")), RED)
                else:
                    book_part = "booking not checked"

                print("{}  {:<22} | {}".format(now.strftime("%H:%M:%S"), web_part, book_part), flush=True)
                writer.writerow([now.isoformat(timespec="milliseconds"), web_ok, w.get("zone", ""),
                                 "" if b_ok is None else b_ok, b_id, b.get("api_zone", ""),
                                 b.get("ledger_zone", ""), w.get("error", "") or b.get("reason", "") or b.get("error", "")])
                handle.flush()
                time.sleep(args.interval)
        except KeyboardInterrupt:
            pass

    end = datetime.now(timezone.utc)
    web.close(end)
    booking.close(end)
    print("\nSummary ({} ticks, CSV: {})".format(ticks, args.csv))
    for line in web.report() + ([] if args.no_book else booking.report()):
        print(line)
    if not args.no_book:
        for key in ("api", "ledger"):
            if zones_seen[key]:
                path = " -> ".join("zone {} ({})".format(z, t.strftime("%H:%M:%S")) for t, z in zones_seen[key])
                print("  {} answered from: {}".format("Booking API" if key == "api" else "Ledger", path))
        if losses:
            for when, before, after in losses:
                print("  DATA LOSS at {}: last confirmed booking was #{}, ledger came back issuing #{}. "
                      "{} confirmed booking(s) lost, and their ids get reused.".format(
                          when.strftime("%H:%M:%S"), before, after, before - after + 1))
        elif highest_confirmed:
            print("  No confirmed bookings lost (ids kept increasing). Highest confirmed: #{}".format(highest_confirmed))


if __name__ == "__main__":
    main()
