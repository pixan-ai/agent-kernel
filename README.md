# agent-kernel

[![CI](https://github.com/pixan-ai/agent-kernel/actions/workflows/ci.yml/badge.svg)](https://github.com/pixan-ai/agent-kernel/actions/workflows/ci.yml)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![OpenSSF Best Practices](https://www.bestpractices.dev/projects/16964/badge)](https://www.bestpractices.dev/projects/16964)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/pixan-ai/agent-kernel/badge)](https://scorecard.dev/viewer/?uri=github.com/pixan-ai/agent-kernel)

A **Claude Code-based 24/7 personal agent in 247 lines of Bash**: Telegram, one container, only official components (the Claude Code harness, the official Telegram channel plugin and a managed policy file), and no custom agent code. Memory, scheduled jobs, groups and fellow agents.

> **Status: 1.2.** In daily use on Railway since November 2026. It has not had an independent security audit: what it protects and what it does not is in the [threat model](docs/THREAT-MODEL.md), and the evidence behind each claim in [docs/FINDINGS.md](docs/FINDINGS.md). What earlier fleets and this project taught us: [docs/LEARNINGS.md](docs/LEARNINGS.md).

## Why this exists

Claude Code can receive messages from Telegram through [Channels](https://code.claude.com/docs/en/channels), but only inside a **live interactive session**. The usual answers are tmux plus a supervisor, or a custom agent built on the SDK. This repo shows a smaller path:

```
Telegram ──► official plugin (MCP channel) ──► claude (interactive, in a `script` pty) ──► reply tool ──► Telegram
                                                   ▲
                       managed policy (root-owned, highest precedence) + hooks (notices, alerts)
```

- The `script` command provides the pty. No tmux.
- No supervisor process: if `claude` exits, the container exits and the host restarts it. `watchdog.sh` covers what that cannot see: a Telegram channel that died while Claude kept running, a turn still not ended ten minutes after a message came in, and a plan limit running out (a private message left without a reply is `unsent.sh`'s job).
- Behavior is controlled with `.md` files (`CLAUDE.md`) and one managed settings file.

New here? Follow [docs/GETTING-STARTED.md](docs/GETTING-STARTED.md): from nothing to an agent that answers, step by step. Or let your own AI assistant walk you through it: [docs/SETUP-WITH-AI.md](docs/SETUP-WITH-AI.md) has a prompt to paste into Claude or Grok (not yet tested with a newcomer: the guide is the tried path). Something wrong: [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md). What it is and every feature, in plain words: [docs/PRODUCT.md](docs/PRODUCT.md). How every script and policy file works: [docs/CODE.md](docs/CODE.md).

## Quick start (Docker)

1. Create a bot with [@BotFather](https://t.me/BotFather) and get your numeric Telegram user id.
2. Get a credential: run `claude setup-token` on your machine to use your Claude subscription, or create an [Anthropic API key](https://console.anthropic.com/) (Channels need claude.ai or Console API-key auth).
3. Configure and run:

```bash
cp .env.example .env   # then fill in one credential and the two Telegram values
```

```bash
docker compose up -d --build
```

4. Message your bot. The first build takes several minutes. `/start` shows pairing instructions from the official plugin: ignore them, the owner needs no pairing.

Use a **new bot token**. Two processes polling the same bot conflict (HTTP 409).

## Deploy on Railway

One click: [the pixan-agent template](https://railway.com/deploy/pixan-agent). By hand: [docs/DEPLOY-RAILWAY.md](docs/DEPLOY-RAILWAY.md). The Dockerfile deploys as is; you add one volume at `/data` and three variables (a Claude credential, `TELEGRAM_BOT_TOKEN`, `OWNER_TELEGRAM_ID`).

## Deploy on your own Linux server

Any amd64 Linux server with Docker, with no incoming port: [docs/DEPLOY-LINUX.md](docs/DEPLOY-LINUX.md) (install, updates, backups, and what is not tested yet).

## Configuration

| Variable | Required | Purpose |
|---|---|---|
| `CLAUDE_KEY` | yes | Your Claude key, either kind: its start says which. A Claude subscription (Pro/Max) token from `claude setup-token` (`sk-ant-oat01-…`), for a personal agent, or a Console API key (`sk-ant-api03-…`), billed per use, for an agent that serves groups or clients ([which credential](https://code.claude.com/docs/en/legal-and-compliance)). To switch, replace it and redeploy |
| `CLAUDE_CODE_OAUTH_TOKEN` | instead of `CLAUDE_KEY` | Claude subscription (Pro/Max) token from `claude setup-token`; for a personal agent ([which credential](https://code.claude.com/docs/en/legal-and-compliance)) |
| `ANTHROPIC_API_KEY` | instead of `CLAUDE_KEY` | Console API key, billed per use; for an agent that serves groups or clients. Takes precedence if both are set |
| `TELEGRAM_BOT_TOKEN` | yes | Bot token, read by the official plugin |
| `OWNER_TELEGRAM_ID` | yes | The only user who can talk to the bot in private (allowlist), and who gets every notice. In groups the bot hears every member |
| `TELEGRAM_GROUP_IDS` | no | Telegram groups the bot may take part in (see [docs/GROUPS.md](docs/GROUPS.md)). In a listed group it reads and answers every member, people and bots. Unset = private chat with the owner only |
| `IDLE_SLEEP_MINUTES` | no | Sleep after this many idle minutes and wake on the next message, so an idle agent stops costing (see [docs/SLEEP.md](docs/SLEEP.md)). Unset = always on; the Railway template sets 3 |
| `RCLONE_CONF` | no | Storage credentials for the nightly encrypted backup (see [docs/BACKUP.md](docs/BACKUP.md), which lists the other backup variables) |
| `BACKUP_AGE_KEY` | no | Only to restore: the private key, on a new empty volume. Remove it afterwards |
| `PEER_PUBLIC_KEYS` | no | Public SSH keys of fellow agents allowed to read this agent's screen and conversation and to add or drop its groups and super-users (see [docs/PEERS.md](docs/PEERS.md)). Unset = no SSH server |
| `PEER_SSH_KEY` | no | Private SSH key this agent uses to look at fellow agents |
| `SCREEN_MIRROR` | no | Seconds between copies of the readable screen to the service log (e.g. `30`). Unset = off. The screen contains your conversation: enable only to debug |
| `CLAUDE_FLAGS` | no | Extra `claude` flags. Empty = default interactive mode (auto mode). The advisor is on for every agent through the policy |
| `ANTHROPIC_MODEL` | no | Pin the model. Unpinned, the model can differ between sessions |
| `CLAUDE_CODE_VERSION` | no | Go back to a previous Claude Code, 2.1.319 or later (then redeploy). Unset = Claude Code's stable channel, updated by tested pull requests ([updates](docs/GETTING-STARTED.md#updates-and-how-to-go-back)) |
| `TZ` | no | Container time zone |

The policy lives in [`policy/managed-settings.json`](policy/managed-settings.json). Edit it, rebuild, and it is loaded as a root-owned managed setting that the agent cannot change.

## Security model

Defense in depth, each layer using an official mechanism:

1. **Sender allowlist**: in private the plugin only accepts the configured Telegram user. In a group the owner enabled, every member is heard; there the owner-only rule is an instruction to the agent, applied by its judgment, and every change it makes to its tools or settings is told to the owner.
2. **Managed policy**: root-owned file; `deny` rules, enforced on Claude's file tools only, for credentials and for writes to the config, plugin and policy paths (a shell command can still write them, see below).
3. **Permission classifier (auto mode)**: reviews every action that is not explicitly allowed.
4. **Never waits for a person**: `permissions.denyInsteadOfPrompting` denies any call that would need an approval prompt; the agent is told and carries on. Nothing is ever allowed by it.
5. **Hooks**: every change to the agent's tools, and any change to its settings or the bot's files that did not go through its settings command, told to the owner; credential failures alerted on Telegram; the agent's memory and recent deliveries given to every session; a private message from the owner never left with its answer only in the terminal.
6. **Container**: Claude and all it runs are a non-root user (uid 1001); the entrypoint is root only to hand over `/data`, trusting nothing the agent can write. One volume, no secrets baked into the image.

Known limits (read before trusting it):

- `deny` rules are enforced for Claude's file tools. For the shell it depends on how a command is written: Claude Code recognises some commands (`cat`, redirections) but not a script or `grep -r` that opens a file itself. Treat the shell as unconstrained. A hard floor needs OS-level controls (file permissions, sandbox).
- **Security level on Railway: soft floor only.** There is no hard isolation for the shell: it blocks the user namespaces that the env scrub and the sandbox need, so a shell command can read the tokens. Only the `deny` rules and the auto mode `hard_deny` rule stand in the way (soft layers). A host that allows namespaces is needed for a hard floor: see [Hardening by host](docs/THREAT-MODEL.md#hardening-by-host).
- There is **no egress control** by default. An allowed shell can reach any host. A network allowlist is not included yet.
- Alerts are reactive: a credential failure is reported when a turn fails, and the watchdog checks every five minutes.

The full picture is in the [threat model](docs/THREAT-MODEL.md). Report vulnerabilities as described in [SECURITY.md](SECURITY.md). For what is published versus what runs an agent, see [Images](docs/PRODUCT-IMAGE.md).

## Documentation

| For | Read |
|---|---|
| Installing and using one agent | [docs/GETTING-STARTED.md](docs/GETTING-STARTED.md), or [docs/SETUP-WITH-AI.md](docs/SETUP-WITH-AI.md) with your own AI assistant (not yet tested with a newcomer) |
| Something is wrong | [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) |
| Several agents for a team or a company, with a supervisor | [docs/FLEET.md](docs/FLEET.md) |
| Common questions | [docs/FAQ.md](docs/FAQ.md) |
| What the product is, every feature | [docs/PRODUCT.md](docs/PRODUCT.md) |
| How the code works | [docs/CODE.md](docs/CODE.md), [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| What is protected and what is not | [docs/THREAT-MODEL.md](docs/THREAT-MODEL.md), [SECURITY.md](SECURITY.md) |
| Where your data lives | [docs/PRIVACY.md](docs/PRIVACY.md) |
| What is planned | [docs/ROADMAP.md](docs/ROADMAP.md) |
| Why things are the way they are | [docs/decisions/README.md](docs/decisions/README.md), [docs/LEARNINGS.md](docs/LEARNINGS.md) |
| Getting help, and how to behave here | [SUPPORT.md](SUPPORT.md), [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) |

## Repository layout

```
Dockerfile                    image (starts as root only to hand /data to uid 1001): `base` (no Anthropic software, the only publishable target) and `agent` (+ Claude Code and the official Telegram plugin)
compose.yml                   local run, one volume at /data
bin/start.sh                  entrypoint: seed config, allowlist, pre-accept, run claude in a pty
bin/screen.sh                 readable view of the Claude screen log
bin/job.sh                    runs one scheduled prompt and delivers the answer (see docs/CRON.md)
bin/config.sh                 settings the agent changes itself when the owner asks (see docs/SETTINGS.md)
bin/peer.sh                   what fellow agents may do over SSH: look, and set groups and super-users (see docs/PEERS.md)
bin/dream.sh                  the daily dream: consolidate memory, then a clean conversation (see docs/MEMORY.md)
bin/doorbell.sh               the opt-in sleep: wait for Telegram to announce a message (see docs/SLEEP.md)
bin/doorbell.js               the listener Telegram calls while the agent sleeps
bin/backup.sh                 nightly encrypted backup, and restore onto an empty volume (see docs/BACKUP.md)
bin/watchdog.sh               tells the owner about a turn not ended ten minutes after a message and a plan limit past 80%, and restarts when the Telegram plugin is gone
bin/notify.sh                 one Telegram message to the owner
bin/unsent.sh                 the owner's private message always gets an answer on Telegram, also when Claude wrote it only in its terminal
bin/installs.sh               records what the agent installs and tells the owner; reinstalls it at start (see docs/GETTING-STARTED.md)
bin/system.cron               the image's own scheduled jobs (daily recycle, watchdog, nightly backup)
policy/managed-settings.json  the managed policy and hooks
policy/CLAUDE.md              what the agent is told about its limits (managed: root-owned, updated with the image)
host/launchpad/               optional host configuration for a fleet on a Linux server: lets a supervisor agent start new agents (see docs/FLEET.md), within 100 lines, counted apart from bin/
tests/                        acceptance tests (run inside the built image) and docs-vs-code checks
docs/                         guide, architecture, threat model, findings, deployment, secrets, releasing
THIRD-PARTY.md                the third-party software in the image and its licenses
.github/                      CI, release, issue and PR templates
renovate.json                 every pinned version updates by pull request, merged when CI is green
```

## Contributing

Questions and bug reports: open an issue. To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md). The project goal is the smallest amount of code that is safe; a change that adds code must say what it removes or why nothing smaller works.

## License

[Apache-2.0](LICENSE)
