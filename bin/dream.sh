#!/usr/bin/env bash
# The daily dream (docs/MEMORY.md): once a day, what was said since the last one is consolidated into /data/workspace/MEMORY.md
# and the next conversation starts clean, so the session does not grow for ever. start.sh calls this before every start of Claude.
set -uo pipefail
L=/data/cron/last-dream; W=/data/workspace
[ -z "$(find $L -mmin -1200 2> /dev/null)" ] || exit 0   # dreamt less than 20 hours ago
n=(); [ ! -e $L ] || n=(-newer "$L")
# Every conversation since then, oldest first: a restart or a fresh start in the day begins a new one.
mapfile -t f < <(find /data/config/projects -maxdepth 2 -name '*.jsonl' "${n[@]}" -printf '%T@ %p\n' 2> /dev/null | sort -n | cut -d' ' -f2-)
[ ${#f[@]} -gt 0 ] || exit 0                             # nothing was said since
# Its own config directory, like job.sh: a second Claude on the bot's directory would start a second Telegram plugin.
export CLAUDE_CONFIG_DIR=/data/cron/config
cd $W && mkdir -p memory || exit 0
n0=$(wc -l 2> /dev/null < MEMORY.md || echo 0)  # a model rewriting an index can drop entries: the log shows the size before and after
# Claude gets no tools (--tools leaves connectors in, hence the second flag): it is given the memory and what was said, and answers with the
# new memory and the day. This script writes the files, and only from a whole answer; MEMORY.md changes last and at once.
# Only what was said: the owner's and other people's messages, and the agent's replies. No tool results. A line cut by a power failure is
# skipped (fromjson?), and awk ends it, or it would take the first line of the next conversation with it.
# shellcheck disable=SC2015  # the last link is meant to run whatever link fails
out=$({ echo "=== MEMORY.md NOW ==="; cat MEMORY.md 2> /dev/null; echo "=== CONVERSATION ==="; awk 1 "${f[@]}" |
  jq -rR 'fromjson? | select(.type == "user" or .type == "assistant") | .type as $t
  | (.message.content | if type == "string" then . else map(if .type == "text" then .text elif .type == "tool_use" then (.input.text // empty) else empty end) | join("\n") end)
  | select(length > 0) | "[\($t)] \(.[0:2000])"' | tail -c 300000; } |
  timeout "${JOB_TIMEOUT:-900}" claude -p --permission-mode auto "You are consolidating this agent's memory at the end of its day. Standard input is its memory now and its conversation since the last time. Tomorrow it starts a new conversation and will know only the memory you answer with. Answer with a line that says only === MEMORY ===, then the whole new memory, then a line that says only === DAY ===, then a short account of today (what was asked, what was done, what is pending), and nothing else.
The memory: merge today into what is there; if today adds nothing, repeat it as it is. Keep what a colleague taking over tomorrow needs: who is who and how they like things, decisions, commitments and open tasks with their dates, lessons learned. Drop what is done or obsolete. At most 150 lines and 8000 characters: what does not fit is not shown to the agent. Keep one line in it saying what the files in $W/memory/ hold and how to search them (grep -ril WORD $W/memory): without it nobody opens them. Never credentials." --tools "" --disallowedTools "mcp__*" 2> /data/cron/dream.err) &&
  [[ $out =~ "=== MEMORY ==="[[:space:]]*([^[:space:]].*)"=== DAY ==="[[:space:]]*([^[:space:]].*) ]] &&  # ending well is not enough: both parts, with text
  printf '%s' "${BASH_REMATCH[1]}" > MEMORY.md.tmp && printf '%s\n' "${BASH_REMATCH[2]}" >> "memory/$(date +%F).md" && mv MEMORY.md.tmp MEMORY.md ||
  # A failed dream changes nothing and is tried again at every start or wake: tell once a day. Claude reports "Not logged in" or a limit on
  # standard output; what follows the marker is memory, and stays out of the log.
  { m="dream: failed (no whole memory and day), the conversation continues: $(tail -c 300 <<< "${out%%"=== MEMORY ==="*}") $(tail -c 300 /data/cron/dream.err)"; echo "$m" >&2
    [ -n "$(find /data/cron/dream.told -mmin -1200 2> /dev/null)" ] || { touch /data/cron/dream.told; notify.sh "⚠️ Tonight's memory consolidation failed. $m" || true; }; exit 0; }
rm -f /data/cron/dream.told; touch $L /data/fresh; echo "dream: memory consolidated (MEMORY.md $n0 -> $(wc -l < MEMORY.md) lines), starting a clean conversation" >&2
