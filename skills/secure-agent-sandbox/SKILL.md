---
name: secure-agent-sandbox
description: Use when designing, building, or reviewing a sandbox for AI agent code, including locked-down Docker runs, no-network defaults, egress allowlists, escape tests, and Kubernetes pod policy. Trigger on requests like "sandbox agent code", "harden container for AI code", "test sandbox escape", or "write OPA policy for agent pods".
---

# Secure Agent Sandbox

Use these rules from the security guide to contain code written by an AI agent.

Source: https://policyascode.dev/guides/sandboxing-ai-agents

## Core rule

Keep the agent loop, model API key, and tool credentials outside the sandbox. Send code in and take text out. Keep the controls outside too.

## Isolation levels

| Level | Boundary | Use when |
| --- | --- | --- |
| Hardened container | Namespaces, dropped capabilities, seccomp; shares the host kernel | Your own team's agents on a dedicated host |
| gVisor | User-space kernel handles system calls | Untrusted input or several customers |
| VM such as Firecracker or Kata | Separate guest kernel with hardware virtualization | Code from strangers or a full Linux kernel is needed |

Neither gVisor nor a VM removes the need for limits, no secrets, and network control.

## Locked-down Docker run

Default options for each job:

```text
--read-only
--tmpfs=/tmp:rw,noexec,nosuid,nodev,size=64m
--user=65534:65534
--cap-drop=ALL
--security-opt=no-new-privileges
--pids-limit=64
--memory=256m
--memory-swap=256m
--cpus=1
--log-driver=none
--pull=never
--network=none
```

- Pass the code on stdin. Do not mount host files. Never mount `/var/run/docker.sock` or use `--privileged`.
- Put the image tag on a digest in production. Load the image before the run because `--pull=never` blocks downloads.
- Stop at a fixed output limit, such as 100,000 bytes. When the cap is hit, kill the Docker client first, then remove the container. A full pipe can block removal.
- On timeout, remove the container itself, not only the Docker command.
- Set a circuit breaker: for example, stop after 20 runs or 3 failures in a row.
- Treat output as untrusted text. Never `eval` it in your app.

## Egress allowlist

When a job needs packages, use a proxy that allows a short list of hosts. Put it on an internal Docker network with `gateway_mode_ipv4=isolated`. That setting stops the sandbox from reaching services on the host that listen on all addresses. Give only the proxy a second network with internet access.

```sh
docker network create --internal --subnet 172.30.99.0/24 \
  --opt com.docker.network.bridge.gateway_mode_ipv4=isolated agent-net
```

An allowed host can still receive data through uploads. Prefer a read-only package mirror you control.

## Escape tests

Test each control with hostile code on a spare Linux host or CI runner:

- Ordinary Python code returns the expected result.
- Direct internet access fails with `--network=none`.
- The root filesystem is read-only, and `/tmp` cannot execute files.
- A host environment secret and `/var/run/docker.sock` are absent.
- A fork bomb hits the process limit.
- A large allocation hits the memory limit.
- An endless loop is removed at the timeout, with no container left.
- Endless output stops at the output cap.
- A circuit breaker opens after repeated failures.
- An unlisted host gets `403` through the proxy.
- Ignoring the proxy does not permit direct connections or DNS.
- Only the isolated network hides host services.
- The network has no route to the internet without the proxy.

## Kubernetes

- Give agent jobs their own namespace.
- Enforce the `restricted` Pod Security level.
- Apply a default-deny `NetworkPolicy` for ingress and egress.
- Set `runtimeClassName: gvisor` or `kata`.
- Set `automountServiceAccountToken: false` and `enableServiceLinks: false`.
- Set `activeDeadlineSeconds` to a number above 0 and 600 or less.
- Do not set `hostNetwork: true`, `hostPID: true`, or `hostIPC: true`.
- Do not mount `hostPath` or `secret` volumes.
- Set `securityContext.runAsNonRoot: true` and `securityContext.seccompProfile.type: RuntimeDefault`. Do not set the pod `runAsUser` to 0 or less.
- In every container and initContainer, set `readOnlyRootFilesystem: true` and `allowPrivilegeEscalation: false`, do not set `privileged: true`, and drop all capabilities.
- In every container and initContainer, do not add capabilities, do not set `procMount: Unmasked`, and do not set a `hostPort` above 0.
- In every container and initContainer, set CPU and memory requests and limits above zero. Zero values, including strings such as `0` or `0Mi`, fail.
- Do not override the pod settings in a container with `runAsNonRoot: false`, `runAsUser` of 0 or less, or a `seccompProfile.type` that is not `RuntimeDefault`.
- Do not pass secrets through `env` or `envFrom`.

Use OPA Rego to deny pods that break these rules. Run `opa check --strict` and `opa test` in CI. CI also runs `opa eval` on the example pod manifests in `examples/` and checks that the example NetworkPolicy lists both `Ingress` and `Egress`. Run `opa eval` by hand to print the deny list for any pod. Confirm your cluster enforces NetworkPolicy by testing a connection that must fail. A policy has no effect if the network plugin ignores it.

## What sandboxes do not solve

- Harmful output that returns to the agent.
- Tool actions outside the sandbox, such as deploy tools.
- Data you send in. Send only the needed columns.
- Cloud metadata credentials on the host. Use a host with no instance role, and on AWS keep the metadata response hop limit at 1.
- Bugs in Docker, the runtime, or the kernel. Patch and rebuild on a schedule.
