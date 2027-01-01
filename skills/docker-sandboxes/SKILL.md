---
name: docker-sandboxes
description: Use when running a coding agent in a Docker Sandbox with the sbx CLI, testing its filesystem, secret, and network limits, or cleaning up sandboxes. Trigger on requests like "run Claude in a Docker sandbox", "test sbx isolation", or "allow a sandbox domain".
---

# Docker Sandboxes

Use these steps from the Docker guide to run an agent in an isolated microVM and check each boundary.

Source: https://docs.docker.com/learn/content/run-your-first-sandbox

## What it gives you

- Each sandbox is a microVM with its own filesystem and network path.
- The agent sees only the shared workspace folder from your host.
- Your real API key stays in the host keychain. The sandbox holds a placeholder.
- A host proxy enforces the network policy and adds the real key only on allowed domains.

## Steps

1. Install the `sbx` CLI and sign in.

```sh
sbx login
```

2. Store an Anthropic API key on the host. The prompt hides the value.

```sh
sbx secret set anthropic
sbx secret ls
```

Skip this step if you use a Claude subscription and sign in with `/login` inside the agent.

3. Start an agent on one project folder. Use a Git repository so you can review changes.

```sh
cd ~/my-app
sbx run sbx/claude:2.1.329 --name claude-my-app
```

On the first run, pick a network policy. This policy is global for your sandboxes. Choose `Balanced` for normal work. It denies by default and allows common development sites. Add per-sandbox rules with `sbx policy allow network --sandbox <name>`.

4. In a second terminal, list the sandbox and test what it can see.

```sh
sbx ls
sbx exec claude-my-app ls ~/Documents
sbx exec claude-my-app ls ..
sbx exec claude-my-app grep apiKeyHelper /home/agent/.claude/settings.json
```

The first command should fail. The second should show only your project folder. The third should show `echo proxy-managed`, not your real key.

5. Test the network policy.

```sh
sbx exec claude-my-app curl -sS https://example.com
sbx policy approval ls
sbx policy approval respond <approval-id> --option allow
sbx exec claude-my-app curl -sS https://example.com
```

The first request is blocked. Only you can approve it, and the rule applies to that one sandbox. To allow a site up front:

```sh
sbx policy allow network --sandbox claude-my-app example.com
```

6. Stop and remove the sandbox.

```sh
sbx stop claude-my-app
sbx rm claude-my-app
```

`sbx rm` deletes the microVM and all files inside it. It prompts before it deletes. Add `--rm` to `sbx run` for a throwaway sandbox.

## Safety rules

- Commit your work before you give the agent a large task.
- The sandbox does not protect your workspace from the agent. It is shared on purpose. Review changes with `git diff`.
- Approve only network requests you recognize.
- Share only the project folder. Do not add other host folders to the sandbox.
- Remove sandboxes when you finish, so data and cost do not build up.
