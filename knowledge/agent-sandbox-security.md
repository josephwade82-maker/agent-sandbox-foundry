# Sandboxing AI Agents: source notes

Source: https://policyascode.dev/guides/sandboxing-ai-agents
Updated 2026-12-22. The container tests ran with Docker Engine 29.4.2, Python 3.15.3, gVisor release-20261222.0, and OPA 1.23.2. The Kubernetes 1.37.0 policy check was a server-side dry run in kind only. The pod and network policy did not run in a live cluster.

## Main idea

Run agent-written code in a fresh environment with no credentials, no host files, no network by default, a read-only root, and hard limits on time, memory, processes, and output. Throw the environment away after the job. Add gVisor or a VM for untrusted code or multiple tenants.

Keep the agent loop, model key, tool credentials, and controls outside the sandbox. Send code in and take text out.

## Container controls

- Read-only root.
- Small `/tmp` with `noexec`, `nosuid`, and `nodev`.
- Unprivileged user `65534:65534`.
- Drop all Linux capabilities.
- `no-new-privileges`.
- Process limit `64`.
- Memory and swap limit `256m`.
- CPU limit `1`.
- No Docker logs.
- `--pull=never`.
- `--network=none` by default.
- Code on stdin, not in a host mount.

## Output and timeout

- Read at most 100,000 bytes of output. Kill the client when the cap is hit.
- Use a timer that removes the container itself on timeout. Killing only `docker start` leaves the container running.
- A full output pipe can block `docker rm`. Kill the client first, then remove the container.
- Add a circuit breaker, such as 20 runs or 3 failures in a row.

## Network allowlist

For package installs, put the sandbox on an internal network and route traffic through a proxy with a short allowlist. Create the network with `com.docker.network.bridge.gateway_mode_ipv4=isolated`. On a plain internal network, sandboxes can still reach host services that listen on all addresses. Only the proxy gets a second network with internet access.

An allowed host can still receive uploaded data. Use a read-only mirror you control and keep file-sharing sites off the list.

## Test results

Thirteen tests passed on Docker and gVisor. Each removed protection made a test fail. Findings:

- Docker's default runtime refused the 64th process and the job continued. gVisor allowed ten extra processes, then ended the sandbox at about thirty.
- gVisor cannot use Docker's built-in DNS on custom networks, so the proxy needs a fixed address.
- A Kubernetes NetworkPolicy has no effect unless the cluster network plugin supports it. Test a blocked connection.
- A bug in the first runner version: endless output filled the pipe, and container removal waited forever. The fix kills the client first.

## Kubernetes policy

- Namespace label `pod-security.kubernetes.io/enforce: restricted`.
- Default-deny NetworkPolicy for ingress and egress.
- Pod needs `runtimeClassName: gvisor` or `kata`. A missing field must be denied by a separate rule.
- `automountServiceAccountToken: false` and `enableServiceLinks: false`.
- `activeDeadlineSeconds` greater than 0 and 600 or less.
- No `hostNetwork`, `hostPID`, or `hostIPC`.
- No `hostPath` or `secret` volumes.
- Pod `runAsUser` must not be 0 or less.
- No added capabilities, no `procMount: Unmasked`, and no host ports.
- Read-only root, non-root user, `RuntimeDefault` seccomp, no privilege escalation, drop all capabilities.
- CPU and memory requests and limits above zero. Zero strings such as `0` or `0Mi` do not pass.
- No secrets in `env` or `envFrom`.
- Check with `opa check --strict` and `opa test`. The project CI runs these two commands. It also runs `opa eval` on the example pod manifests in `examples/` and checks that the example NetworkPolicy lists both `Ingress` and `Egress`. Run `opa eval` by hand to print the deny set for any pod.

The project policy in `policies/kubernetes/agent-pods.rego` also checks container and initContainer overrides. It denies `runAsNonRoot: false`, `runAsUser` of 0 or less, and a `seccompProfile.type` that is not `RuntimeDefault`. It also denies host ports, added capabilities, any `procMount` other than `Default`, and a pod-level `runAsUser` of 0 or less.

## Limits of a sandbox

Harmful output, tool actions outside the sandbox, sensitive input data, host cloud metadata credentials, and bugs in the runtime or kernel remain risks. Use a host with no instance role, and on AWS keep the metadata response hop limit at 1.
