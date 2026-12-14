#!/bin/bash
# context-parachute — install the watcher into hosts other than Claude Code.
#
# USAGE: ./install-host.sh [--uninstall|--doctor] <codex|pi|gemini|cursor|agy|opencode|all>...
#
#   codex   ~/.codex/hooks.json        core hooks directly (same payload as Claude Code)
#   pi      ~/.omp/agent/extensions/   symlink to integrations/pi/context-parachute.ts (omp runtime)
#   gemini  ~/.gemini/settings.json    parachute-host.sh gemini <event>
#   cursor  ~/.cursor/hooks.json       parachute-host.sh cursor <event>
#   agy     ~/.gemini/config/hooks.json  named entry "context-parachute" (passive hook only)
#   opencode ~/.config/opencode/plugins/  symlink to integrations/opencode/context-parachute.ts (V2 plugin)
#
# `all` means every host that is present on this machine. Foreign config files are
# edited by appending our entries only (idempotent) and backed up first. Codex
# additionally needs a one-time trust review: run `/hooks` in Codex.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="install"
HOSTS=()

# shellcheck source=hooks/parachute-lib.sh
source "${REPO_DIR}/hooks/parachute-lib.sh" || { printf 'ERROR: cannot load hooks/parachute-lib.sh\n' >&2; exit 1; }
err() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }
info() { printf '%s\n' "$1"; }

for arg in "$@"; do
    case "$arg" in
        --uninstall) MODE="uninstall" ;;
        --doctor) MODE="doctor" ;;
        codex|pi|gemini|cursor|agy|opencode) HOSTS+=("$arg") ;;
        all) HOSTS+=(codex pi gemini cursor agy opencode) ;;
        *) err "unknown argument: $arg (usage: $0 [--uninstall|--doctor] <codex|pi|gemini|cursor|agy|opencode|all>...)" ;;
    esac
