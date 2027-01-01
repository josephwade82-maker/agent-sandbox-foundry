# Agent Sandbox Foundry

Research and starting material for running AI agent code in safe sandboxes.

Sources:

- Option 2: [Run your first AI agent in a Docker Sandbox](https://docs.docker.com/learn/content/run-your-first-sandbox) (Docker docs, verified 2026-12-10 against `sbx` 0.56.0).
- Option 3: [Sandboxing AI Agents: Isolate the Code They Run](https://policyascode.dev/guides/sandboxing-ai-agents) (updated 2026-12-22).

## Layout

| Path | Use |
| --- | --- |
| `skills/docker-sandboxes/SKILL.md` | Steps for running a coding agent in a Docker Sandbox and testing its limits. |
| `skills/secure-agent-sandbox/SKILL.md` | Rules and commands for locked-down Docker execution, egress control, and Kubernetes with OPA. |
| `knowledge/docker-sandboxes.md` | Notes from the Docker Sandboxes tutorial. |
| `knowledge/agent-sandbox-security.md` | Notes from the sandbox security guide. |
| `datasets/sources.jsonl` | Source records with URLs and key points. |
| `datasets/controls.jsonl` | Risks, controls, and checks. |
| `datasets/qa.jsonl` | Question and answer pairs for study. |
| `datasets/evals.jsonl` | Simple checks for agent answers about sandbox rules. |
| `foundry/build.py` | Validates the inputs and writes `foundry/index.json`. |
| `foundry/check_links.py` | Checks that every source URL is reachable. |

## Build the knowledge index

Use Python 3 with only the standard library:

```sh
python3 foundry/build.py
```

The script checks the JSONL files, skill front matter, and knowledge files. It writes `foundry/index.json` with counts, sources, and SHA-256 hashes. It exits `1` on any error.

To check the source links:

```sh
python3 foundry/check_links.py
```

This script sends a request to each URL in `datasets/sources.jsonl`. It prints `OK` or `BROKEN` for each source. It exits `1` if any link fails.

## Limits

Nothing here was run on a real host. Docker Sandboxes needs the `sbx` CLI and a login. The security guide's tests need Linux with Docker Engine 28 or later, and the Kubernetes policy needs OPA and a cluster. Treat these files as learning material, not as a tested production stack.
