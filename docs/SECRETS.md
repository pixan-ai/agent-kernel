# Secrets: inventory and rotation

Secrets are passed as environment variables at run time and are never baked into the image or committed.

## Inventory

| Secret | What it grants | Where it lives | How to rotate |
|---|---|---|---|
| `CLAUDE_KEY` (or `CLAUDE_CODE_OAUTH_TOKEN`) holding a subscription token | Use of the owner's Claude subscription | Host environment variable | Run `claude setup-token` as the account owner, replace the variable, redeploy. Revoke the old one in the Claude account (see Anthropic's documentation) |
| `CLAUDE_KEY` (or `ANTHROPIC_API_KEY`) holding a Console key | Pay-per-use API access | Host environment variable | Console: create a new key, delete the old one, replace the variable, redeploy |
| `TELEGRAM_BOT_TOKEN` | Full control of the bot | Host environment variable and `/data/config/channels/telegram/.env` (mode 600, rewritten at every start) | BotFather `/revoke`, set the new value, redeploy |
| `PEER_SSH_KEY` | Reading fellow agents' screens and conversations, and adding or dropping their groups and super-users | Host environment variable and `/data/ssh/peer_key` (mode 600) | New key pair; replace this variable and the public key in each peer's `PEER_PUBLIC_KEYS`; redeploy ([PEERS.md](PEERS.md)) |
| `RCLONE_CONF` | Access to the backup storage | Host environment variable and `/data/ssh/rclone.conf` (mode 600) | Revoke at the storage provider, set the new value, redeploy ([BACKUP.md](BACKUP.md)) |
| `BACKUP_AGE_KEY` | Decrypting every backup | Host environment variable, only while restoring; remove it afterwards | New key pair, set the new `BACKUP_AGE_RECIPIENT`; old backups stay readable with the old key ([BACKUP.md](BACKUP.md)) |
| `MANAGER_BOT_TOKEN` | Only on a fleet supervisor ([FLEET.md](FLEET.md)). The manager bot: creating the fleet's bots and getting or replacing the token of every bot it created | The supervisor's `.env` on the server. `start.sh` does not remove it from Claude's environment: the supervisor uses it in its commands, and its shell can read it | BotFather `/revoke` on the manager bot, set the new value in the supervisor's `.env`, `docker compose up -d` |
| `OWNER_TELEGRAM_ID` | Not secret. Who may talk to the bot in private, and who gets every notice | Host environment variable; `access.json` on the volume | Change the variable and redeploy: `start.sh` rebuilds `access.json` at every start |

## Rotate when

- a value was pasted into a chat, a log or a screenshot;
- someone with access left;
- the host or a vendor reports an incident;
- usage you cannot explain;
- after a suspected prompt-injection incident in which the agent had a shell.

## Order

1. Revoke at the issuer.
2. Set the new value on the host.
3. Redeploy or restart.
4. Verify without printing secrets: the start log says `oauth token: N chars, starts with sk-ant-oat01-: yes`, and the bot answers.
5. Look at the issuer's usage page for the window of exposure.

A subscription token carries no expiry you can read, so there is no date to watch ahead of time: the check above, repeated, is the only one there is. And if you watch credentials by file, watch the right one: a `CLAUDE_CODE_OAUTH_TOKEN` in the environment is what authenticates, and a healthy `~/.claude/.credentials.json` beside it is not a fallback.

Never run `printenv` to check a value. A token copied from a phone can arrive truncated or with line breaks: `start.sh` removes whitespace and the log line above tells you the length.
