# context-parachute 🪂

[![CI](https://github.com/DnaMes/context-parachute/actions/workflows/ci.yml/badge.svg)](https://github.com/DnaMes/context-parachute/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Release](https://img.shields.io/github/v/release/DnaMes/context-parachute)](https://github.com/DnaMes/context-parachute/releases)

**Your agent writes its own handoff before the context window runs out.**

At 80 % context (configurable), context-parachute tells the model to write down
what it knows while it still remembers: the goal, what worked, what failed and
why, the decisions, and the next concrete step. The result is a `HANDOFF.md` and
ready-to-paste continue prompts in your project folder. A fresh Claude session,
Codex, Cursor, Gemini CLI or any other agent can pick up from there.

- **Before, not after.** Auto-compaction summarises after the fact and drops the
  details that matter. The parachute opens while there is still room.
- **Any agent.** Plain Markdown files plus an `AGENTS.md` block that Codex and
  OpenCode read at startup. Hooks for Claude Code, Codex, Pi, Gemini CLI, Cursor, agy and OpenCode.
- **Small and safe.** `bash` + `jq`, no daemon, no database, no network calls.
  Every hook is fail-open: an internal error never blocks your session.

## Quick start

**Claude Code plugin** (recommended):

```text
/plugin marketplace add DnaMes/context-parachute
/plugin install context-parachute@erdlabs
```

That registers the watcher, the pre-compaction snapshot and the resume card, plus
the handoff skill. Needs `bash` and `jq` on your `PATH`.

**Script install** (same hooks, adds `--doctor`, the optional `PostToolUse`
watcher and the other hosts):

```bash
git clone https://github.com/DnaMes/context-parachute.git
cd context-parachute && ./install.sh
```

Use one of the two, not both, or every hook runs twice.

**Run it by hand** at any time: ask the agent to "parachute this session" or
invoke the `context-parachute` skill.

The window is detected per model, see [Which window counts](#which-window-counts).

## The problem

Long coding sessions accumulate state that is easy to lose during compaction
or a tool switch: failed approaches, the next concrete action, and the reasons
behind decisions. context-parachute asks the model to save those details while
there is still room to do so, with a default threshold of 80%.

The handoff stays in ordinary project files that another agent can read.

## How it works

```
                    every user prompt
                          │
                          ▼
        ┌──────────────────────────────────┐
        │  parachute-watch.sh               │   UserPromptSubmit hook
        │  reads transcript, computes % of  │   (fail-open, bounded tail read)
        │  the window from the last         │
        │  assistant message's token usage  │
        └──────────────────────────────────┘
                          │
              percent >= threshold (default 80)?
                    │ yes        │ no
                    ▼            ▼
        inject a one-shot     do nothing
        directive → Claude
        invokes the skill
                    │
                    ▼
        ┌──────────────────────────────────┐
        │  context-parachute skill          │   the model writes, while
        │  writes handoff artifacts while   │   context is still fresh
        │  context is still fresh           │
        └──────────────────────────────────┘

        A fired-marker (one per session) prevents nagging.

        Belt-and-suspenders: parachute-precompact.sh (PreCompact hook) saves
        an atomic git snapshot before every automatic compaction, including
        long autonomous runs. A watcher marker does not prove a handoff was
        completed. PreCompact does not provide a model-writing turn.
```

### Escalating context advisories

The watcher reports the highest reached stage at 50%, 70%, or 85%, once per
stage per session. These markers are separate from the one-shot handoff marker.
The measurement is the latest usable main-chain input usage, including cache
reads and cache creation; partial assistant records without valid usage are
skipped. It is **not a billing estimate or subscription quota measurement**.

| Stage | Advice |
|---|---|
| 50% | Keep large reads focused and retain the next concrete step. |
| 70% | Preserve state and plan compaction at a natural break. |
| 85% | Save the handoff before compaction; continue the user's task. |

Advisories do not authorize delegation or require the agent to stop working.

### Artifacts written

| Artifact | Location | For |
|---|---|---|
| `HANDOFF.md` | repo root | Agent-agnostic session state: Goal, Progress, What Worked, What Didn't Work, Decisions + why, Files Changed, Next Steps. |
| `continue.md` | `.parachute/` | Generic ready-to-paste prompt. Works in Cursor, aider, Gemini, ChatGPT, any tool. |
| `continue-claude.md` | `.parachute/` | Fresh Claude Code session prompt. `/clear` + paste beats compaction on quality and tokens. |
| `AGENTS.md` block | repo root | Marker-delimited block. Codex and OpenCode read `AGENTS.md` natively at startup → **zero-paste pickup.** |

Artifacts are English and remain ordinary project files. They are neither
automatically committed nor gitignored; you decide what to track or share.

## Install

Requires `bash` and `jq` (macOS: `brew install jq`; Debian/Ubuntu: `apt install jq`).
Windows is not tested; WSL is the most likely path.

### As a Claude Code plugin

```text
/plugin marketplace add DnaMes/context-parachute
/plugin install context-parachute@erdlabs
```

The plugin registers `UserPromptSubmit` (watcher), `PreCompact` (snapshot) and
`SessionStart` with matcher `compact` (resume card), and ships the skill as
`context-parachute:context-parachute`. Update with `/plugin update`, remove with
`/plugin uninstall context-parachute@erdlabs`. Configuration works the same way
as below.

### With the install script

```bash
git clone https://github.com/DnaMes/context-parachute.git
cd context-parachute
./install.sh
```

If you switch from the script to the plugin, run `./uninstall.sh` first.

The installer:

- **appends** its two hook blocks to `~/.claude/settings.json` (never clobbers
  your existing hooks), idempotent and safe to re-run;
- backs up `settings.json` first (unique names, including repeated operations);
- symlinks the skill to `~/.claude/skills/context-parachute`;
- seeds `~/.claude/parachute.json` with defaults;
- quotes hook paths for the shell, migrates this clone's older registrations in
  place, and bounds both hooks with a five-second timeout.

`CLAUDE_CONFIG_DIR` overrides `~/.claude` for settings, skills, and configuration.
A conflicting skill directory or symlink is reported before settings change.
Re-run the installer after upgrading to migrate registered commands and timeouts.

`./install.sh --with-posttool` additionally registers the watcher as a `PostToolUse`
hook (wrapped as `additionalContext`, one check per 30 s per session), which covers
long unattended tool loops where no prompt arrives. `./install.sh --doctor` is a
read-only health check: it verifies that the watcher and PreCompact hooks are
registered with a readable script, prints the effective window, and warns when the
last auto-compaction (recorded in
`${XDG_STATE_HOME:-~/.local/state}/context-parachute/compactions.log`) happened
far below the configured window. Every compaction also re-arms the session's
markers, so advisories fire again afterwards.

`./install.sh --with-resume` registers a `SessionStart` hook with matcher `compact`.
After an auto-compaction nothing else re-surfaces the handoff, so this injects one
bounded card (`<output_dir>/continue-claude.md`, else the repo's `HANDOFF.md`,
3000 bytes by default, labelled `STALE` after 7 days, plus a pointer to
`emergency.md`). It ignores `startup`, `resume` and `clear`, so a handoff is never
injected twice. The doctor also warns when `HANDOFF.md` exceeds 40 KB.

If the watcher asked for a handoff and `HANDOFF.md` was still not touched two
minutes later, it sends one reminder (once per compaction cycle).

Tunables (environment): `PARACHUTE_TICK_SECONDS` (PostToolUse throttle, 30),
`PARACHUTE_REMIND_AFTER` (reminder delay in seconds, 120), `PARACHUTE_RESUME_MAX_BYTES`
(3000), `PARACHUTE_RESUME_MAX_AGE_DAYS` (7).

Uninstall removes only this clone's commands and skill symlink, preserves other
handlers even within the same block, and keeps the config file:

```bash
./uninstall.sh
```

## Configuration

Global config at `${CLAUDE_CONFIG_DIR:-$HOME/.claude}/parachute.json`, with an
optional per-project override at `.parachute/config.json`. Hooks honor the event's
`cwd`, falling back to the process directory when it is omitted. Values merge in
order: defaults, global config, project override. Invalid config warns on stderr
and leaves the previous valid values in place.

```json
{
  "threshold_percent": 80,
  "update_agents_md": true,
  "create_agents_md": false,
  "output_dir": ".parachute"
}
```

| Key | Default | Meaning |
|---|---|---|
| `threshold_percent` | `80` | Integer 1–100: fire when context reaches this % of the window. |
| `context_window` | detected | Positive integer up to 1,000,000,000: token budget to measure against. Overrides the detection. |
| `update_agents_md` | `true` | Maintain the marker-delimited `AGENTS.md` block. |
| `create_agents_md` | `false` | Create `AGENTS.md` if it doesn't exist yet. |
| `output_dir` | `.parachute` | Relative path inside the project for `continue*.md` and `emergency.md`: letters, digits, `.`, `_`, `-`, `/`; no `.` or `..` component, no leading `/`, no symlink on the path. Other values are ignored with a warning. |

### Which window counts

The percentage is measured against the point where your tool compacts, not against
the size of the model. Current Claude models hold 1M tokens, but Claude Code
[compacts them near 400K](https://code.claude.com/docs/en/model-config.md#default-auto-compact-thresholds)
by default, so 80% means about 320K tokens. The first match wins:

1. `context_window` in your config
2. `CLAUDE_CODE_AUTO_COMPACT_WINDOW` (`200000`, `500k`, `1M`)
3. the size you saved with `/autocompact` (`modelSettings` for the current model), else
   `autoCompactWindow`: project settings first, then your user settings
4. the window in the transcript (Codex)
5. 400000 for Claude models with a native 1M window (Opus 4.7 and later, Sonnet 5 and
   later, Haiku 5.5, Fable), or 200000 with `CLAUDE_CODE_DISABLE_1M_CONTEXT=1`
6. 200000

If an undeclared session is already past its window (you resumed a longer one, for
example), the watcher measures against 1M and says so on stderr.

Set `context_window` yourself when you start Claude Code with `--autocompact`
(a hook cannot see that flag), run Sonnet 4.6 or Opus 4.6 with extended context, use a
Claude Code version before 2.1.334 (it compacts near 1M), or use a gateway model with
a different size. Do not set it to `1000000` only because the model holds that much:
at 80% the request would come at 800K, long after the compaction. `./install.sh
--doctor` prints the window in effect.

## Other tools

The core hooks are tool-agnostic bash+jq. `./install-host.sh <codex|pi|gemini|cursor|agy|opencode|all>`
registers them with other agent CLIs (`--doctor` checks, `--uninstall` removes only
this clone's entries; foreign config files are backed up first, absent hosts are
skipped by `all`).

| Tool | Mechanism | Watcher | PreCompact snapshot | Resume card | Verified |
|---|---|---|---|---|---|
| Claude Code | plugin, or `install.sh` into `settings.json` | prompt (+ tool with `--with-posttool`) | yes | yes (SessionStart `compact`) | live: plugin session wrote all artifacts (2026-12-14) |
| Codex | `~/.codex/hooks.json`, core hooks directly | prompt + tool | yes | yes (SessionStart `compact`) | live 2026-12-14: directive reached the model (`codex exec --dangerously-bypass-hook-trust`) |
| Pi | extension `~/.pi/agent/extensions/context-parachute.ts` (omp: `~/.omp/agent/...`) | prompt + turn end | yes | yes (next turn) | live 2026-12-14: directive reached the model (`tests/pi-extension-smoke.sh`) |
| Gemini CLI | `~/.gemini/settings.json` via `hooks/parachute-host.sh` | prompt + tool | yes | at next prompt | unit tests only |
| Cursor | `~/.cursor/hooks.json` via `hooks/parachute-host.sh` | prompt + tool | yes | at next prompt | unit tests only; hooks do not fire in headless `cursor-agent -p` (re-checked 2026-12-14) |
| agy (Antigravity CLI) | `~/.gemini/config/hooks.json` via `hooks/parachute-host.sh` | per model call (30 s throttle) | no (no event) | after a checkpoint | live 2026-12-14: hook ran and recorded state; model-side injection NOT VERIFIED |
| OpenCode | V2 plugin `~/.config/opencode/plugins/context-parachute.ts` (symlink, no `opencode.json` entry) driving `hooks/parachute-host.sh opencode` (events `context`, `compact`) | per model request (throttled) | yes (trigger always `auto`) | at next request | live 2026-12-14 (OpenCode v2.4.5, `opencode run --standalone`): directive reached the model (quoted back verbatim); a compaction queued through `opencode api session.compact` ran the snapshot hook. The resume card after a live compaction and a model actually writing the handoff are NOT VERIFIED |

- **Codex** requires a one-time trust: run `/hooks` in Codex and trust the new entries.
  Codex ties the trust to the exact command, so run `install-host.sh` from the same path
  each time: a clone reached through a symlink is recognised as the same installation,
  but its entries are rewritten to the new path and need trusting again.
- Non-Claude hosts get "read and follow `skill/SKILL.md`" in the directive instead of
  "invoke the skill", and the resume card prefers `continue-<tool>.md`, then `continue.md`.
- The agy hook is passive (no account rotation or agy automation). Cursor transcripts
  carry no token usage, so the adapter records `afterAgentResponse` usage itself.
- Environment: `PARACHUTE_HOST` (set by the adapters), `PARACHUTE_CONTEXT_WINDOW`
  (adapter-supplied window), `PARACHUTE_GEMINI_WINDOW` (default 524288, the auto-compress
  point), `PARACHUTE_AGY_WINDOW` (default 250000, the observed checkpoint size). The
  config `context_window` still wins over all of them.
- **OpenCode** needs the V2 plugin API (`@opencode/plugin`, OpenCode 2.x; checked against v2.4.5).
  The plugin appends the adapter's text to the request's system prompt (so it reaches the model
  for that request only), takes token usage from the `session.step.ended` event and the window from
  the model list. The event can arrive after the next request starts, so usage may lag one request.
  The `compaction` hook has no manual/auto flag, so manual compactions also take the snapshot.
- Hosts without a post-compaction injection event get a `<session>.compacted` marker;
  the next prompt event injects the resume card.

## Privacy and security

- **No network, no telemetry.** The hooks read the tail of the session transcript
  and write only: marker files in a private per-user directory
  (`$TMPDIR/context-parachute-<uid>`, mode 0700), a compaction log under
  `${XDG_STATE_HOME:-~/.local/state}/context-parachute/`, and `emergency.md` in your
  project. The handoff files are written by the model itself.
- **Secrets.** The skill tells the model never to copy keys, tokens or `.env`
  values into the handoff. Still read a handoff before you commit it, and add
  `HANDOFF.md` and `.parachute/` to `.gitignore` if you do not want them tracked.
  The `AGENTS.md` block is usually committed: set `"update_agents_md": false` if
  that file is public and your sessions are not.
- **Cloned repositories.** A project's `.parachute/config.json` is treated as
  untrusted: `output_dir` must stay inside the project, no hook writes or reads
  through a symlink the repository planted (the watcher then sends no handoff
  request, and the skill skips such a file), and the resume card marks injected
  file content as notes, not instructions.

Report vulnerabilities privately, see [SECURITY.md](SECURITY.md).

## Requirements

- `bash` and `jq` (1.6 or newer recommended); `git` for the snapshot.
- Claude Code with hook support (stdin JSON hooks, v2.1.187 or newer); plugin
  install needs a Claude Code version with `/plugin`.
- Tested in CI on Linux and on macOS with the system bash 3.2 and BSD tools.
  Windows is not tested.

## Related tools

The landscape has changed since the original design. Similar projects now include
statusline monitoring, startup recovery, host adapters, and handoff validation.
See [the researched comparison](docs/RELATED-TOOLS.md) for primary sources and
concrete ideas worth evaluating; no exclusivity claim is made.

## Limitations

- `UserPromptSubmit` only fires on user input. During autonomous work, the
  PreCompact fallback saves git status, diff statistics, recent commits, and a
  timestamp. It **cannot capture unwritten decisions or guarantee lossless
  semantic recovery**. Its stdout is not a supported prompt-injection channel.
  See the [Claude Code hook reference](https://code.claude.com/docs/en/hooks#precompact).
- `emergency.md` is the latest automatic snapshot, replaced atomically. Concurrent
  sessions in one directory can replace each other's snapshots; session-specific
  history is not implemented.
- Handoff/advisory markers are one-shot per session until the next compaction,
  which re-arms them. Between two compactions there is one handoff request.
- Non-Claude tools are supported through `install-host.sh` (see "Other tools") with
  the verification levels listed there. Gemini CLI hooks have not been run live, and
  Cursor's do not fire in headless `cursor-agent -p`; agy has no PreCompact event, so no emergency
  snapshot. The portable skill, generic prompt and `AGENTS.md` block remain the manual path.

## Design

The historical rationale lives in [`docs/DESIGN.md`](docs/DESIGN.md). Current
recovery guarantees are documented in [`docs/RELIABILITY.md`](docs/RELIABILITY.md).

Hooks are pure `bash` + `jq`, `shellcheck`-clean, and **fail-open**: any internal
error exits 0 and never blocks your session; it only logs a `WARN:` to stderr.
Run the test suite:

```bash
./tests/run-tests.sh
```

## Versioning

[SemVer](https://semver.org/). The canonical version is the [`VERSION`](VERSION)
file at the repo root. Hooks read that file relative to their installation. The
portable skill carries the same version in `metadata.version`, so manual use in
an unrelated project never reads that project's `VERSION` or emits `vunknown`.
Legacy skills without metadata can use a concrete watcher version; otherwise they
report `version unavailable`. Existing historical artifacts are not restamped.
To cut a release:

1. Bump [`VERSION`](VERSION), `metadata.version` in [`skill/SKILL.md`](skill/SKILL.md) and `version` in [`.claude-plugin/plugin.json`](.claude-plugin/plugin.json).
2. Move the `[Unreleased]` notes into a new dated section in [`CHANGELOG.md`](CHANGELOG.md).
3. `git tag -a "v$(cat VERSION)" -m "context-parachute v$(cat VERSION)"` — the test suite asserts VERSION, CHANGELOG top, and tag all match.

## License

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 André Semek (erdlabs).

The erdlabs logo (`.claude-plugin/icon.png`, also shown in
`docs/social-preview.png`) is not covered by the MIT licence;
it identifies the publisher and may not be reused for other projects.