done
(( ${#HOSTS[@]} )) || err "no host given (codex, pi, gemini, cursor, agy, opencode or all)"
command -v jq >/dev/null 2>&1 || err "jq is required but not found."

CODEX_FILE="${CODEX_HOME:-${HOME}/.codex}/hooks.json"
GEMINI_FILE="${HOME}/.gemini/settings.json"
CURSOR_FILE="${HOME}/.cursor/hooks.json"
AGY_FILE="${HOME}/.gemini/config/hooks.json"
# Pi keeps its agent dir in ~/.pi/agent; the omp distribution uses ~/.omp/agent.
PI_AGENT_DIR="${HOME}/.pi/agent"
[[ ! -d "${HOME}/.omp/agent" || -d "$PI_AGENT_DIR" ]] || PI_AGENT_DIR="${HOME}/.omp/agent"
PI_DIR="${PI_CODING_AGENT_DIR:-${PI_AGENT_DIR}}/extensions"
PI_LINK="${PI_DIR}/context-parachute.ts"
PI_SRC="${REPO_DIR}/integrations/pi/context-parachute.ts"
# OpenCode loads every .ts/.js file in the "plugins" dir of its config directory; no opencode.json entry.
OC_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}/opencode"
OC_LINK="${OC_DIR}/plugins/context-parachute.ts"
OC_SRC="${REPO_DIR}/integrations/opencode/context-parachute.ts"

# Claude Code passes command strings through sh -c: quote paths for that boundary.
q() { printf '%s' "$1" | jq -Rrs @sh; }
WATCH_CMD="bash $(q "${REPO_DIR}/hooks/parachute-watch.sh")"
PRECOMPACT_CMD="bash $(q "${REPO_DIR}/hooks/parachute-precompact.sh")"
RESUME_CMD="bash $(q "${REPO_DIR}/hooks/parachute-resume.sh") --tool codex"
HOST_CMD="bash $(q "${REPO_DIR}/hooks/parachute-host.sh")"
MATCH="${REPO_DIR}/hooks/parachute-"
PHYS_HOOKS="$(CDPATH='' cd -P -- "${REPO_DIR}/hooks" && pwd)"

# Script paths in a hooks file: @sh-quoted arguments (decoded, so spaces survive) and bare paths.
read -r -d '' SCRIPT_PATHS_JQ <<'JQ' || true
[.. | objects | .command? | strings
  | ((scan("'((?:[^']|'\\\\'')*)'") | .[0] | gsub("'\\\\''"; "'")),
     (scan("(?:^|\\s)(/[^\\s'\"]+/hooks/parachute-[a-z]+\\.sh)") | .[0]))
  | select(test("/hooks/parachute-[a-z]+\\.sh$"))] | unique[]
JQ

# matches FILE -> JSON array of command prefixes that mean "this clone": our own path plus every
# other path in FILE whose hooks directory resolves to the same place (a symlinked clone, #6).
# A prefix as written in a command: raw (bare paths) and @sh-quoted without the closing quote
# (a path holding an apostrophe is stored as '...'\''...').
prefix_forms() { local e; e="$(q "$1")"; printf '%s\n%s\n' "$1" "${e%\'}"; }

matches() {
    local p d
    {
        prefix_forms "$MATCH"
        if [[ -f "$1" ]]; then
            jq -r "$SCRIPT_PATHS_JQ" "$1" 2>/dev/null | while IFS= read -r p; do
                d="${p%/parachute-*}"
                if [[ -d "$d" && "$(CDPATH='' cd -P -- "$d" 2>/dev/null && pwd)" == "$PHYS_HOOKS" ]]; then prefix_forms "${d}/parachute-"; fi
            done
        fi
    } | jq -R . | jq -sc 'unique'
}

# Remove every entry whose command points into this clone (flat or grouped form); $ms from matches().
STRIP='if (.hooks | type) == "object" then
  .hooks |= (with_entries(
      if (.value | type) == "array" then
        .value |= map(
          if (type == "object") and has("hooks") then (.hooks |= map(select((.command // "") as $c | any($ms[]; . as $x | $c | contains($x)) | not))) | select(.hooks | length > 0)
          elif type == "object" then select((.command // "") as $c | any($ms[]; . as $x | $c | contains($x)) | not)
          else . end)
      else . end)
    | with_entries(select((.value | type) != "array" or (.value | length) > 0)))
  else . end'

# apply_json FILE INIT ADD_FILTER [JQ_ARGS...]: strip our entries, then (install) add ours.
apply_json() {
    local file="$1" init="$2" add="$3"; shift 3
    local old new nf filter="$STRIP"
    if [[ ! -f "$file" ]]; then
        [[ "$MODE" == "install" ]] || return 0
        mkdir -p -- "$(dirname "$file")"
        printf '%s\n' "$init" > "$file"
    fi
    jq empty "$file" 2>/dev/null || err "${file} is not valid JSON; aborting."
    [[ "$MODE" == "install" ]] && filter="${STRIP} | ${add}"
    old="$(jq -S . "$file")"
    new="$(jq --arg m "$MATCH" --argjson ms "$(matches "$file")" "$@" "$filter" "$file")" || err "jq failed while editing ${file}"
    [[ "$(printf '%s' "$new" | jq -S .)" == "$old" ]] && { info "unchanged ${file}"; return 0; }
    cp -- "$file" "$(mktemp "${file}.bak.XXXXXXXX")"
    nf="$(mktemp)" && printf '%s\n' "$new" > "$nf" && parachute_replace_file "$nf" "$file" \
        || { rm -f -- "${nf:-}"; err "could not write ${file}; restore from the .bak next to it"; }
    jq empty "$file" 2>/dev/null || err "${file} became invalid; restore from the .bak next to it"
    info "updated ${file}"
}

count_ours() { # FILE -> number of our commands registered
    [[ -f "$1" ]] || { printf '0'; return 0; }
    jq --argjson ms "$(matches "$1")" '[.. | objects | select(has("command")) | .command | strings | select(. as $c | any($ms[]; . as $x | $c | contains($x)))] | length' "$1" 2>/dev/null || printf '0'
}

doctor_json() { # LABEL FILE EXPECTED
    local n; n="$(count_ours "$2")"
    if (( n >= $3 )); then info "ok    $1: ${n} hook command(s) registered in $2"
    elif (( n > 0 )); then info "FAIL  $1: only ${n} of $3 hook commands registered in $2 (run ./install-host.sh $1)"
    else info "FAIL  $1: not registered in $2 (run ./install-host.sh $1)"; fi
}

present() { # HOST -> 0 if the host exists on this machine
    case "$1" in
        codex) [[ -d "$(dirname "$CODEX_FILE")" ]] ;;
        pi) [[ -d "$(dirname "$PI_DIR")" ]] ;;
        gemini) [[ -d "${HOME}/.gemini" ]] ;;
        cursor) [[ -d "${HOME}/.cursor" ]] ;;
        agy) [[ -d "${HOME}/.gemini/config" ]] ;;
        opencode) [[ -d "$OC_DIR" ]] ;;
    esac
}

# link_host HOST LINK SRC: hosts that load a file from an extension dir get a symlink to the repo file.
link_host() {
    local host="$1" link="$2" src="$3"
    case "$MODE" in
        install)
            [[ -f "$src" ]] || err "missing ${src}"
            mkdir -p -- "$(dirname "$link")"
            if [[ -L "$link" && "$(readlink -f "$link")" == "$(readlink -f "$src")" ]]; then info "unchanged ${link}"
            elif [[ -e "$link" || -L "$link" ]]; then err "${link} exists and is not this clone's extension; leaving it alone"
            else ln -s "$src" "$link"; info "linked ${link}"; fi ;;
        uninstall)
            if [[ -L "$link" && "$(readlink -f "$link")" == "$(readlink -f "$src")" ]]; then rm -- "$link"; info "removed ${link}"
            else info "unchanged ${link}"; fi ;;
        doctor)
            if [[ -L "$link" && "$(readlink -f "$link")" == "$(readlink -f "$src")" ]]; then info "ok    ${host}: extension linked at ${link}"
            else info "FAIL  ${host}: extension not linked (run ./install-host.sh ${host})"; fi ;;
    esac
}

