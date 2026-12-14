# context-parachute: notes for coding agents and contributors

Auto-eject session handoff for AI coding agents. When the context window
reaches a threshold, a hook asks the model to write `HANDOFF.md`, ready-to-paste
continue prompts (`.parachute/continue*.md`) and an `AGENTS.md` block, so any
agent can pick up the work. No daemon, no database: `bash` + `jq`, fail-open
hooks and one skill.

## Layout

- `hooks/`: the hooks (`parachute-watch.sh`, `-precompact.sh`, `-resume.sh`),
  the shared library `parachute-lib.sh` and the multi-host shim `parachute-host.sh`
- `skill/SKILL.md`: the portable handoff skill
- `install.sh`, `uninstall.sh`: Claude Code; `install-host.sh`: other hosts
- `integrations/pi/`: Pi extension; `integrations/opencode/`: OpenCode plugin
- `tests/run-tests.sh`: the whole test suite (plus shellcheck and version checks)

## Commands

- Test: `bash tests/run-tests.sh`
- Lint: `shellcheck -S warning hooks/*.sh install*.sh uninstall.sh tests/*.sh`
- Health check of a local install: `./install.sh --doctor`

## Rules

- Hooks stay fail-open: any internal error exits 0 and only prints a `WARN:`
  line to stderr. Never block a session.
- Pure `bash` + `jq`; no new runtime dependencies.
- Every behaviour change updates `README.md`, `CHANGELOG.md` (`[Unreleased]`)
  and the tests in the same commit.
- Conventional Commits (`feat:`, `fix:`, `docs:`, `chore:`, `refactor:`, `test:`).
- Releases: bump `VERSION`, `metadata.version` in `skill/SKILL.md` and `version`
  in `.claude-plugin/plugin.json`, move the
  `[Unreleased]` notes into a dated section, tag `vX.Y.Z`. The suite checks that
  all three match.
- No secrets, no personal or machine-specific paths in tracked files.
