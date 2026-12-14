#!/bin/bash
# context-parachute — uninstaller.
#
# Removes the hook blocks (matched by their command paths), removes the skill
# symlink, and leaves the config file in place (so a reinstall keeps your settings).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="${CLAUDE_CONFIG_DIR:-${HOME}/.claude}"
SETTINGS="${CLAUDE_DIR}/settings.json"
SKILL_LINK="${CLAUDE_DIR}/skills/context-parachute"
LEGACY_WATCH_CMD="bash ${REPO_DIR}/hooks/parachute-watch.sh"
LEGACY_PRECOMPACT_CMD="bash ${REPO_DIR}/hooks/parachute-precompact.sh"

# shellcheck source=hooks/parachute-lib.sh
source "${REPO_DIR}/hooks/parachute-lib.sh" || { printf 'ERROR: cannot load hooks/parachute-lib.sh\n' >&2; exit 1; }
err() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }
info() { printf '%s\n' "$1"; }

command -v jq >/dev/null 2>&1 || err "jq is required but not found."
# Claude passes command strings through sh -c: quote paths for that boundary.
WATCH_CMD="bash $(printf '%s' "${REPO_DIR}/hooks/parachute-watch.sh" | jq -Rrs @sh)"
PRECOMPACT_CMD="bash $(printf '%s' "${REPO_DIR}/hooks/parachute-precompact.sh" | jq -Rrs @sh)"
RESUME_CMD="bash $(printf '%s' "${REPO_DIR}/hooks/parachute-resume.sh" | jq -Rrs @sh)"

if [[ -f "$SETTINGS" ]]; then
    jq empty "$SETTINGS" 2>/dev/null || err "${SETTINGS} is not valid JSON; aborting."
    BACKUP="$(mktemp "${SETTINGS}.bak.XXXXXXXX")"
    cp "$SETTINGS" "$BACKUP"

    # Our commands, plus entries of a moved or deleted clone: their script no
    # longer exists, so they would fail on every prompt.
    remove=("$WATCH_CMD" "$PRECOMPACT_CMD" "$RESUME_CMD" "$LEGACY_WATCH_CMD" "$LEGACY_PRECOMPACT_CMD")
    while IFS= read -r c; do
        [[ -n "$c" ]] || continue
        printf '%s\n' "${remove[@]}" | grep -qxF -- "$c" && continue
        # Only a single `bash <path>` or `bash '<path>'` invocation gets here.
        script="${c#bash }"; script="${script#\'}"; script="${script%\'}"
        [[ -e "$script" ]] || { remove+=("$c"); info "Removing a stale entry: ${c}"; }
    done < <(jq -r '[.hooks // {} | objects | .[] | arrays | .[] | objects | .hooks? | arrays | .[] | .command? | strings
        | select(test("\\Abash (\u0027/[^\u0027\\s]*\u0027|/[^\\s;&|<>`$\u0027\"*?\\[{}]+)\\z"))
        | select(test("/hooks/parachute-(watch|precompact|resume)\\.sh\u0027?\\z"))] | unique[]' "$SETTINGS")
    remove_json="$(printf '%s\n' "${remove[@]}" | jq -R . | jq -s .)"

    tmp="$(mktemp "${SETTINGS}.tmp.XXXXXXXX")"
    # Remove only those commands; users may have added siblings to the same block.
    jq --argjson rm "$remove_json" '
        if .hooks then
          .hooks |= with_entries(
            if (.value | type) != "array" then . else .value |= map(
                if any(.hooks[]?; .command as $c | $rm | index($c)) then
                    .hooks |= map(select(.command as $c | ($rm | index($c)) | not)) |
                    select(.hooks | length > 0)
                else . end
            ) end
          ) |
          .hooks |= with_entries(select((.value | type) != "array" or (.value | length > 0))) |
          if .hooks == {} then del(.hooks) else . end
        else . end
    ' "$SETTINGS" > "$tmp" || { rm -f -- "$tmp"; err "jq failed while removing hooks"; }
    if [[ "$(jq -S . "$tmp")" == "$(jq -S . "$SETTINGS")" ]]; then
        rm -f -- "$tmp"
    else
        # Atomic replace that keeps a symlinked settings.json and its mode.
        parachute_replace_file "$tmp" "$SETTINGS" || { rm -f -- "$tmp"; err "could not write ${SETTINGS}; it is unchanged or restorable from ${BACKUP}"; }
    fi
    jq empty "$SETTINGS" 2>/dev/null || err "settings.json became invalid — restore from ${BACKUP}"
    if cmp -s "$SETTINGS" "$BACKUP"; then
        rm -f -- "$BACKUP"
        info "No context-parachute hook entries found in settings.json."
    else
        info "Backed up the previous settings.json -> ${BACKUP}"
        info "Removed context-parachute hook entries."
    fi
else
    info "No settings.json found — nothing to unregister."
fi

if [[ -L "$SKILL_LINK" && "$(readlink "$SKILL_LINK")" == "${REPO_DIR}/skill" ]]; then
    rm "$SKILL_LINK"
    info "Removed skill symlink ${SKILL_LINK}"
elif [[ -e "$SKILL_LINK" || -L "$SKILL_LINK" ]]; then
    info "WARNING: ${SKILL_LINK} is not this installation's symlink — leaving it alone." >&2
fi

info "Config at ${CLAUDE_DIR}/parachute.json was kept. Remove it manually if desired."
info "context-parachute uninstalled."