do_host() {
    local h="$1"
    case "$h" in
        codex)
            case "$MODE" in
                doctor) doctor_json codex "$CODEX_FILE" 4
                    info "info  codex: hooks must be trusted once via /hooks (hash is stored in config.toml; not forgeable)" ;;
                *) apply_json "$CODEX_FILE" '{"hooks":{}}' '
                    .hooks = (.hooks // {})
                    | .hooks.UserPromptSubmit += [{hooks:[{type:"command", command:$w, timeout:5}]}]
                    | .hooks.PostToolUse += [{hooks:[{type:"command", command:$w, timeout:5}]}]
                    | .hooks.PreCompact += [{hooks:[{type:"command", command:$p, timeout:5}]}]
                    | .hooks.SessionStart += [{matcher:"compact", hooks:[{type:"command", command:$r, timeout:5}]}]' \
                    --arg w "PARACHUTE_HOST=codex ${WATCH_CMD}" --arg p "PARACHUTE_HOST=codex ${PRECOMPACT_CMD}" \
                    --arg r "PARACHUTE_HOST=codex ${RESUME_CMD}"
                    [[ "$MODE" != install ]] || info "NEXT  codex: open Codex and run /hooks to trust the 4 context-parachute hooks (one-time)" ;;
            esac ;;
        gemini)
            case "$MODE" in
                doctor) doctor_json gemini "$GEMINI_FILE" 3 ;;
                *) apply_json "$GEMINI_FILE" '{}' '
                    .hooks = (.hooks // {})
                    | .hooks.BeforeAgent += [{hooks:[{type:"command", name:"context-parachute", command:($c + " BeforeAgent"), timeout:5000}]}]
                    | .hooks.AfterTool += [{hooks:[{type:"command", name:"context-parachute", command:($c + " AfterTool"), timeout:5000}]}]
                    | .hooks.PreCompress += [{hooks:[{type:"command", name:"context-parachute", command:($c + " PreCompress"), timeout:5000}]}]' \
                    --arg c "${HOST_CMD} gemini" ;;
            esac ;;
        cursor)
            case "$MODE" in
                doctor) doctor_json cursor "$CURSOR_FILE" 4 ;;
                *) apply_json "$CURSOR_FILE" '{"version":1,"hooks":{}}' '
                    .version = (.version // 1) | .hooks = (.hooks // {})
                    | .hooks.beforeSubmitPrompt += [{command:($c + " beforeSubmitPrompt"), timeout:5}]
                    | .hooks.postToolUse += [{command:($c + " postToolUse"), timeout:5}]
                    | .hooks.afterAgentResponse += [{command:($c + " afterAgentResponse"), timeout:5}]
                    | .hooks.preCompact += [{command:($c + " preCompact"), timeout:5}]' \
                    --arg c "${HOST_CMD} cursor" ;;
            esac ;;
        agy)
            # agy keeps hooks as named top-level entries, not under a "hooks" key; leave the others alone.
            case "$MODE" in
                doctor) doctor_json agy "$AGY_FILE" 1 ;;
                *)
                    if [[ "$MODE" == install ]]; then
                        apply_json_agy_install
                    else
                        apply_json_agy_uninstall
                    fi ;;
            esac ;;
        pi) link_host pi "$PI_LINK" "$PI_SRC" ;;
        opencode) link_host opencode "$OC_LINK" "$OC_SRC" ;;
    esac
}

