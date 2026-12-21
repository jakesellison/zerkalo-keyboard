"""Print seven days of aggregate Cloudflare data. No user or event records."""
import argparse
from collections import Counter
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import re
import sys
from urllib.request import Request, urlopen


def fetch():
    today = datetime.now(timezone.utc).date()
    start = (today - timedelta(days=6)).isoformat()
    end = today.isoformat()
    token = os.environ.get("CLOUDFLARE_ANALYTICS_TOKEN")
    zone = os.environ.get("CLOUDFLARE_ZONE_ID")
    if not token or not zone:
        raise SystemExit("Provide the Cloudflare zone ID and a read-only analytics token or use --stdin.")
    query = Path(__file__).with_suffix(".graphql").read_text()
    variables = dict(zone=zone, first=start, last=end, start=start+"T00:00:00Z", end=end+"T23:59:59Z")
    request = Request("https://api.cloudflare.com/client/v4/graphql",
                      data=json.dumps(dict(query=query, variables=variables)).encode(),
                      headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    with urlopen(request, timeout=30) as response:
        return json.load(response)


def report(response):
    if response.get("errors"):
        raise SystemExit("Cloudflare could not return the complete report.")
    zone, = response["data"]["viewer"]["zones"]
    if len(zone["files"]) >= 300:
        raise SystemExit("File report may be truncated. Query a shorter date range.")
    visits = {r["dimensions"]["date"]: r["sum"]["visits"] for r in zone["home"]}
    requests, versions = Counter(), Counter()
    for row in zone["files"]:
        item = row["dimensions"]
        match = re.fullmatch(r"/downloads/Zerkalo-(\d+\.\d+\.\d+)-arm64(?:-notarized)?\.zip",
                             item["clientRequestPath"])
        if match:
            requests[item["date"]] += row["count"]
            versions[match[1]] += row["count"]
    print("| UTC date | Unique IPs · domain | Homepage visits | ZIP requests |")
    print("| --- | ---: | ---: | ---: |")
    for row in zone["audience"]:
        day = row["dimensions"]["date"]
        print(f'| {day} | {row["uniq"]["uniques"]:,} | {visits.get(day, 0):,} | {requests[day]:,} |')
    print("\n**ZIP requests by release**\n")
    for version, count in versions.most_common():
        print(f"- {version} · {count:,}")
    if not versions:
        print("No successful ZIP requests.")
    print("\nToday is incomplete. Daily IP counts cover the entire domain and can include bots. "
          "Homepage visits count entries to the root page. "
          "ZIP requests are successful GETs (HTTP 200) and can include previews, retries and release checks. "
          "Redirects, HEAD and partial responses are excluded. These counts cannot establish completed installs.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stdin", action="store_true", help="Read the GraphQL response from standard input")
    report(json.load(sys.stdin) if parser.parse_args().stdin else fetch())
