#!/usr/bin/env bash
# shellcheck disable=SC2329,SC2016  # helpers are called through check "$@"
# Acceptance tests for the daily dream: bin/dream.sh with a stub `claude`.
# BIN points at the scripts under test; CI runs this inside the built image.
set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "$(readlink -f "$0")")/lib.sh"
cd / || exit 1
BIN=${BIN:-/usr/local/bin}; STUBS=$(mktemp -d); P=/data/config/projects/-data-workspace
cat > "$STUBS/claude" <<'EOF2'
#!/usr/bin/env bash
# Stub Claude: record its config directory, its prompt and what it was given to read; then behave as CLAUDE_STUB says.
echo "$CLAUDE_CONFIG_DIR" > /data/claude-config-dir; printf '%s' "$*" > /data/claude-prompt; printf '%s\n' "$@" > /data/claude-args; cat > /data/claude-stdin
case "${CLAUDE_STUB:-ok}" in
  ok) printf '=== MEMORY ===\n- Ana prefers mornings\n=== DAY ===\nAna asked for a call.\n' ;;
  same) printf '=== MEMORY ===\n- old one\n- old two\n=== DAY ===\nOnly greetings.\n' ;;
  chatty) echo "a warning" >&2; printf 'Here it is:\n\n=== MEMORY ===\n- Ana prefers mornings\n=== DAY ===\nAna asked for a call.\n'; sleep 0.1; echo "a late warning" >&2 ;;
  long) printf '=== MEMORY ===\n'; printf -- '- a line of the memory\n%.0s' {1..600}; printf '=== DAY ===\nAna asked for a call.\n' ;;
  silent) echo "I could not consolidate it" ;;
  noday) printf '=== MEMORY ===\n- half a memo' ;;
  emptyday) printf '=== MEMORY ===\n- Ana prefers mornings\n=== DAY ===\n' ;;
  empty) printf '=== MEMORY ===\n \n=== DAY ===\nAna asked for a call.\n' ;;
  died) printf '=== MEMORY ===\n- Ana prefers mornings\n=== DAY ===\nAna asked for a call.\n'; exit 1 ;;
  quiet) echo "Not logged in"; exit 1 ;;  # like the real one, the reason on stdout
  *) echo boom >&2; exit 1 ;;
