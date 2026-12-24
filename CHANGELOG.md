# Changelog

All notable changes to context-parachute are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

The canonical version lives in the [`VERSION`](VERSION) file at the repo root.
The top entry here, the `VERSION` file, and the latest git tag always match —
`tests/run-tests.sh` enforces it.

## [Unreleased]

## [1.6.1] - 2026-12-25

### Fixed

- The window is right for current Claude models without any configuration (#7). They hold 1M
  tokens and Claude Code compacts them near 400K, but the watcher assumed 200K and asked for the
  handoff at 160K. It now takes the window from the model in the transcript.
- A size saved with `/autocompact` is read per model (`modelSettings`), project settings are read
  too, and `CLAUDE_CODE_AUTO_COMPACT_WINDOW` accepts `500k` and `1M`.
- The installer no longer pins `context_window` to 200000. Running it again removes that value
  from a config that is still the untouched old default; an edited config stays as it is.
- An API error no longer resets the measured context to zero.

### Changed

- README: do not set `context_window` to 1000000 for a 1M model. The request would come at 800K,
  after Claude Code has already compacted.

## [1.6.0] - 2026-12-14

### Added

- `docs/social-preview.png`, a 1280x640 card for the GitHub social preview.
- OpenCode support (live-tested with OpenCode v2.4.5): `integrations/opencode/context-parachute.ts` (V2 plugin) and
  `install-host.sh opencode` (symlink into `~/.config/opencode/plugins/`; `--uninstall`
  removes only our link, `--doctor` reports it, `all` includes it). It drives the existing
  `parachute-host.sh opencode` adapter: system text per model request, token usage from
  `session.step.ended`, window from the model list, snapshot from the `compaction` hook.

### Fixed

- `install-host.sh` treats a clone reached through a symlinked path as the same
  installation: install replaces those entries instead of adding a second set (every
  hook ran twice), and uninstall and `--doctor` see them too (#6).
- `install-host.sh` also recognises its entries when the clone path holds a space or an
  apostrophe (the path is matched as written in the shell-quoted command).

### Changed

- `install-host.sh` shares one symlink routine between Pi and OpenCode.
- The plugin homepage is now the product page https://erdlabs.com/context-parachute/.

## [1.5.2] - 2026-12-14

### Fixed

- `uninstall.sh` skips hand-written entries with brace patterns and a non-object
  `hooks` value; a relative `TMPDIR` can no longer be read as an option.

### Added

- Plugin icon (erdlabs logo, excluded from the MIT licence).

### Changed

- README: live verification on 2026-12-14. Codex: the directive reaches the model.
  agy: the hook runs live. Cursor: hooks still do not fire in headless `cursor-agent -p`.

## [1.5.1] - 2026-12-14

### Fixed

- macOS: the private marker directory was never accepted because BSD `chmod`
  rejects `--`, so the watcher stayed silent (fail-open) on every prompt. The test
  suite now runs on macOS in CI (system bash 3.2, BSD tools) and blocks on failure.
- Tests: portable `touch` and a complete `PATH` in the no-jq case.

## [1.5.0] - 2026-12-14

Public-release hardening after an independent review.

### Added

- Claude Code plugin: `.claude-plugin/plugin.json`, `hooks/hooks.json` and a
  single-plugin marketplace, so `/plugin marketplace add DnaMes/context-parachute`
  and `/plugin install context-parachute@erdlabs` replace the clone for Claude Code.
  The plugin registers the watcher, the PreCompact snapshot and the resume card.
- `./install.sh --help`.
- README: quick start, privacy and security, requirements; `docs/PRODUCT-TEXT.md`
  (listing copy in English and German).
- CI: macOS job (bash 3.2, BSD tools).
- Host adapter `parachute-host.sh opencode` for the `context` (usage and resume card, throttled) and `compact` events. Plain-text output, fail-open. Covered by the host adapter tests.

### Fixed

- After a Claude Code compaction the watcher no longer reads the pre-compaction
  usage and asks for a second handoff: a `compact_boundary` record now makes
  earlier usage stale, like the Codex, Pi and agy compaction records.
- `output_dir` must be a relative path inside the project (letters, digits, `.`,
  `_`, `-`, `/`, no `..`). A cloned repository's `.parachute/config.json` could
  make the snapshot write outside the project and put free text into the
  directive the model reads. The snapshot also refuses an output path that runs
  through a symlink, and the resume card reads only regular files inside the project.
- Marker files live in a private per-user directory
  (`$TMPDIR/context-parachute-<uid>`, mode 0700, tightened if it exists); a
  symlinked or foreign directory is refused. The old shared `/tmp/context-parachute` could be pre-created by
  another local user.
- The installers replace `settings.json` and the other hosts' config files
  atomically at the symlink target, so a symlinked file (dotfiles managers) and
  its mode survive. A run that changes nothing keeps no backup.
- `uninstall.sh` also removes entries of a moved or deleted clone (their script
  is gone, so they failed on every prompt) and drops an empty `hooks` object.
- The resume card also finds artifacts written from a subdirectory session, and
  labels the injected file content as notes, not instructions.
- `install-host.sh pi` uses `~/.pi/agent` again and `~/.omp/agent` only when that
  is the one that exists.
- Watcher reads `autoCompactWindow` from `settings.json` as the window fallback (after `CLAUDE_CODE_AUTO_COMPACT_WINDOW`). Before, a lowered window made Claude Code compact at ~21% of 1M while the 65% threshold (650k) never fired.
- Messages report tokens instead of a percentage when the window is the auto-compact window. The statusline gauge counts the model window (1M), so the same 356k tokens read as "71%" in the watcher and "35%" in the gauge. The window source is tracked explicitly and the message names the parachute trigger in tokens. Trigger logic is unchanged.

### Changed

- The skill tells the model never to write secrets into handoff artifacts.
- License unchanged (MIT); the copyright holder in LICENSE is "André Semek (erdlabs)".
- README and `AGENTS.md` corrected and cleaned for a public audience (marker
  re-arming, 1M sessions, config key names, no machine-specific paths).

## [1.4.1] - 2026-10-20

### Fixed

- `install-host.sh agy --uninstall` keeps the `context-parachute` entry when it points
  at another clone.
- The Pi extension no longer writes a `.compacted` marker nothing reads.

## [1.4.0] - 2026-10-20

### Added

- Other tools: `install-host.sh <codex|pi|gemini|cursor|agy|all> [--uninstall|--doctor]`
  registers the watcher, PreCompact snapshot and resume card with Codex, Pi, Gemini CLI,
  Cursor and agy (backups before editing foreign configs; Codex needs a one-time `/hooks` trust).
- `hooks/parachute-host.sh`: shim for Gemini CLI, agy and Cursor that normalises each host's
  payload and response dialect and leaves a `.compacted` marker so the next prompt injects the resume card.
- `integrations/pi/context-parachute.ts`: Pi extension (live smoke test: `tests/pi-extension-smoke.sh`).
- `parachute_last_usage` reads Claude Code, Codex rollout, Pi, Gemini, agy and adapter
  transcripts, and invalidates usage recorded before a compaction record.
- `PARACHUTE_HOST`, `PARACHUTE_CONTEXT_WINDOW`, `PARACHUTE_GEMINI_WINDOW`, `PARACHUTE_AGY_WINDOW`.
- `parachute-resume.sh --tool NAME` picks `continue-NAME.md`, then `continue.md`, then `HANDOFF.md`.

### Changed

- Window precedence: config > `PARACHUTE_CONTEXT_WINDOW` > `CLAUDE_CODE_AUTO_COMPACT_WINDOW` >
  window from the transcript > 200000.
- The directive says "read and follow skill/SKILL.md" for hosts other than Claude Code.

## [1.3.2] - 2026-10-20

### Fixed

- The installer accepts a skill link that resolves to this clone through another
  symlink (managed skill libraries), instead of aborting with "skill link points
  elsewhere".

## [1.3.1] - 2026-10-20

Follow-ups from the v1.3.0 review gate.

### Fixed

- An invalid `output_dir` in `parachute.json` is ignored with a `WARN:` on stderr
  again (the 1.3.0 refactor into the shared helper had dropped the warning).
- The tests-before-commit helper exempts the tag-consistency failure only when the
  suite finished (printed its `Results:` line); a timeout or crash now blocks.

## [1.3.0] - 2026-10-20

### Added

- `hooks/parachute-resume.sh` and `./install.sh --with-resume`: a `SessionStart`
  hook (matcher `compact`) that re-injects one bounded handoff card after an
  auto-compaction. Other session sources are ignored, so nothing is injected twice.
- Requested-vs-saved reminder: when the handoff directive was sent and `HANDOFF.md`
  stayed untouched for `PARACHUTE_REMIND_AFTER` seconds (120), the watcher sends one
  reminder per compaction cycle.
- `--doctor` reports the optional resume hook and warns when `HANDOFF.md` exceeds
  40 KB.

### Changed

- Window auto-grow: with no configured window, observed tokens above the 200000
  default switch the check to a 1000000 window (with a stderr notice) instead of
  reporting more than 100 %. An explicit window is never overridden.

### Fixed

- `uninstall.sh` also removes the resume hook registration.

## [1.2.1] - 2026-10-20

Fixes for three non-blocking findings of the v1.2.0 review gate.

### Fixed

- `--doctor` no longer lets `CLAUDE_CODE_AUTO_COMPACT_WINDOW` override an
  explicitly configured `context_window` of 200000; it now follows the same
  precedence as the watcher (config first, env second).
- `--doctor` resolves the quoted hook path, so an install path containing
  spaces is no longer reported as an unreadable script.
- The local git exclude for `emergency.md` is now `**/<output_dir>/emergency.md`
  instead of a root-anchored pattern, so snapshots written for a project
  directory below the repository root stay out of `git status` as well.

## [1.2.0] - 2026-10-20

Feature release from a review of four weeks of real sessions (99 sessions, 33
auto-compactions, 0 manual) plus similar tools and open Claude Code issues. Two
independent second opinions (Codex, DeepSeek) agreed on the scope; statusline
bridge, semantic snapshots, redaction, adapters and a Stop-hook handoff were
deliberately left out.

### Added

- **`./install.sh --doctor`** — read-only health check. Reports whether the
  watcher and PreCompact hooks are registered *and* their script is readable,
  the effective context window, and whether the last auto-compaction happened
  far below the configured window (the watcher would then stay silent). Exits 1
  only when a required hook is missing. Motivation: the watcher was absent from
  one machine's `settings.json` for three weeks with no visible symptom.
- **Re-arm after compaction.** PreCompact (auto and manual) clears the session's
  fired and advisory markers, so the 50/70/85% advisories and the handoff
  directive fire again instead of staying silent for the rest of the session.
- **Compaction log** at `${XDG_STATE_HOME:-~/.local/state}/context-parachute/compactions.log`
  (`epoch, session, trigger, tokens`, bounded to 500 lines); read by `--doctor`.
- **PostToolUse mode.** The watcher also works as a `PostToolUse` hook (output
  wrapped as `additionalContext`, one check per 30 s per session, tune with
  `PARACHUTE_TICK_SECONDS`) for long unattended tool loops where no prompt
  arrives. Opt-in: `./install.sh --with-posttool`.
- **`CLAUDE_CODE_AUTO_COMPACT_WINDOW`** is used as the context window when
  `context_window` is not configured.
- `hooks/parachute-lib.sh`: transcript token measurement shared by both hooks.

### Changed

- `emergency.md` is added to the repository's local `.git/info/exclude`, so
  unattended runs no longer leave untracked files in `git status`.

### Fixed

- **The UserPromptSubmit watcher died on every prompt when `parachute.json`
  omitted `output_dir`** — the documented, most common config shape
  (`{"threshold_percent":65,"context_window":1000000}`). `load_config` ended on
  `[[ -n "$o" ]] && OUTPUT_DIR="$o"`; with `o` empty that test is false, a bash
  function returns the status of its last command, and under `set -e` the
  failing call killed the hook at the call site. Effect: exit 1 with no stderr
  on every single prompt, and the watcher never reached the threshold check, so
  **no advisory and no parachute ever fired** for affected configs — the
  feature was silently inert while the host agent showed only "Failed with
  non-blocking status code: No stderr output". `load_config` now returns 0
  explicitly. The profile test that should have caught this asserted empty
  stdout only, which a crash satisfies just as well as being below threshold;
  it now asserts the exit code, and four regression cases cover configs
  without `output_dir` including one that must still fire the parachute.

- Manual/exported skills now carry `metadata.version` instead of reading an
  unrelated working project's `VERSION`; prevents missing or incorrect handoff
  provenance. Tests require the bundled version to match the canonical release.
- Partial assistant records without usable usage no longer hide the latest valid
  context measurement. Unsafe session identifiers and invalid config values are
  rejected with fail-open warnings; hooks honor the event's working directory.
- Every automatic PreCompact saves an atomic mechanical snapshot, even after the
  watcher fires. A fired marker never proved that a semantic handoff completed.
  Removed the unsupported PreCompact model prompt and corresponding guarantee.
- Installer quotes paths, migrates legacy registrations without duplicating them,
  applies five-second timeouts, honors `CLAUDE_CONFIG_DIR`, and refuses conflicting
  skill paths before editing settings. Unique backups cannot collide in a second.
- Uninstall preserves unrelated handlers sharing a hook block and foreign skill
  symlinks. Settings temporary files live beside the destination.

### Changed

- Context advisories prioritize saving the handoff before compaction, preserve
  task continuity, and no longer present input tokens as subscription billing or
  mandate an external delegation command.
- Added current recovery-contract documentation and a sourced comparison of
  related tools. Removed outdated exclusivity and lossless-recovery claims.

## [1.1.0] - 2026-08-29

Feature release: escalating context-cost warnings below the parachute threshold,
plus a test-isolation bugfix the previous release had already flagged as a risk.

### Added

- **Escalating context-cost advisories (50/70/85%).** Measured 2026-08-29: four
  parallel sessions sat at 67%, 67%, 93%, and 99% of a 1M window and together
  burned ~1 billion tokens/hour in cache reads alone — the watcher's single
  one-shot warning at 75% had already fired and did not help, because (a) one
  fired-marker per session meant exactly one warning ever, and (b) the message
  never stated what a turn actually costs. `parachute-watch.sh` now emits three
  advisory stages (50/70/85%), each with its own per-stage marker so ignoring
  the first warning doesn't buy silence for the rest of the session, and each
  states the per-turn token cost and an hourly estimate. At 85% the wording
  becomes a hard stop (**STOP AND COMPACT NOW**) rather than a suggestion. The
  parachute threshold and its one-shot marker are unchanged.
- Picks the *highest* stage reached on first observation, not the first match —
  a session already at 90% gets the 85%-tier message, not the mildest one.

### Fixed

- **85% wording preferred `/compact` over closing-and-reopening the session.**
  A restart re-pays ~80k tokens of system prompt; measured 2026-08-29, daily
  token volume tracks session *count* (15 sessions → 1.15Bn, 48 → 3.80Bn) with
  per-session cost flat, so offering "finish and close" as an equal alternative
  to compacting pointed at the more expensive option.
- **Test suite silently depended on the host's ambient `~/.claude/parachute.json`.**
  `run_watch`/`run_precompact` never isolated `HOME`, only `TMPDIR` — on a
  machine configured for 1M-context sessions (`context_window: 1000000`,
  a config this same README recommends), every threshold/WARN fixture computed
  against the wrong window and 6 of 32 tests failed with no code change at
  fault. Flagged as a known risk in `HANDOFF.md` on 2026-08-28 ("if this
  machine's global config is ever set to `context_window: 1000000` ... the
  threshold/WARN tests will break against real ambient state"); confirmed live
  2026-08-29 while auditing the repo. Fixed by isolating `HOME` to a scratch
  directory for every watcher/precompact invocation in the test runner, same
  pattern already used for the installer tests. Two of the newly-passing
  fixtures (`at-79`, `cache-heavy`) also needed their assertions updated: 79%
  now legitimately fires the 70% advisory added above, so "fully silent" was
  no longer the correct expectation.
- Added fixtures and 9 new assertions covering the escalation stages
  themselves (mildest/mid/hard-stop wording, per-stage marker suppression,
  highest-stage-wins). Full suite: **50 passed, 0 failed**.

## [1.0.2] - 2026-07-21

Bugfix release: a confirmed live Read-before-Write race on repos with a prior
`/parachute` run.

### Fixed

- **Read-before-Write race on re-run.** On a second `/parachute` in the same
  repo, `continue.md`/`continue-claude.md` already exist; the skill would Read
  and Write them in the same batched tool-call turn, and the harness's
  read-tracking doesn't carry into a same-turn Write, so the Write errored
  with "File has not been read yet." `skill/SKILL.md` now requires Read and
  Write of the same file to happen in separate, sequential steps, per file,
  immediately before that file's own Write.

## [1.0.1] - 2026-07-09

Bugfix release: a confirmed live misfire on 1M-context sessions, plus a
portability fix so the watcher runs on macOS/BSD.

### Fixed

- **1M-context misfire.** `context_window` defaults to `200000`; on a 1M-context
  session (e.g. Opus `[1m]`) the parachute fired at ~16% actual fill instead of
  80%. No reliable auto-detection signal exists (model string lacks `[1m]`;
  inferring from observed tokens is circular at the threshold), so the fix is a
  documented per-project `context_window: 1000000` override
  (`.parachute/config.json`), plus a one-line `WARN:` to stderr when the default
  window is left in place and observed tokens already exceed it. The trigger
  decision itself is unchanged — this is a visibility nudge, not new logic.
- **macOS/BSD portability.** `parachute-watch.sh` used `tac` (GNU-only) to
  reverse-read the transcript tail. Replaced with `tail -n 500 … | tail -n 1`
  (take the last match instead of reversing to take the first) — POSIX-portable,
  same 500-line window, byte-identical result on all fixtures.

## [1.0.0] - 2026-07-09

First tagged release. The system was already built and in daily use; this release
adds versioning, a changelog, and artifact provenance stamping.

### Added

- **Auto-eject session handoff.** `UserPromptSubmit` watcher (`parachute-watch.sh`)
  reads the transcript, computes context usage as a percent of the window from the
  last assistant message's token totals, and injects a one-shot directive when it
  crosses the threshold (default 80%). A per-session fired-marker prevents nagging.
- **PreCompact fallback** (`parachute-precompact.sh`). On auto-compaction with no
  prior fire — a single huge turn, or a long autonomous run with no user prompts —
  injects an emergency brain-dump prompt and writes a bash-only git snapshot to
  `.parachute/emergency.md`, so raw state survives even if the model produces nothing.
- **Cross-agent artifacts.** `HANDOFF.md` (repo root), `.parachute/continue.md`
  (generic paste prompt), `.parachute/continue-claude.md` (fresh Claude session),
  and a marker-delimited `AGENTS.md` block for zero-paste pickup by Codex / OpenCode.
- **Idempotent installer/uninstaller.** Appends two hook blocks to
  `~/.claude/settings.json` without clobbering existing hooks, backs up first,
  symlinks the skill, seeds `~/.claude/parachute.json`. Uninstall reverses
  everything except the user-owned config.
- **Config.** Global `~/.claude/parachute.json` with optional per-project override
  at `.parachute/config.json`; invalid config warns to stderr and falls back to
  defaults (never a silent failure).
- **Provenance.** Generated artifacts and the emergency snapshot are stamped with
  the producing version, read fail-open from the `VERSION` file (missing/unreadable
  → `unknown`, never an error).
- **Test suite** (`tests/run-tests.sh`): threshold matrix, token-sum correctness
  (cache / sidechain / corrupt handling), fail-open paths, PreCompact fallback,
  installer idempotency, version consistency, and shellcheck on every shipped script.

### Notes

- v1 limitation: `UserPromptSubmit` only fires on user input; the PreCompact
  fallback covers the autonomous-run gap rather than preventing it.

[Unreleased]: https://github.com/DnaMes/context-parachute/compare/v1.1.0...HEAD
[1.0.0]: https://github.com/DnaMes/context-parachute/releases/tag/v1.0.0
