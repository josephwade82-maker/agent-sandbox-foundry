#!/usr/bin/env python3
"""Validate foundry inputs and build a small index."""

import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STRING = "string"
STRING_LIST = "string list"
SCHEMA = {
    "sources.jsonl": {
        "id": STRING, "title": STRING, "url": STRING,
        "topics": STRING_LIST, "key_points": STRING_LIST,
    },
    "controls.jsonl": {
        "id": STRING, "source": STRING, "risk": STRING,
        "control": STRING, "check": STRING,
    },
    "qa.jsonl": {
        "id": STRING, "source": STRING, "question": STRING, "answer": STRING,
    },
    "evals.jsonl": {
        "id": STRING, "source": STRING, "prompt": STRING,
        "must_include": STRING_LIST, "must_not_include": STRING_LIST,
    },
}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def valid_value(value, kind):
    if kind == STRING:
        return isinstance(value, str) and bool(value.strip())
    if not isinstance(value, list) or not value:
        return False
    return all(isinstance(item, str) and item.strip() for item in value)


def main():
    datasets = {}
    sources = []
    source_ids = set()
    for name, schema in SCHEMA.items():
        path = ROOT / "datasets" / name
        if not path.is_file():
            sys.exit(f"FAIL: missing dataset: {name}")
        rows, seen = [], set()
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            if not line.strip():
                continue
            try:
                row = json.loads(line)
            except json.JSONDecodeError as error:
                sys.exit(f"FAIL: {name}:{number}: bad JSON: {error}")
            if not isinstance(row, dict):
                sys.exit(f"FAIL: {name}:{number}: line must be an object")
            for key, kind in schema.items():
                if key not in row:
                    sys.exit(f"FAIL: {name}:{number}: missing {key}")
                if not valid_value(row[key], kind):
                    sys.exit(f"FAIL: {name}:{number}: {key} must be a non-empty {kind}")
            if "source" in row and row["source"] not in source_ids:
                sys.exit(f"FAIL: {name}:{number}: unknown source id {row['source']!r}")
            if row["id"] in seen:
                sys.exit(f"FAIL: {name}:{number}: duplicate id {row['id']}")
            seen.add(row["id"])
            rows.append(row)
        if not rows:
            sys.exit(f"FAIL: {name}: no rows")
        datasets[name] = {"rows": len(rows), "sha256": digest(path)}
        if name == "sources.jsonl":
            source_ids = set(seen)
            sources = [{"id": r["id"], "url": r["url"], "title": r["title"]} for r in rows]

    skills = []
    for path in sorted((ROOT / "skills").glob("*/SKILL.md")):
        text = path.read_text(encoding="utf-8")
        match = re.match(r"^---\n(.*?)\n---\n", text, re.S)
        if not match:
            sys.exit(f"FAIL: {path}: missing front matter")
        fields = {}
        for line in match.group(1).splitlines():
            if ":" in line:
                key, value = line.split(":", 1)
                fields[key.strip()] = value.strip()
        if fields.get("name") != path.parent.name or not fields.get("description"):
            sys.exit(f"FAIL: {path}: bad name or description")
        skills.append({"name": fields["name"], "path": str(path.relative_to(ROOT)),
                       "sha256": digest(path)})
    if not skills:
        sys.exit("FAIL: no skills found")

    notes = []
    for path in sorted((ROOT / "knowledge").glob("*.md")):
        if len(path.read_text(encoding="utf-8").strip()) < 100:
            sys.exit(f"FAIL: {path}: note is too short")
        notes.append({"path": str(path.relative_to(ROOT)),
                      "sha256": digest(path)})
    if not notes:
        sys.exit("FAIL: no knowledge notes found")

    index = {"project": "agent-sandbox-foundry", "sources": sources,
             "skills": skills, "knowledge": notes, "datasets": datasets}
    out = ROOT / "foundry" / "index.json"
    out.write_text(json.dumps(index, indent=2) + "\n", encoding="utf-8")
    print(f"OK: built {out.relative_to(ROOT)}")
    print(f"OK: {len(sources)} sources, {len(skills)} skills, {len(notes)} notes")
    for name, info in datasets.items():
        print(f"OK: {name}: {info['rows']} rows")


if __name__ == "__main__":
    main()
