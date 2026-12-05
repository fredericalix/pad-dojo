#!/bin/sh
# Scripted visual check in real LÖVE: tests/visual.sh <scenario>
#
# Copies the project to a temporary folder, rewrites t.identity to
# shmup-training-test (the owner's save, under the identity shmup-training,
# is never read, changed or deleted), installs tests/visual/driver.lua as
# main.lua (the real one becomes app_main.lua), runs LÖVE with the scenario
# name, copies the screenshots to /tmp/paddojo-shots/<scenario>/, prints their
# paths and deletes the test save folder. Exits non-zero if LÖVE reports an
# error. Set LOVE_BIN to use another LÖVE executable.
set -u

SCENARIO="${1:-}"
if [ -z "$SCENARIO" ]; then
    echo "usage: tests/visual.sh <scenario>   (scenarios are defined in tests/visual/driver.lua)" >&2
    exit 2
fi
# The name becomes a folder name under /tmp/paddojo-shots: no "/" or "..".
case "$SCENARIO" in
    *[!A-Za-z0-9_-]*)
        echo "visual.sh: invalid scenario name '$SCENARIO' (letters, digits, '_' and '-' only)" >&2
        exit 2 ;;
esac

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DRIVER="$ROOT/tests/visual/driver.lua"
# Scenarios are the driver's `function SCENARIOS.<name>()` definitions.
if ! grep -q "^function SCENARIOS\.$SCENARIO()" "$DRIVER"; then
    KNOWN=$(sed -n 's/^function SCENARIOS\.\([A-Za-z0-9_]*\)().*/\1/p' "$DRIVER" | tr '\n' ' ' | sed 's/ $//')
    echo "visual.sh: unknown scenario '$SCENARIO' (known: $KNOWN)" >&2
    exit 2
fi
LOVE="${LOVE_BIN:-/Applications/love.app/Contents/MacOS/love}"
IDENTITY="shmup-training-test"
case "$(uname -s)" in
    Darwin) SAVE="$HOME/Library/Application Support/LOVE/$IDENTITY" ;;
    *)      SAVE="${XDG_DATA_HOME:-$HOME/.local/share}/love/$IDENTITY" ;;
esac
OUT="/tmp/paddojo-shots/$SCENARIO"

if [ ! -x "$LOVE" ]; then
    echo "visual.sh: LÖVE not found at $LOVE (set LOVE_BIN)" >&2
    exit 2
fi

WORK=$(mktemp -d "${TMPDIR:-/tmp}/paddojo-visual.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT

cp -R "$ROOT/src" "$ROOT/assets" "$WORK/" || exit 2
cp "$ROOT/main.lua" "$WORK/app_main.lua" || exit 2
cp "$DRIVER" "$WORK/main.lua" || exit 2
sed 's/t\.identity = "shmup-training"/t.identity = "'"$IDENTITY"'"/' "$ROOT/conf.lua" > "$WORK/conf.lua" || exit 2
# Refuse to run unless the identity rewrite really happened.
if ! grep -q "t.identity = \"$IDENTITY\"" "$WORK/conf.lua"; then
    echo "visual.sh: could not rewrite t.identity in conf.lua; not running" >&2
    exit 2
fi

# Only the test identity's folder is ever touched.
rm -rf "$SAVE"
"$LOVE" "$WORK" "$SCENARIO"
STATUS=$?

rm -rf "$OUT"
mkdir -p "$OUT"
FOUND=0
for f in "$SAVE"/*.png; do
    [ -e "$f" ] || continue
    cp "$f" "$OUT/"
    echo "$OUT/$(basename "$f")"
    FOUND=$((FOUND + 1))
done
rm -rf "$SAVE"

if [ "$STATUS" -ne 0 ]; then
    echo "visual.sh: LÖVE exited with status $STATUS" >&2
    exit "$STATUS"
fi
if [ "$FOUND" -eq 0 ]; then
    echo "visual.sh: no screenshot was taken" >&2
    exit 1
fi
