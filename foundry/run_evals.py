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
            if timeout <= 0:
                sys.exit(f"FAIL: timeout must be greater than zero: {timeout}")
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


def load_source_ids():
    path = ROOT / "datasets" / "sources.jsonl"
    if not path.is_file():
        sys.exit("FAIL: missing dataset: sources.jsonl")
    ids = set()
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        try:
            row = json.loads(line)
        except json.JSONDecodeError as error:
            sys.exit(f"FAIL: sources.jsonl:{number}: bad JSON: {error}")
        if not isinstance(row, dict) or not isinstance(row.get("id"), str):
            sys.exit(f"FAIL: sources.jsonl:{number}: bad row")
        ids.add(row["id"])
    return ids


def valid_non_empty_string(value):
    return isinstance(value, str) and bool(value.strip())


def valid_string_list(value):
    return (isinstance(value, list) and bool(value)
            and all(valid_non_empty_string(item) for item in value))


def validate_row(row, source_ids):
    if not isinstance(row, dict):
        raise TypeError("line must be an object")
    for key in ("id", "source", "prompt"):
        if key not in row:
            raise KeyError(key)
        if not valid_non_empty_string(row[key]):
            raise TypeError(f"{key} must be a non-empty string")
    for key in ("must_include", "must_not_include"):
        if key not in row:
            raise KeyError(key)
        if not valid_string_list(row[key]):
            raise TypeError(f"{key} must be a non-empty list of strings")
    if row["source"] not in source_ids:
        raise ValueError(f"unknown source id {row['source']!r}")


def main():
    timeout, agent = parse_args(sys.argv[1:])
    path = ROOT / "datasets" / "evals.jsonl"
    if not path.is_file():
        sys.exit("FAIL: missing dataset: evals.jsonl")
    source_ids = load_source_ids()
    failures = 0
    total = 0
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        try:
            row = json.loads(line)
            validate_row(row, source_ids)
        except (json.JSONDecodeError, KeyError, TypeError, ValueError) as error:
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
