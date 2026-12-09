#!/usr/bin/env bash
# Build every generated asset under godot/asset-src/<category>/*.py.
#
# Usage:
#   ./asset-src/build_all.sh            # all categories
#   ./asset-src/build_all.sh props      # only names containing "props"
#
# Runs from godot/ and writes assets/models/<category>/<id>.glb next to the
# generators. Fails fast if any generator does not print an EXPORTED line.
set -euo pipefail

cd "$(dirname "$0")/.."

FILTER="${1:-}"

for category in props creatures citizens buildings nature; do
    dir="asset-src/$category"
    [ -d "$dir" ] || continue
    for file in "$dir"/*.py; do
        [ -e "$file" ] || continue
        id="$(basename "$file" .py)"
        case "$category/$id" in
            *"$FILTER"*) ;;
            *) continue ;;
        esac

        out="assets/models/$category/$id.glb"
        log="$(mktemp "${TMPDIR:-/tmp}/asset_build.XXXXXX")"
        if ! blender -b -P "$file" -- "$out" >"$log" 2>&1; then
            cat "$log" >&2
            rm -f "$log"
            echo "FAILED $file (blender exited non-zero)" >&2
            exit 1
        fi
        exported="$(grep -m1 '^EXPORTED' "$log" || true)"
        if [ -z "$exported" ]; then
            cat "$log" >&2
            rm -f "$log"
            echo "FAILED $file (no EXPORTED line)" >&2
            exit 1
        fi
        rm -f "$log"
        echo "$exported"
    done
done