apply_json_agy_install() {
    local file="$AGY_FILE" old new nf
    [[ -f "$file" ]] || { mkdir -p -- "$(dirname "$file")"; printf '{}\n' > "$file"; }
    jq empty "$file" 2>/dev/null || err "${file} is not valid JSON; aborting."
    old="$(jq -S . "$file")"
    new="$(jq --arg c "${HOST_CMD} agy PreInvocation" \
        '. + {"context-parachute": {enabled: true, PreInvocation: [{type: "command", command: $c, timeout: 5}]}}' "$file")" \
        || err "jq failed while editing ${file}"
    [[ "$(printf '%s' "$new" | jq -S .)" == "$old" ]] && { info "unchanged ${file}"; return 0; }
    cp -- "$file" "$(mktemp "${file}.bak.XXXXXXXX")"
    nf="$(mktemp)" && printf '%s\n' "$new" > "$nf" && parachute_replace_file "$nf" "$file" \
        || { rm -f -- "${nf:-}"; err "could not write ${file}; restore from the .bak next to it"; }
    jq empty "$file" 2>/dev/null || err "${file} became invalid; restore from the .bak next to it"
    info "updated ${file}"
}

apply_json_agy_uninstall() {
    local file="$AGY_FILE" new nf
    [[ -f "$file" ]] || return 0
    jq empty "$file" 2>/dev/null || err "${file} is not valid JSON; aborting."
    jq -e 'has("context-parachute")' "$file" >/dev/null 2>&1 || { info "unchanged ${file}"; return 0; }
    # Only remove our own entry: a clone elsewhere may own it now.
    jq -e --arg d "${REPO_DIR}/hooks/" '."context-parachute".PreInvocation[0].command | tostring | contains($d)' "$file" >/dev/null 2>&1 \
        || { info "kept ${file}: the context-parachute entry belongs to another clone"; return 0; }
    new="$(jq 'del(."context-parachute")' "$file")"
    cp -- "$file" "$(mktemp "${file}.bak.XXXXXXXX")"
    nf="$(mktemp)" && printf '%s\n' "$new" > "$nf" && parachute_replace_file "$nf" "$file" \
        || { rm -f -- "${nf:-}"; err "could not write ${file}; restore from the .bak next to it"; }
    info "updated ${file}"
}

[[ "$MODE" == doctor ]] && info "context-parachute $(head -n1 "${REPO_DIR}/VERSION" 2>/dev/null || echo unknown) — host doctor (read-only)"
for h in "${HOSTS[@]}"; do
    if ! present "$h"; then info "skip  ${h}: not found on this machine"; continue; fi
    do_host "$h"
done
