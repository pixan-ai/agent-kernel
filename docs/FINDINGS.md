# Findings

Evidence labels: **Lab** = observed on a real run; **Docs** = from official documentation; **Code** = read from the source (the plugin's, or this repository's with its tests); **Open** = not verified.

## What works

| Finding | Evidence |
|---|---|
| `claude -p --channels` does **not** wake up on channel events while idle. Interactive `claude` in a pty does. | Lab |
| The official Telegram plugin, unmodified, answers messages from the interactive session in a `script` pty, with no tmux. | Lab |
| The agent recovers after `docker compose restart`, after about 11 minutes idle, and after a laptop suspension (container not restarted, no clock drift; one case). | Lab |
| `PostToolUse` hooks fire on turns that come from Telegram. | Lab |
| Permission relay buttons (Allow/Deny) work with a manual permission mode. | Lab |
| `StopFailure` alert reaches Telegram when the API key is rejected (`authentication_failed`). | Lab |
| Auto memory works once the policy does not deny the memory directory. | Lab |
| Sessions start in auto mode (classifier) by default. | Docs, Lab |
| Runs on Railway with a Claude subscription (`CLAUDE_CODE_OAUTH_TOKEN` from `claude setup-token`, Max plan): answers on Telegram in auto mode. | Lab |

## What does not, or needs care

