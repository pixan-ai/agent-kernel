# Contributing

## Principles

1. **Official components only.** Prefer a documented Claude Code setting, hook or plugin over new code.
2. **Smallest code that is safe.** A change that adds code says what it removes, or why nothing smaller works.
3. **Evidence over claims.** A security or behavior claim in the docs needs a label from [docs/FINDINGS.md](docs/FINDINGS.md): Lab, Docs, Code or Open.
4. **Surgical changes.** Touch only what the change requires.

## Foundations

- **Tests:** [Acceptance Pipeline Specification](https://github.com/unclebob/Acceptance-Pipeline-Specification) (Uncle Bob). A test exercises behavior and must be able to fail; CI never skips a test silently.
- **Execution:** [Karpathy guidelines](https://github.com/multica-ai/andrej-karpathy-skills): think before coding, simplicity first, surgical changes, goal-driven execution.
- **Current docs, not memory:** check Claude Code, Railway and Telegram behavior against current documentation (for agents: [Context7](https://context7.com)) before relying on it.

## Before you open a pull request

```bash
shellcheck bin/*.sh tests/*.sh host/launchpad/agent-launchpad-start
jq -r '.. | objects | select(has("command")) | .command' policy/managed-settings.json | while IFS= read -r c; do printf '%s\n' "$c" | shellcheck -s sh - || exit 1; done
bash tests/docs_test.sh
bash tests/launchpad_test.sh
bash tests/workflows_test.sh
jq empty policy/managed-settings.json
hadolint Dockerfile
! git ls-files | grep -E '(^|/)\.env($|\.)' | grep -v '\.env\.example$'
docker build -t agent-kernel .
for t in start tools policy cron peer config backup sleep dream install unsent; do
  docker run --rm --user 0 --entrypoint bash -v "$PWD/tests:/tests:ro" agent-kernel "/tests/${t}_test.sh" || break
done
docker run --rm --network none --user 1001 --entrypoint bash -v "$PWD/tests:/tests:ro" agent-kernel /tests/media_test.sh
docker run --rm --user 1001 --entrypoint bash -v "$PWD/tests:/tests:ro" agent-kernel /tests/stack_test.sh   # downloads the optional stack
```

The tests that run inside the image start by emptying `/data`: run them only in a throwaway container as above, never with `docker exec` in a live agent, where they would delete its memory, settings and jobs.

A change to `bin/` comes with a test in `tests/` that runs the script and checks what it does (exit code, files, output). Break the value the test guards and make sure it turns red.

CI runs the same checks (`tests/docs_test.sh` keeps this list equal to its lint job and its image tests). On the built image it also runs every tool as the agent's user, starts the real entrypoint, checks that the publishable base stays non-root, and scans both targets for vulnerabilities (Trivy). Never commit `.env` or any real credential.

## Updates from Renovate

Renovate opens a pull request for every pinned version that moves and merges it itself once CI is green ([how updates work](docs/GETTING-STARTED.md#updates-and-how-to-go-back)). A Renovate pull request that stays red is a real finding: read the failing check before closing it or pinning the old version.

## The size of the code

Few lines is a goal, not a limit ([decision 0006](docs/decisions/0006-small-is-a-goal-not-a-cap.md)). A fix that needs lines takes them, and never joins statements to save one. Look first for something no longer needed to remove.

The size the project publishes must be true. If the scripts in `bin/` grow past the number in the README (comments and blank lines are not counted), the same pull request updates "N lines of Bash" wherever it appears; `tests/docs_test.sh` names each place.

## Commit messages

Imperative, one subject line, explain why in the body when it is not obvious.

A pull request's title becomes the commit on `main`, and hosts such as Railway show it to whoever runs an agent: say what changes for them ("Clearer error for a mistyped bot token"), not internal codes. Audit references (L7, A3…) go in the description and the CHANGELOG.
