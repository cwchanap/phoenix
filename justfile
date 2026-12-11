# Phoenix task runner. Run `just` (no args) to list recipes.

set positional-arguments

# List available recipes (default)
default:
    @just --list

# Import assets, launch. Extra args go to Godot, e.g. `just run --headless --quit-after 5`
run *args:
    #!/usr/bin/env bash
    set -e
    dvc_bin="$(command -v dvc || true)"
    if [ ! -x "$dvc_bin" ]; then dvc_bin="$HOME/.cache/phoenix/dvc-venv/bin/dvc"; fi
    if [ ! -x "$dvc_bin" ]; then echo 'dvc not installed; see CLAUDE.md' >&2; exit 1; fi
    if ! "$dvc_bin" status -q; then echo 'DVC assets missing or out of sync; see CLAUDE.md (direct Godot launch for intentional edits)' >&2; exit 1; fi
    godot --headless --path . --import
    exec godot --path . "$@"
