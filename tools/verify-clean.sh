#!/usr/bin/env bash
set -euo pipefail

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Resolve the absolute repo root, committed HEAD, and a DVC executable before
# HOME is isolated (the per-machine venv fallback lives under the real HOME).
root="$(git rev-parse --show-toplevel)"
root="$(python3 -c 'import os,sys; print(os.path.abspath(sys.argv[1]))' "$root")"
head="$(git -C "$root" rev-parse HEAD)"
dvc_bin="$(command -v dvc || true)"
if [ ! -x "$dvc_bin" ]; then dvc_bin="$HOME/.cache/phoenix/dvc-venv/bin/dvc"; fi
[ -x "$dvc_bin" ] || { echo 'dvc not installed; see CLAUDE.md' >&2; exit 1; }
dvc_bin="$(python3 -c 'import os,sys; print(os.path.abspath(sys.argv[1]))' "$dvc_bin")"

# Query the cache from the source repo (checked assignment), then normalize
# to absolute against the root: handles both the relative .dvc/cache output
# and an already-absolute shared cache identically.
cache_value="$(cd "$root" && "$dvc_bin" cache dir)"
[ -n "$cache_value" ] || { echo 'DVC cache path is empty' >&2; exit 1; }
parent_cache="$(python3 -c 'import os,sys; print(os.path.abspath(os.path.join(sys.argv[1],sys.argv[2])))' "$root" "$cache_value")"
[ -d "$parent_cache" ] || { echo "DVC cache missing: $parent_cache; restore committed assets first" >&2; exit 1; }

# Godot resolves user:// saves/settings under HOME, and DVC reads global config
# there: isolate both before entering the temp clone so the suite never reads
# or writes the real player files or caller DVC config.
export HOME="$tmp/home"
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME
mkdir -p "$HOME"

# Disposable committed-HEAD clone: never copies uncommitted files or the
# developer's .dvc/config.local into what gets tested.
git clone --shared --no-checkout "$root" "$tmp/repo"
git -C "$tmp/repo" checkout --detach "$head"

# Fail-closed tracked-binary guard (stdlib python3 only, no DVC dependency):
# any tracked media binary under assets/ in committed HEAD fails the run.
(
  cd "$tmp/repo"
  python3 - <<'PYEOF'
import subprocess
import sys

MEDIA_EXTENSIONS = {
    ".png", ".webp", ".wav", ".ttf", ".otf", ".ogg", ".mp3", ".m4a",
    ".jpg", ".jpeg", ".gif", ".flac", ".bmp", ".tif", ".tiff", ".avif",
    ".mp4", ".webm", ".glb",
}
try:
    out = subprocess.check_output(["git", "ls-files", "-z", "--", "assets/"])
except (OSError, subprocess.CalledProcessError) as exc:
    print(f"tracked-binary guard: git ls-files failed: {exc}", file=sys.stderr)
    sys.exit(1)
paths = [p for p in out.decode("utf-8", "surrogateescape").split("\0") if p]
bad = [p for p in paths if any(p.lower().endswith(ext) for ext in MEDIA_EXTENSIONS)]
if bad:
    print("tracked-binary guard: binaries tracked under assets/ (use DVC instead):", file=sys.stderr)
    for path in bad:
        print(f"  {path}", file=sys.stderr)
    sys.exit(1)
PYEOF
)

# Restore committed assets from the parent cache only: no Drive pull, no GC,
# never the caller's local config. Default reflink/copy cache type is kept.
(cd "$tmp/repo" && "$dvc_bin" cache dir --local "$parent_cache")
if ! (cd "$tmp/repo" && "$dvc_bin" checkout); then
  echo "DVC checkout failed; required objects may be missing from cache: $parent_cache. Fetch the committed revision (see CLAUDE.md) and retry." >&2
  exit 1
fi
status_json="$(cd "$tmp/repo" && "$dvc_bin" status --json)"
[ "$status_json" = "{}" ] || { echo "DVC status is not clean after checkout: $status_json" >&2; exit 1; }
# DVC trusts a cache object at its MD5 path, so status can stay {} over
# wrong bytes; verify every materialized file against its pointer instead.
(cd "$tmp/repo" && python3 tools/check_dvc_hashes.py) || { echo "DVC hash check failed in clean clone; parent cache objects do not match committed pointers (see CLAUDE.md)." >&2; exit 1; }

(
  cd "$tmp/repo"
  # GUT v9.7.1, fetched by pinned commit over git (tarball downloads are
  # refused in cloud sessions; the commit hash is the integrity check).
  gut_sha=aeb5d4f3f7f0a6c9b5e178876d6c99b791fda605
  git init -q "$tmp/gut"
  git -C "$tmp/gut" remote add origin https://github.com/bitwes/Gut
  GIT_TERMINAL_PROMPT=0 git -C "$tmp/gut" fetch -q --depth 1 --no-tags origin "$gut_sha"
  [ "$(git -C "$tmp/gut" rev-parse FETCH_HEAD)" = "$gut_sha" ] || { echo "GUT pin mismatch" >&2; exit 1; }
  GIT_LFS_SKIP_SMUDGE=1 git -C "$tmp/gut" checkout -q "$gut_sha"
  mkdir -p addons
  cp -R "$tmp/gut/addons/gut" addons/gut
  godot --headless --path . --editor --quit
  godot --headless --path . -s addons/gut/gut_cmdln.gd \
    -gdir=res://tests/unit,res://tests/integration -gexit
  godot --headless --path . --script res://tests/headless/project_smoke.gd
  godot --headless --path . --script res://tests/headless/world_math_smoke.gd
  godot --headless --path . --script res://tests/headless/terrain_stamp_smoke.gd
  godot --headless --path . --script res://tests/headless/world_shell_smoke.gd
  python3 tools/check_audio_sources.py
)
