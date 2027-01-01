#!/usr/bin/env bash
# Sends one Telegram message: to the owner, or to the chat given as a second argument. Usage: notify.sh TEXT [CHAT_ID]
# Telegram takes 4096 characters a message: a longer text goes in parts of 4000, in order, and the first one refused ends it with an error.
# Credentials come from the plugin's private file; the URL goes through stdin so the token never shows in a process list.
# The owner comes from the host's variable when there is one: the file can be written from the agent's shell, the variable cannot.
set -euo pipefail
O=${OWNER_TELEGRAM_ID:-}
# shellcheck source=/dev/null
. /data/config/channels/telegram/.env; OWNER_TELEGRAM_ID=${O:-$OWNER_TELEGRAM_ID}
for ((i = 0; i == 0 || i < ${#1}; i += 4000)); do printf 'url = "https://api.telegram.org/bot%s/sendMessage"\n' "$TELEGRAM_BOT_TOKEN" \
  | curl -fsS -m 20 -K - -d chat_id="${2:-$OWNER_TELEGRAM_ID}" --data-urlencode text="${1:i:4000}" > /dev/null; done
