#!/usr/bin/env python3
"""Check that every source URL is reachable. Report broken links."""

import json
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TIMEOUT = 15
HEADERS = {"User-Agent": "agent-sandbox-foundry-link-check/1.0", "Accept": "*/*"}


def fetch(url, method, headers=None):
    request = urllib.request.Request(url, method=method, headers=dict(HEADERS, **(headers or {})))
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
            return response.status, None
    except urllib.error.HTTPError as error:
        return error.code, str(error)
    except (urllib.error.URLError, OSError) as error:
        return None, str(error)


def check(url):
    status, error = fetch(url, "HEAD")
    if status == 405 or status == 403 or status == 501:
        status, error = fetch(url, "GET", {"Range": "bytes=0-0"})
    if status is not None and 200 <= status < 400:
        return True, f"{status}"
    if status is None:
        return False, error
    return False, f"HTTP {status}"


def main():
    path = ROOT / "datasets" / "sources.jsonl"
    if not path.is_file():
        sys.exit("FAIL: missing dataset: sources.jsonl")
    broken = 0
    total = 0
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        try:
            row = json.loads(line)
            url = row["url"]
            source_id = row["id"]
        except (json.JSONDecodeError, KeyError, TypeError) as error:
            print(f"FAIL: sources.jsonl:{number}: bad row: {error}")
            broken += 1
            continue
        if not isinstance(url, str) or not url.startswith(("http://", "https://")):
            print(f"FAIL: {source_id}: invalid URL: {url!r}")
            broken += 1
            continue
        total += 1
        ok, detail = check(url)
        if ok:
            print(f"OK: {source_id}: {url} ({detail})")
        else:
            print(f"BROKEN: {source_id}: {url} ({detail})")
            broken += 1
    if broken:
        sys.exit(f"FAIL: {broken} broken link(s)")
    print(f"OK: {total} source URLs reachable")


if __name__ == "__main__":
    main()
