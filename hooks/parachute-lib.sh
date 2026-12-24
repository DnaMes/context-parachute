#!/bin/bash
# context-parachute — helpers shared by the hooks (sourced, never executed).

# Print "<tokens> <window> [<model>]" for the last usable usage record in the transcript
# tail (window is 0 when the transcript does not carry one; the model is only read
# from Claude Code records), or nothing.
# Tail-read only the last 500 lines; -R + fromjson? skips corrupt/truncated
# lines. Three transcript formats, told apart by record shape:
#   Claude Code  assistant record .message.usage (input + cache creation + cache
#                read); .isSidechain==true (subagent) records are ignored, and so is
#                the zero-token "<synthetic>" answer written after an API error.
#   Codex        event_msg/token_count .payload.info.last_token_usage.total_tokens
#                (input already includes cached tokens) + .model_context_window.
#   Pi           assistant message .message.usage (input + cacheRead + cacheWrite).
#   Gemini CLI   {"type":"gemini"} message .tokens.input (the API prompt token count).
#   agy          PLANNER_RESPONSE .input_tokens + .cache_read_tokens.
#   adapter      {"parachute_usage":{"t":N,"w":N}} records the Cursor adapter writes
#                (Cursor transcripts carry no usage).
# A Claude Code "compact_boundary" / Codex "compacted" / Pi "compaction" / agy
# "CHECKPOINT" record makes every earlier usage stale.
parachute_last_usage() {
    tail -n 500 "$1" 2>/dev/null \
        | jq -c -R 'fromjson? | objects' 2>/dev/null \
        | jq -s -r '
            def nat: type == "number" and . >= 0 and . == floor;
            def claude: select(.type == "assistant" and (.isSidechain != true) and (.isApiErrorMessage != true)) | .message | objects
                | select(.model != "<synthetic>")
                | (if (.model | type) == "string" and (.model | test("^[^[:space:]]+$")) then .model else null end) as $m | .usage | objects
                | select(.input_tokens | type == "number")
                | select([.input_tokens, (.cache_creation_input_tokens // 0), (.cache_read_input_tokens // 0)] | all(.[]; nat))
                | {t: (.input_tokens + (.cache_creation_input_tokens // 0) + (.cache_read_input_tokens // 0)), w: 0, m: $m};
            def codex: select(.type == "event_msg") | .payload | objects | select(.type == "token_count") | .info | objects
                | select(.last_token_usage | objects | .total_tokens | nat)
                | {t: .last_token_usage.total_tokens, w: (if (.model_context_window | nat) then .model_context_window else 0 end)};
            def pi: select(.type == "message") | .message | objects | select(.role == "assistant") | .usage | objects
                | select(.totalTokens | nat) | select([.input, (.cacheRead // 0), (.cacheWrite // 0)] | all(.[]; nat))
                | {t: (.input + (.cacheRead // 0) + (.cacheWrite // 0)), w: 0};
            def gemini: select(.type == "gemini") | .tokens | objects | select(.input | nat) | {t: .input, w: 0};
            def agy: select(.type == "PLANNER_RESPONSE") | select([.input_tokens, (.cache_read_tokens // 0)] | all(.[]; nat))
                | {t: (.input_tokens + (.cache_read_tokens // 0)), w: 0};
            def adapter: .parachute_usage | objects | select(.t | nat) | {t: .t, w: (if (.w | nat) then .w else 0 end)};
            (to_entries | map(select(.value.type == "compacted" or .value.type == "compaction" or .value.type == "CHECKPOINT"
                or (.value.type == "system" and .value.subtype == "compact_boundary")) | .key) | last // -1) as $cut
            | [to_entries[] | select(.key > $cut) | .value | try (claude, codex, pi, gemini, agy, adapter) catch empty] | last
            | select(. != null) | "\(.t) \(.w)" + (if .m then " " + .m else "" end)' 2>/dev/null \
        || true
}

# Main-chain input tokens of the last usable usage record, or nothing.
parachute_last_tokens() {
    local u
    u="$(parachute_last_usage "$1")"
    [[ -n "$u" ]] && printf '%s\n' "${u%% *}"
    return 0
}

# Modification time (epoch seconds) of a file, 0 if missing. GNU stat, then BSD.
parachute_mtime() {
    stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0
}

# jq predicate for a valid output_dir: a relative path inside the project made of
# plain characters, no "." or ".." component. WHY: .parachute/config.json arrives with
# cloned repositories (untrusted), the value becomes a write location, and it is
# quoted in the directive the model reads (no room for injected instructions).
# shellcheck disable=SC2034  # used by the hooks that source this file
# \A and \z anchor the whole string (^ and $ would match per line).
PARACHUTE_OUTDIR_OK='type == "string" and test("\\A[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*/?\\z") and (split("/") | all(.[]; . != ".." and . != "."))'

# Second, independent check of a final output_dir value in bash: the whole
# string (no newline can pass), relative, no "." or ".." component.
parachute_outdir_valid() {
    [[ "$1" =~ ^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*/?$ && "/${1}/" != *"/../"* && "/${1}/" != *"/./"* ]]
}

# Private per-user marker directory (mode 0700, owned by us, not a symlink),
# printed on success. WHY: a shared, predictable /tmp/context-parachute could be
# pre-created or symlinked by another local user.
parachute_state_dir() {
    local d
    d="${TMPDIR:-/tmp}/context-parachute-$(id -u 2>/dev/null || echo 0)"
    [[ "$d" == /* ]] || d="./${d}"  # a relative TMPDIR must never read as an option
    # shellcheck disable=SC2174  # only the deepest (our) directory must be 0700
    [[ -e "$d" || -L "$d" ]] || mkdir -p -m 700 -- "$d" 2>/dev/null || true
    [[ -d "$d" && ! -L "$d" && -O "$d" ]] || return 1
    chmod 700 "$d" 2>/dev/null || return 1  # no "--": BSD chmod rejects it; $d is absolute
    printf '%s' "$d"
}

# Succeeds when no existing component of the relative path $1 (taken from the
# current directory) is a symlink. WHY: a cloned repository can commit
# `.parachute -> /somewhere`, and the snapshot must not write through it.
parachute_no_symlink_path() {
    local p="" part parts
    IFS=/ read -r -a parts <<< "$1"
    for part in "${parts[@]}"; do
        [[ -n "$part" && "$part" != "." ]] || continue
        p="${p:+${p}/}${part}"
        [[ -L "$p" ]] && return 1
    done
    return 0
}

# Succeeds when $1 is a regular file (not a symlink) whose directory resolves
# inside directory $2. WHY: injected file content must come from the project.
parachute_file_inside() {
    local d b
    [[ -f "$1" && ! -L "$1" && -r "$1" ]] || return 1
    d="$(cd "$(dirname "$1")" 2>/dev/null && pwd -P)" || return 1
    b="$(cd "$2" 2>/dev/null && pwd -P)" || return 1
    [[ "$b" == / || "$d" == "$b" || "$d" == "$b"/* ]]
}

# Replace config file $2 with the content of file $1 atomically, keeping a
# symlinked destination (the link target is replaced) and the file mode.
# Removes $1. WHY: dotfiles managers symlink settings files, and an in-place
# write that fails half-way would leave an empty config.
parachute_replace_file() {
    local src="$1" dest="$2" link mode tmp n=0
    while [[ -L "$dest" ]] && (( n++ < 40 )); do
        link="$(readlink "$dest")" || return 1
        if [[ "$link" == /* ]]; then dest="$link"; else dest="$(dirname "$dest")/${link}"; fi
    done
    mode="$(stat -c %a "$dest" 2>/dev/null || stat -f %Lp "$dest" 2>/dev/null || echo 600)"
    tmp="$(mktemp "${dest}.tmp.XXXXXXXX")" || return 1
    if cat -- "$src" > "$tmp" && [[ -s "$tmp" ]] && chmod "$mode" "$tmp" && mv -f -- "$tmp" "$dest"; then
        rm -f -- "$src"
        return 0
    fi
    rm -f -- "$tmp"
    return 1
}

# The configured output_dir (global config, then project config), default
# ".parachute". Invalid values are ignored, like the watcher's loader does.
parachute_output_dir() {
    local out=".parachute" cfg o
    for cfg in "${CLAUDE_CONFIG_DIR:-${HOME}/.claude}/parachute.json" "$(pwd)/.parachute/config.json"; do
        [[ -r "$cfg" ]] || continue
        # -s and length == 1: a file holding several JSON documents would
        # otherwise print several values, i.e. one multi-line path.
        o="$(jq -r -s "if length == 1 and (.[0] | type == \"object\" and (.output_dir | ${PARACHUTE_OUTDIR_OK})) then .[0].output_dir else empty end" "$cfg" 2>/dev/null || true)"
        parachute_outdir_valid "$o" || o=""
        if [[ -n "$o" ]]; then
            out="$o"
        elif jq -e -s 'any(.[]; type == "object" and has("output_dir"))' "$cfg" >/dev/null 2>&1; then
            printf 'WARN: context-parachute: invalid output_dir in %s, ignoring\n' "$cfg" >&2
        fi
    done
    printf '%s' "$out"
}

# Token count from `200000`, `500k` or `1M`; prints nothing for anything else.
parachute_tokens() {
    [[ "$1" =~ ^([1-9][0-9]{0,9})([kKmM]?)$ ]] || return 0
    case "${BASH_REMATCH[2]}" in
        k|K) printf '%s\n' "$(( BASH_REMATCH[1] * 1000 ))" ;;
        m|M) printf '%s\n' "$(( BASH_REMATCH[1] * 1000000 ))" ;;
        *)   printf '%s\n' "${BASH_REMATCH[1]}" ;;
    esac
}

# The auto-compact window the user set for Claude Code, or nothing. $1 = model id.
# Same order as Claude Code: environment, then the settings files, where a size saved
# per model by /autocompact beats the general key of the same file.
# https://code.claude.com/docs/en/model-config.md#set-the-auto-compact-window
parachute_compact_window() {
    local file value
    value="$(parachute_tokens "${CLAUDE_CODE_AUTO_COMPACT_WINDOW:-}")"
    [[ -z "$value" ]] || { printf '%s\n' "$value"; return 0; }
    for file in .claude/settings.local.json .claude/settings.json "${CLAUDE_CONFIG_DIR:-${HOME}/.claude}/settings.json"; do
        [[ -r "$file" ]] || continue
        value="$(jq -r --arg m "$1" '
            [(.modelSettings | objects | .[$m, ($m | rtrimstr("[1m]"))] | objects | .autoCompactWindow), .autoCompactWindow]
            | map(values) | first // empty' "$file" 2>/dev/null || true)"
        value="$(parachute_tokens "$value")"
        [[ -z "$value" ]] || { printf '%s\n' "$value"; return 0; }
    done
    return 0
}

# Where Claude Code compacts model $1 when nobody set a window, or nothing when unknown.
# Models with a native 1M window compact near 400K (Claude Code 2.1.334 and later).
# https://code.claude.com/docs/en/model-config.md#default-auto-compact-thresholds
parachute_default_window() {
    local native='claude-((fable|mythos|opus|sonnet)-([5-9]|[1-9][0-9])|opus-4-[7-9]|haiku-(5-[5-9]|[6-9]|[1-9][0-9]))($|[^0-9])'
    [[ "$1" =~ $native ]] || return 0
    if [[ "${CLAUDE_CODE_DISABLE_1M_CONTEXT:-}" == 1 ]]; then echo 200000; else echo 400000; fi
}
