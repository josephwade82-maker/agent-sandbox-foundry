#!/usr/bin/env python3
"""Run evals in datasets/evals.jsonl against an agent command."""

import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TIMEOUT = 120
USAGE = "Usage: python3 foundry/run_evals.py [--timeout SECONDS] -- <agent command>"


def parse_args(argv):
    timeout = TIMEOUT
    agent = []
    index = 0
    while index < len(argv):
        arg = argv[index]
        if arg == "--timeout" and index + 1 < len(argv):
            try:
                timeout = int(argv[index + 1])
            except ValueError:
                sys.exit(f"FAIL: bad timeout value: {argv[index + 1]!r}")
            index += 2
        elif arg == "--":
            agent = argv[index + 1:]
            break
        else:
            sys.exit(USAGE)
    if not agent:
        sys.exit(USAGE)
    return timeout, agent


def check_row(row, answer):
    text = answer.lower()
    missing = [item for item in row["must_include"] if item.lower() not in text]
    found = [item for item in row["must_not_include"] if item.lower() in text]
    return missing, found


def main():
    timeout, agent = parse_args(sys.argv[1:])
    path = ROOT / "datasets" / "evals.jsonl"
    if not path.is_file():
        sys.exit("FAIL: missing dataset: evals.jsonl")
    failures = 0
    total = 0
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        try:
            row = json.loads(line)
            required = ("id", "prompt", "must_include", "must_not_include")
            for key in required:
                if key not in row:
                    raise KeyError(key)
        except (json.JSONDecodeError, KeyError, TypeError) as error:
            print(f"FAIL: evals.jsonl:{number}: bad row: {error}")
            failures += 1
            continue
        total += 1
        eval_id = row["id"]
        try:
            result = subprocess.run(
                agent,
                input=row["prompt"],
                text=True,
                capture_output=True,
                timeout=timeout,
            )
        except subprocess.TimeoutExpired:
            print(f"FAIL: {eval_id}: agent timed out after {timeout}s")
            failures += 1
            continue
        except OSError as error:
            sys.exit(f"FAIL: cannot run agent command: {error}")
        if result.returncode != 0:
            print(f"FAIL: {eval_id}: agent exited with code {result.returncode}")
            failures += 1
            continue
        missing, found = check_row(row, result.stdout)
        if missing or found:
            print(f"FAIL: {eval_id}")
            if missing:
                print(f"  missing: {missing}")
            if found:
                print(f"  must not include: {found}")
            failures += 1
        else:
            print(f"OK: {eval_id}")
    if failures:
        sys.exit(f"FAIL: {failures} of {total} eval(s) failed")
    print(f"OK: {total} eval(s) passed")


if __name__ == "__main__":
    main()
