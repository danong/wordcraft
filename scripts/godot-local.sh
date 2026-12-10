#!/usr/bin/env bash
set -euo pipefail

godot="$1"
shift
project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
original_data="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_DATA_HOME="$project_dir/build/xdg/data"
export XDG_CONFIG_HOME="$project_dir/build/xdg/config"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME"
touch "$project_dir/build/.gdignore"

if [[ " $* " == *" --export-release "* ]]; then
    version="$("$godot" --version | cut -d. -f1-4)"
    relative="godot/export_templates/$version"
    destination="$XDG_DATA_HOME/$relative"
    template=web_nothreads_release.zip
    if [[ ! -r "$destination/$template" ]]; then
        for source in "$original_data/$relative" "$HOME/.local/share/$relative"; do
            if [[ -r "$source/$template" ]]; then
                mkdir -p "$destination"
                ln -sfn "$source/$template" "$destination/$template"
                break
            fi
        done
    fi
    if [[ ! -r "$destination/$template" ]]; then
        printf 'Missing Godot %s template: %s/%s\n' "$version" "$original_data/$relative" "$template" >&2
        exit 1
    fi
fi

if [[ "${1:-}" != --headless ]]; then
    exec "$godot" "$@"
fi

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
status=0
runner=()
if [[ " $* " == *" --script "* ]]; then
    # Bound hanging scripts on systems with GNU coreutils.
    if command -v timeout >/dev/null; then runner=(timeout --kill-after=5s 60s); fi
fi
"${runner[@]}" "$godot" "$@" >"$log" 2>&1 || status=$?
if ((status == 124)); then
    printf 'Godot test exceeded 60 seconds: %s\n' "$*" >&2
fi

errors='^(ERROR:|SCRIPT ERROR:|Parse Error:)'
if [[ " $* " == *" --import "* || " $* " == *" --export-release "* ]]; then
    # The headless editor tries to open optional LSP and debugger sockets.
    # Restricted environments can deny those sockets while import/export succeeds.
    expected='^ERROR: Condition "(_sock == -1|err != OK)" is true. Returning: (FAILED|ERR_CANT_CREATE)$'
else
    expected='^$'
fi
if ((status != 0)) || grep -E "$errors" "$log" | grep -vE "$expected" >/dev/null; then
    cat "$log" >&2
    if ((status == 0)); then status=1; fi
    exit "$status"
fi