| Finding | Evidence |
|---|---|
| Auto mode can still stall on a permission prompt (for example a first Read outside the working directories). Reproduced on Railway: a Read of `/etc/hostname` stopped the turn until Allow. The `Notification` hook (`permission_prompt`) alerted the owner on Telegram alongside the plugin's Allow/Deny buttons, and the turn finished after Allow. The hook only gets a generic message; the detail is in the plugin's "See more". Since then the policy sets `denyInsteadOfPrompting`, so such a call is refused instead, and the `Notification` hook was removed (2026-11-17). | Lab |
| A broad `Edit(//data/config/**)` deny also blocked the agent's own memory directory. Deny specific files instead. | Lab |
| `deny` rules block file tools, not Bash. | Docs, Lab |
| A `Read` deny rule also prevented writing the same file. Whether `Read(**/.env)` blocked reads is **not** settled: the audit log (removed on 2026-11-17) showed two reads of `/data/workspace/.env`, and the hook type that logged them was not identified. | Lab (unresolved) |
| The model is not pinned: different sessions ran different Opus versions. Set `ANTHROPIC_MODEL`. With `ANTHROPIC_MODEL=claude-opus-5-5` on Railway, all 9 responses in the transcript carry that model. | Lab |
| While the machine is suspended nothing runs. A background timer that was due during suspension fired on wake. | Lab (inferred) |
| `/start` on the bot shows pairing instructions even when the allowlist is active. | Code |
| With tool search on (Claude Code's default), the Telegram reply tool is deferred: each new session has to search for it before the first answer, and the plugin's instructions arrive only after a first tool call. One session answered two messages as terminal text, with no tool call and no error; the owner got nothing. Claude Code 2.1.329 only tells the model when a server's tools could not be loaded; it does not change the deferral. Fix here: `ENABLE_TOOL_SEARCH=false` in the image (2026-11-23). A model can also skip the tool while it has it; `bin/unsent.sh` covers both. | Lab (session transcripts of a failed and a healthy session, 2026-11-22), Docs (code.claude.com/docs/en/mcp, "Configure tool search") |
| Railway mounts the volume owned by root, so the non-root image could not write `/data`. Fixed with `RAILWAY_RUN_UID=0` plus a privilege drop in `start.sh`; Claude still runs as uid 1001. Since 2026-11-20 the image itself starts as root, so no variable is needed (a template deploy without it crashed). | Lab |
| A malformed OAuth token (truncated, or with line breaks from a phone copy) gives no auth error at start: Claude shows "Channels are not currently available" and manual mode, and the bot only shows "typing". `start.sh` now strips whitespace and logs length and prefix, never the value. | Lab |
| Railway does not allow user namespaces (`bwrap: Creating new namespace failed: Permission denied`). So `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` and the official sandbox (both need bubblewrap on Linux) cannot run there. A shell command could read what is in the environment; the bot token and the backup secrets are removed from the environment Claude inherits, but `start.sh` keeps running with its start environment, which the agent's user can read in `/proc/<pid>/environ` (audit of 2026-11-17), and on a live agent (2026-11-13) `CLAUDE_CODE_OAUTH_TOKEN` was absent from the shell Claude gives its commands. Whether that holds for an API key, and for every Claude Code version, is not verified. Beyond that, soft layers: `deny` rules for env dumps and an `autoMode.hard_deny` rule against reading or sending credentials. | Lab |
| When claude exited, `start.sh` died with code 141 (tail got SIGPIPE under `set -e` + `pipefail`) without logging why. The container still exited, so the restart policy worked, but the documented "exit 1 and say so" was false. Fixed (`|| true`) and covered by `tests/start_test.sh`. | Lab (test) |
| The agent does not know its own policy. Asked how to connect Gmail, it told the owner to enable the claude.ai connector and that it "should appear" in the session; `disableClaudeAiConnectors: true` blocks those connectors, so the advice cannot work. Fix: a managed `CLAUDE.md` (`/etc/claude-code/CLAUDE.md`) states its limits; verified on Railway 2026-11-10 with the workspace copy, to be re-checked with the managed one. | Lab |
| Railway deprecated Config as Code and stops reading `railway.json` on 2026-12-01 (the file was removed from this repository on 2026-11-10; a second service created without it runs the same). Setting the Dockerfile path on the service selected the Dockerfile builder; the restart policy, Dockerfile path and watch paths now also live on the service. | Docs, Lab |
| To see the screen without a shell: with `SCREEN_MIRROR` set (off by default), `start.sh` mirrors the readable screen to the service log when it changes. There is a shell: Railway's CLI has `railway ssh`, and since the image starts as root it opens a root shell; how to drop to the agent's user is in [DEPLOY-RAILWAY.md](DEPLOY-RAILWAY.md). That the shell is root is not yet confirmed with `railway ssh -- id`. | Lab (the mirror), Docs (`railway ssh`: docs.railway.com/cli/ssh), Code (the image starts as root), Open (a root shell, not yet observed) |

## Open items

- The plugin is not pinned (decided: the marketplace stays unpinned). The base image is pinned by digest; SBOM, provenance and signing are in the release workflow.
- Hard floor for the shell (sandbox or filesystem permissions).
- Egress allowlist (a firewall needs `NET_ADMIN`; unverified on Railway).
- The bot token is out of the environment but sits in a file the agent's user can read (`channels/telegram/.env`); only a `Read` deny rule and the instructions protect it from the shell.
- Slack (there is no official Slack channel plugin; Claude Tag is a different product).
- Two users and simultaneous messages.
- 24-hour soak test with a non-expiring key and memory growth.
- Whether adding `/tmp` to `permissions.additionalDirectories` removes the stall prompt.
- Zombie detection (Claude alive, Telegram channel dead): `watchdog.sh` checks every five minutes that the process in the plugin's `bot.pid` is alive while Claude runs; after two sightings in a row it tells the owner and restarts. The signal comes from the plugin's source; to be confirmed on a live agent before relying on it (a wrong signal would restart a healthy bot every ten minutes). It does not detect a plugin that is alive but no longer receiving. A second check tells the owner, once, when a message was received and its turn has not ended after ten minutes (`UserPromptSubmit` stamps it, `Stop` clears it); to be confirmed live that `Stop` fires at the end of every turn in a channel session.
- Scheduled jobs are implemented ([docs/CRON.md](CRON.md)); the items under "Not verified yet" there need a lab run.
- Detecting a second poller on the same bot token (HTTP 409). A `getMe` preflight for revoked tokens exists; 409 only shows up while polling.
- Attachments: observed on Railway (2026-11-10) that the agent could not read a photo (inbox outside the workspace, read denied). Fixed with `permissions.additionalDirectories`; to be confirmed by sending a photo after the redeploy.
- Plugin location: `installed_plugins.json` and `known_marketplaces.json` store the absolute build path (reproduced with Claude Code 2.1.322), so after a plain copy the plugin ran from `/opt/seed`. Fixed in `start.sh`; to be confirmed on Railway by checking the path of the running `server.ts` process.
