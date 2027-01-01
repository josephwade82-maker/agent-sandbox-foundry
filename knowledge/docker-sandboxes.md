# Docker Sandboxes: source notes

Source: https://docs.docker.com/learn/content/run-your-first-sandbox
Published 2026-08-31. Last verified 2026-12-10 against `sbx` 0.56.0 and `sbx/claude` 2.1.329.

## Main idea

A Docker Sandbox runs an AI coding agent in an isolated microVM. The agent works on a shared project folder. It cannot see the rest of the host. It reaches the network only through a proxy that enforces policy. It holds a placeholder key, not your real key.

## Key steps

1. Store the model key on the host with `sbx secret set anthropic`.
2. Start the agent with `sbx run sbx/claude:2.1.329 --name claude-my-app`.
3. Pick a network policy on first run. This policy applies to all sandboxes, current and future. `Balanced` denies by default and allows common development sites. A kit can add per-sandbox rules.
4. Inspect from the host with `sbx ls` and `sbx exec`.
5. Check isolation: other host folders are absent; the key is `echo proxy-managed`; `example.com` is blocked until you approve it.
6. Stop with `sbx stop`, and delete with `sbx rm`.

## Useful commands

```sh
sbx secret ls
sbx policy allow network --sandbox claude-my-app example.com
sbx policy approval ls
sbx policy approval respond <approval-id> --option allow
```

## Risks and limits

- The workspace is shared, not copied. The agent can change or delete files in it. Commit first and review `git diff`.
- Removing a sandbox deletes the microVM and its contents. Your project stays on the host.
- Stored secrets stay in the host keychain for other sandboxes.
- A network approval applies to one destination, one port, and one sandbox. Another sandbox asks again.
- `--rm` on `sbx run` removes a throwaway sandbox when the agent exits.