esac
EOF2
printf '#!/usr/bin/env bash\necho "$1" >> /data/notified\n' > "$STUBS/notify.sh"
chmod 755 "$STUBS"/*
fresh() {
  mkdir -p /data/workspace; find /data -mindepth 1 -delete; mkdir -p /data/workspace /data/cron "$P"
  echo '{"type":"user","message":{"content":"Call Ana on Monday"}}
{"type":"assistant","message":{"content":[{"type":"tool_use","input":{"text":"Noted, Monday"}},{"type":"tool_result","content":"TOOL-OUTPUT"}]}}' > "$P/s1.jsonl"
}
dream() { env PATH="$STUBS:$BIN:$PATH" "$@" "$BIN/dream.sh" > /dev/null 2> /data/dream-log; RC=$?; }
rc() { test "$RC" = "$1"; }
absent() { test ! -e "$1"; }
gave() { grep -q "$1" /data/claude-stdin; }
memory() { test "$(cat /data/workspace/MEMORY.md)" = "$1"; }
day() { test "$(cat /data/workspace/memory/*.md 2> /dev/null)" = "$1"; }
old() { fresh; printf -- "- old one\n- old two\n" > /data/workspace/MEMORY.md; }
kept_out() { ! grep -q "$1" /data/claude-stdin; }

old; dream
check "a dream consolidates the conversation: Claude is given what was said" gave "Call Ana on Monday"
check "...and what the agent answered on Telegram" gave "Noted, Monday"
check "...but not tool results" kept_out TOOL-OUTPUT
check "...and the memory it has to merge into" gave "^- old two$"
check "...with no tools at all, connectors included: it reads text that anyone in a group may have written" test "$(tail -n 4 /data/claude-args | tr "\n" " ")" = "--tools  --disallowedTools mcp__* "
check "...and its answer becomes the memory" memory "- Ana prefers mornings"
check "...and the day's account" day "Ana asked for a call."
check "...in its own config directory, not the bot's (a second Telegram plugin would silence the bot)" test "$(cat /data/claude-config-dir)" = /data/cron/config
check "after a dream the next conversation starts clean" test -e /data/fresh
check "...and the dream is remembered" test -e /data/cron/last-dream
check "...and the start log says so, with the size before and after: a dream that drops entries is visible" grep -q "dream: memory consolidated (MEMORY.md 2 -> 1 lines)" /data/dream-log
check "...and is told to keep, in the index, what the daily files hold and how to search them" grep -q "grep" /data/claude-prompt

rm -f /data/fresh /data/claude-stdin; dream
check "no second dream the same day: nothing runs" absent /data/claude-stdin
check "...and the conversation continues" absent /data/fresh

touch -d '21 hours ago' /data/cron/last-dream; touch -d '22 hours ago' "$P/s1.jsonl"; dream
check "a day later with nothing new said: no dream" absent /data/claude-stdin
touch "$P/s1.jsonl"; dream
check "a day later with a conversation: it dreams again" gave "Call Ana"

fresh; dream CLAUDE_STUB=fail
check "a failed dream does not wipe the conversation: it continues" absent /data/fresh
check "...and is tried again at the next start" absent /data/cron/last-dream
check "...and the start log says why" grep -q "dream: failed.*boom" /data/dream-log
check "...without stopping the agent from starting" rc 0
fresh; dream CLAUDE_STUB=quiet
check "...and the owner is told: a dream that fails night after night must not go unseen" grep -q "Not logged in" /data/notified
dream CLAUDE_STUB=quiet
check "a dream that keeps failing tells the owner once a day, not at every start or wake (audit)" test "$(grep -c "Not logged in" /data/notified)" = 1
check "Claude gives its reason on standard output, not as an error: the start log still says why" grep -q "dream: failed.*Not logged in" /data/dream-log
# Ending well is not enough: an answer without a memory and a day changes nothing (audit A2; AK-01, a dream that said it was done and had not updated the memory).
for s in silent noday empty emptyday died; do
  old; dream CLAUDE_STUB=$s
  check "an answer that is not a memory and a day ($s): MEMORY.md stays as it was" memory "$(printf -- "- old one\n- old two")"
  check "...no account of the day is written" day ""
  check "...the conversation is not thrown away" absent /data/fresh
  check "...it is tried again at the next start" absent /data/cron/last-dream
  check "...and the owner is told" grep -q "memory consolidation failed" /data/notified
done
old; dream CLAUDE_STUB=silent
check "the notice carries what Claude answered instead" grep -q "could not consolidate" /data/notified
old; dream CLAUDE_STUB=noday
check "...but never the memory itself: neither the notice nor the start log shows it" bash -c '! grep -q "half a memo" /data/notified /data/dream-log'
old; mkdir /data/workspace/MEMORY.md.tmp; dream
check "a memory that cannot be written (a full disk) is not a dream: MEMORY.md stays" memory "$(printf -- "- old one\n- old two")"
check "...and it is tried again" absent /data/cron/last-dream
old; dream CLAUDE_STUB=same
check "a day with nothing worth keeping leaves the memory equal, and is a dream, not a failure" test -e /data/cron/last-dream
check "...with its account of the day" day "Only greetings."
check "...and no notice" absent /data/notified
old; dream CLAUDE_STUB=chatty
check "words before the memory, or a warning on the error stream, do not get into it" memory "- Ana prefers mornings"
check "...nor into the day's account" day "Ana asked for a call."
touch -d '21 hours ago' /data/cron/last-dream; touch "$P/s1.jsonl"; dream
check "a second dream on the same date adds to the day's account" day "$(printf "Ana asked for a call.\nAna asked for a call.")"

old; dream CLAUDE_STUB=long
check "a memory over the cap is kept whole: the start hook tells the agent to shorten it, and refusing it would stop every dream after it" test "$(grep -c "a line of the memory" /data/workspace/MEMORY.md)" = 600

fresh; rm "$P/s1.jsonl"; dream
check "a new agent with no conversation does not dream" absent /data/claude-stdin

fresh; echo '{"type":"user","message":{"content":"Earlier session: buy coffee"}}' > "$P/s0.jsonl"; touch -d "1 hour ago" "$P/s0.jsonl"; dream
check "every conversation since the last dream is given, not only the newest (audit of 2026-11-18, B1)" bash -c 'grep -q "buy coffee" /data/claude-stdin && grep -q "Call Ana on Monday" /data/claude-stdin && test "$(grep -n "buy coffee" /data/claude-stdin | cut -d: -f1)" -lt "$(grep -n "Call Ana" /data/claude-stdin | cut -d: -f1)"'
printf '{"type":"user","message":{"content":"cut by a power' > "$P/s0.jsonl"; touch -d "1 hour ago" "$P/s0.jsonl"
printf '{"type":"assistant","message":{"content":"cut too' >> "$P/s1.jsonl"; rm /data/cron/last-dream; dream
check "a conversation cut in the middle of a line does not stop every dream after it" test -e /data/cron/last-dream
check "...and does not take the next conversation's first line with it" gave "Call Ana on Monday"
echo "$FAILS failed"; exit $((FAILS > 0))
