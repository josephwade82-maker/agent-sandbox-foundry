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
| `foundry/run_evals.py` | Runs the evals against an agent command and checks its answers. |
| `policies/kubernetes/agent-pods.rego` | OPA policy that denies agent pods without the required controls. |
| `policies/kubernetes/agent-pods_test.rego` | OPA unit tests for the agent pod policy. |
| `examples/good-pod.yaml` | Example agent pod that passes the policy. |
| `examples/bad-pod-*.yaml` | Example pods that the policy must deny. |
| `examples/network-policy-deny-all.yaml` | Example default-deny NetworkPolicy for the `agents` namespace. |

## Build the knowledge index

Use Python 3 with only the standard library:

```sh
python3 foundry/build.py
```

The script checks the JSONL files, skill front matter, and knowledge files. It checks field types and checks that each `source` value exists in `datasets/sources.jsonl`. It writes `foundry/index.json` with counts, sources, and SHA-256 hashes. It exits `1` on any error.

To check the source links:

```sh
python3 foundry/check_links.py
```

This script sends a request to each URL in `datasets/sources.jsonl`. It prints `OK` or `BROKEN` for each source. It exits `1` if any link fails.

To run the evals against an agent:

```sh
python3 foundry/run_evals.py -- <agent command>
```

The script sends each prompt from `datasets/evals.jsonl` to the agent command on standard input. It checks that the answer text includes each item in `must_include` and no item in `must_not_include`. The check ignores letter case. It prints `OK` or `FAIL` for each eval. It exits `1` if any eval fails. Use `--timeout SECONDS` to change the 120 second limit per eval. The timeout must be greater than zero.

## Test the Kubernetes pod policy

Use OPA 1.x:

```sh
opa check --strict policies/kubernetes
opa test policies/kubernetes
```

The policy expects a Kubernetes Pod object as input. It denies a pod when any of these conditions is true:

- `spec.runtimeClassName` is not `gvisor` or `kata`.
- `spec.automountServiceAccountToken` or `spec.enableServiceLinks` is not `false`.
- `spec.activeDeadlineSeconds` is missing, not a number, zero or less, or over 600.
- `spec.hostNetwork`, `spec.hostPID`, or `spec.hostIPC` is `true`.
- A volume uses `hostPath` or `secret`.
- `spec.securityContext.runAsNonRoot` is not `true`, `spec.securityContext.seccompProfile.type` is not `RuntimeDefault`, or `spec.securityContext.runAsUser` is 0 or less.
- A container or initContainer sets `runAsNonRoot` to `false`, sets `runAsUser` to 0 or less, or sets `seccompProfile.type` to a value other than `RuntimeDefault`.
- A container or initContainer sets `procMount` to a value other than `Default`, adds a capability, or sets a `hostPort` above 0.
- A container or initContainer does not set `readOnlyRootFilesystem: true` or `allowPrivilegeEscalation: false`, sets `privileged: true`, or does not drop all capabilities.
- A container or initContainer does not set CPU and memory requests and limits to values above zero. Numbers and resource strings such as `256Mi` pass. Zero strings such as `0` or `0Mi` fail.
- A container uses `secretKeyRef` in `env` or `secretRef` in `envFrom`.

The policy does not check the namespace or NetworkPolicy objects.

CI runs `foundry/build.py`, the index diff check, `foundry/check_links.py`, `opa check --strict`, `opa test`, and `opa eval` on each example pod manifest. The good pod must return no deny messages, and each bad pod must return at least one. CI also checks that `examples/network-policy-deny-all.yaml` parses as YAML and lists both `Ingress` and `Egress` in `spec.policyTypes`. The job has a 15 minute timeout, and `actions/checkout` is pinned to the `v7.0.1` commit SHA.

## Limits

Nothing here was run on a real host. Docker Sandboxes needs the `sbx` CLI and a login. The security guide's tests need Linux with Docker Engine 28 or later, and the Kubernetes policy needs OPA and a cluster. Treat these files as learning material, not as a tested production stack.
