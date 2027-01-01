# Memory: the daily dream

A conversation that never ends gets more expensive with every message, because the whole of it is read again each time. So once a day the agent **dreams**: it writes down what matters, and the next conversation starts clean.

## What happens

1. Every night at 4:00 the agent is recycled (`bin/system.cron` stops Claude's terminal, `pkill -x script`; `start.sh` exits and the host restarts the container). If the agent is asleep then ([SLEEP.md](SLEEP.md)), there is no terminal to stop and `pkill` does nothing: the dream waits for the next time the agent goes to sleep or its container starts (unless it already ran on the way to sleep).
2. Before Claude starts again, `bin/dream.sh` gives a separate, short-lived Claude the memory as it is and everything that was said since the last dream: the messages received and the agent's replies, without tool results. That Claude has no tools.
3. It answers with two texts: the new memory (who is who, decisions, commitments and open tasks, lessons; it is asked for at most 150 lines and 8000 characters) and the day's account. `dream.sh` checks that both are there and writes them: the first replaces `/data/workspace/MEMORY.md` at once, the second is added to `/data/workspace/memory/YYYY-MM-DD.md`.
4. The agent starts a **new conversation**. A hook of its own shows it `MEMORY.md` at the start of every session, so it knows what it kept.

An agent that sleeps when idle ([SLEEP.md](SLEEP.md)) dreams when its container starts and each time it goes to sleep (`start.sh` runs `dream.sh` at the top of every turn of its loop, before waiting for a message), if its last dream was more than 20 hours ago; not between waking and Claude starting. Nothing said since the last dream means no dream.

## What the agent keeps and loses

- Kept: what the dream wrote in `MEMORY.md`, and everything in `/data/workspace`. The agent can read the daily files in `memory/` when asked about a past day.
- Lost: the literal wording of yesterday's conversation. If something must not be forgotten, tell the agent "remember that …": it writes it to `MEMORY.md` at once.
- The agent may edit `MEMORY.md` itself at any time. The dream merges, it does not start from zero.

## Read before relying on it

- The dream is a summary made by a model: it can leave out something you cared about. Check `MEMORY.md` now and then, or ask the agent "what do you remember about …".
- If the dream fails (no quota, timeout, an answer without a memory and a day, a full disk), nothing is lost: `MEMORY.md` stays as it was, the conversation simply continues, the dream is tried again at the next start and you are told once a day. What Claude wrote to its error stream is in `/data/cron/dream.err`.
- A day with nothing worth keeping leaves `MEMORY.md` the same. That is a dream, not a failure.
- A conversation with a line cut by a power failure is read without that line.
- **A memory that outgrows what is shown.** Seen after months with earlier agents: the index passed the size that is loaded, the end was cut in silence and the agent lost entries without knowing. Here the dream is asked every night for at most 150 lines and 8000 characters. An answer over that is kept, because refusing it could stop every dream after it, and if the file is ever over 9000 bytes the agent is told at the start of the session that it is missing the end and must shorten it.
- **Why so small.** Claude Code shows a hook's output whole only up to 10,000 characters; over that the model gets a preview of about 2 KB and the path of a file. Until 2026-12-05 the dream was allowed 15000 characters and the hook showed 20000: a memory between those sizes would have reached the agent as its first 2 KB, without the end mark and without the notice, which was the part cut off. Measured on the pinned Claude Code (2.1.326) with the policy's own hook: a `MEMORY.md` of 9,000 characters arrived whole, one of 9,700 arrived as 2,184 characters. The limit is per hook, so the memory now has a hook to itself.
- **Claude Code's own memory is off** (`CLAUDE_CODE_DISABLE_AUTO_MEMORY=1` in the image). It is a second index that nothing prunes and whose end is cut at load (200 lines or 25,000 characters): one memory, the one the dream keeps short.
- The dream uses the owner's Claude plan: one short run a day.
- The agent is unavailable for a minute or two while it dreams.
- `MEMORY.md` is in the backup ([BACKUP.md](BACKUP.md)) with the rest of the workspace.

## The daily council

With several agents working for the same team or project, a daily council keeps them, and you, in step. It needs no code: a Telegram group and one scheduled job per agent.

1. Create a Telegram group, add every agent and the people who should read it ([GROUPS.md](GROUPS.md)).
2. Tell each agent, in private: "join the group -100…".
3. Tell each agent: "every day at 9:00 post in the group -100… the most relevant from yesterday: what you did, what is pending, what you need from the others. Five lines at most." It schedules a job ([CRON.md](CRON.md)) that reads its memory and posts.

Each agent reads what the others post, since in a group it hears everyone, and its next dream keeps what matters. Stagger the times by a few minutes (9:00, 9:05, …) so that each one has read the previous ones.

Where these rules came from: [LEARNINGS.md](LEARNINGS.md).

## Verified

- With the pinned Claude Code, outside a container (2026-12-05): what the model receives of the start hook for a `MEMORY.md` of 9,000, 9,700, 14,900 and 21,000 characters, read from the session's transcript; and that two hooks of 7,000 characters each both arrive whole. Not verified: the same in interactive mode inside the image, and the effect of switching Claude Code's own memory off (the variable is in its documentation and in the binary).
- In CI (`tests/dream_test.sh`): what the dream is given, that it dreams once a day and only when something was said, that an answer without a memory and a day, an error or a failed write leaves the memory and the conversation intact, that an unchanged memory is accepted; the memory reaching the new session (`tests/policy_test.sh`); the dream running before Claude starts (`tests/start_test.sh`).
- With Claude Code 2.1.358 in the 1.2.0 image and a simulated API (2027-01-01): the dream's request carries the memory and no tools, and the answer becomes the two files. Not verified: what a real model keeps with this design, which replaced the two entries below.
- With a real Claude, outside a container (2026-11-12): a two-message conversation became a correct `MEMORY.md` and a daily file, using only the file tools.
- On Railway (2026-11-17): both agents' dreams, under the managed policy, wrote the day's file and rewrote `MEMORY.md`.
- Not verified yet: the quality of what it keeps over weeks, and a council in a real group.
