#!/usr/bin/env bash
# Builds the distributable packages of Pad Dojo into dist/.
#
#   tools/package.sh [love] [windows] [macos] [linux]      (default: all four)
#
#   VERSION=v1.2.0 tools/package.sh      name the packages (default: git describe)
#
# Every package is the official LÖVE 11.5 build of its platform with the game
# archive (.love) attached, so nothing is compiled. The official builds are
# downloaded once into build/cache/ and checked against the checksums below.
#
# Needs: bash, zip, unzip, curl, python3. The love, windows and macos targets
# run on Linux and macOS; the linux target needs an x86_64 Linux machine,
# because it runs the official AppImage and appimagetool to repack it.

set -euo pipefail

LOVE_VERSION="11.5"
LOVE_URL="https://github.com/love2d/love/releases/download/${LOVE_VERSION}"
APPIMAGETOOL_VERSION="1.9.1"
APPIMAGETOOL_URL="https://github.com/AppImage/appimagetool/releases/download/${APPIMAGETOOL_VERSION}"

# SHA-256 of the files this script downloads.
SHA_WINDOWS="ba6e56be2685e53c817749c4a5007f51137136fe5a3ab64920508babc2e74369"
SHA_MACOS="6795bb3a1656af6a2fdfe741e150787b481886d3a280327a261a3fdded586913"
SHA_LINUX="65a673406431eff7167a15a032bf7a2e4ba50108e091eb7b176465831f9b5e00"
SHA_APPIMAGETOOL="ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0"

APP_NAME="Pad Dojo"                           # window and bundle name
EXE_NAME="PadDojo"                            # executable name, no space
SLUG="pad-dojo"                               # file names of the packages
BUNDLE_ID="io.github.fredericalix.pad-dojo"   # macOS bundle identifier

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/dist"
BUILD="$ROOT/build"
CACHE="$BUILD/cache"

VERSION="${VERSION:-$(git -C "$ROOT" describe --tags --always --dirty 2>/dev/null || echo dev)}"
case "$VERSION" in
    *[!A-Za-z0-9._-]*) echo "package: VERSION '$VERSION' may only hold letters, digits, '.', '_' and '-'" >&2; exit 1 ;;
esac
LOVE_FILE="$DIST/$SLUG-$VERSION.love"

say() { printf 'package: %s\n' "$*"; }
die() { printf 'package: %s\n' "$*" >&2; exit 1; }

need() {
    local tool
    for tool in "$@"; do
        command -v "$tool" >/dev/null 2>&1 || die "'$tool' is required but not installed"
    done
}

sha256() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | cut -d' ' -f1
    else
        shasum -a 256 "$1" | cut -d' ' -f1
    fi
}

# fetch <url> <sha256>: prints the path of the verified file in the cache.
fetch() {
    local url="$1" want="$2" file got
    file="$CACHE/$(basename "$url")"
    mkdir -p "$CACHE"
    if [ ! -f "$file" ] || [ "$(sha256 "$file")" != "$want" ]; then
        say "downloading $(basename "$url")" >&2
        curl --fail --silent --show-error --location --retry 3 -o "$file.part" "$url"
        mv "$file.part" "$file"
    fi
    got="$(sha256 "$file")"
    [ "$got" = "$want" ] || die "checksum of $(basename "$file") is $got, expected $want"
    printf '%s\n' "$file"
}

# A fresh, empty working folder for one target.
workdir() {
    rm -rf "${BUILD:?}/$1"
    mkdir -p "$BUILD/$1"
    printf '%s\n' "$BUILD/$1"
}

build_love() {
    need zip
    mkdir -p "$DIST"
    rm -f "$LOVE_FILE"
    (cd "$ROOT" && zip -q -9 -r -X "$LOVE_FILE" main.lua conf.lua src assets LICENSE -x '*.DS_Store')
    say "built $(basename "$LOVE_FILE")"
}

# The other targets attach the archive; build it when it is not there yet.
ensure_love() {
    [ -f "$LOVE_FILE" ] || build_love
}

build_windows() {
    need zip unzip curl
    ensure_love
    local archive work out dir
    archive="$(fetch "$LOVE_URL/love-$LOVE_VERSION-win64.zip" "$SHA_WINDOWS")"
    work="$(workdir windows)"
    out="$DIST/$SLUG-$VERSION-windows-x64.zip"
    dir="$work/$APP_NAME"
    unzip -q "$archive" -d "$work"
    mv "$work/love-$LOVE_VERSION-win64" "$dir"
    # A fused game is love.exe with the archive appended to it.
    cat "$dir/love.exe" "$LOVE_FILE" > "$dir/$EXE_NAME.exe"
    rm "$dir/love.exe" "$dir/lovec.exe" "$dir/changes.txt" "$dir/readme.txt" "$dir/game.ico" "$dir/love.ico"
    mv "$dir/license.txt" "$dir/LOVE-license.txt"
    cp "$ROOT/assets/fonts/OFL.txt" "$dir/NotoSansJP-license.txt"
    cp "$ROOT/LICENSE" "$dir/PadDojo-license.txt"
    cp "$ROOT/assets/music/CREDITS.md" "$dir/Music-credits.txt"
    rm -f "$out"
    (cd "$work" && zip -q -9 -r -X "$out" "$APP_NAME")
    say "built $(basename "$out")"
}

build_macos() {
    need zip unzip curl python3
    ensure_love
    local archive work out app
    archive="$(fetch "$LOVE_URL/love-$LOVE_VERSION-macos.zip" "$SHA_MACOS")"
    work="$(workdir macos)"
    out="$DIST/$SLUG-$VERSION-macos.zip"
    app="$work/$APP_NAME.app"
    unzip -q "$archive" -d "$work"
    mv "$work/love.app" "$app"
    # LÖVE runs the first .love file it finds in the bundle's resources.
    cp "$LOVE_FILE" "$app/Contents/Resources/$SLUG.love"
    cp "$ROOT/assets/fonts/OFL.txt" "$app/Contents/Resources/NotoSansJP-license.txt"
    cp "$ROOT/LICENSE" "$app/Contents/Resources/PadDojo-license.txt"
    cp "$ROOT/assets/music/CREDITS.md" "$app/Contents/Resources/Music-credits.txt"
    python3 - "$app/Contents/Info.plist" "$APP_NAME" "$BUNDLE_ID" "${VERSION#v}" <<'PY'
import plistlib, sys

path, name, bundle_id, version = sys.argv[1:5]
with open(path, "rb") as f:
    info = plistlib.load(f)
info["CFBundleName"] = name
info["CFBundleIdentifier"] = bundle_id
info["CFBundleShortVersionString"] = version
# The game must not claim .love files and folders the way the LÖVE app does.
info.pop("CFBundleDocumentTypes", None)
info.pop("UTExportedTypeDeclarations", None)
with open(path, "wb") as f:
    plistlib.dump(info, f)
PY
    rm -f "$out"
    # -y keeps the symbolic links of the frameworks as links.
    (cd "$work" && zip -q -9 -r -y -X "$out" "$APP_NAME.app")
    say "built $(basename "$out")"
}

build_linux() {
    need curl
    [ "$(uname -s)" = "Linux" ] && [ "$(uname -m)" = "x86_64" ] \
        || die "the linux target needs an x86_64 Linux machine (this is $(uname -s) $(uname -m))"
    ensure_love
    local image tool work out root
    image="$(fetch "$LOVE_URL/love-$LOVE_VERSION-x86_64.AppImage" "$SHA_LINUX")"
    tool="$(fetch "$APPIMAGETOOL_URL/appimagetool-x86_64.AppImage" "$SHA_APPIMAGETOOL")"
    work="$(workdir linux)"
    out="$DIST/$SLUG-$VERSION-linux-x86_64.AppImage"
    root="$work/squashfs-root"
    cp "$image" "$work/love.AppImage"
    cp "$tool" "$work/appimagetool"
    chmod +x "$work/love.AppImage" "$work/appimagetool"
    (cd "$work" && ./love.AppImage --appimage-extract >/dev/null)
    cp "$LOVE_FILE" "$root/$SLUG.love"
    cp "$ROOT/assets/fonts/OFL.txt" "$root/NotoSansJP-license.txt"
    cp "$ROOT/LICENSE" "$root/PadDojo-license.txt"
    cp "$ROOT/assets/music/CREDITS.md" "$root/Music-credits.txt"
    # The launcher of the official image has a commented-out line for this.
    # shellcheck disable=SC2016  # $APPDIR is literal text of the launcher
    grep -q '^#FUSE_PATH="\$APPDIR/my_game.love"$' "$root/AppRun" \
        || die "the launcher of the LÖVE AppImage changed: no FUSE_PATH line to fill in"
    sed -i "s|^#FUSE_PATH=\"\\\$APPDIR/my_game.love\"\$|FUSE_PATH=\"\$APPDIR/$SLUG.love\"|" "$root/AppRun"
    grep -q "^FUSE_PATH=\"\\\$APPDIR/$SLUG.love\"\$" "$root/AppRun" \
        || die "could not point the launcher at the game archive"
    cat > "$root/love.desktop" <<EOF
[Desktop Entry]
Name=$APP_NAME
Comment=Shmup training bench for leverless controllers
Exec=love
Type=Application
Categories=Game;
Terminal=false
Icon=love
EOF
    rm -f "$out"
    # Run both images unpacked: build machines have no FUSE.
    (cd "$work" && ARCH=x86_64 ./appimagetool --appimage-extract-and-run squashfs-root "$out" >"$work/appimagetool.log" 2>&1) \
        || { cat "$work/appimagetool.log" >&2; die "appimagetool failed"; }
    chmod +x "$out"
    say "built $(basename "$out")"
}

[ $# -gt 0 ] || set -- love windows macos linux
for target in "$@"; do
    case "$target" in
        love|windows|macos|linux) ;;
        *) die "unknown target '$target' (love, windows, macos, linux)" ;;
    esac
done
for target in "$@"; do
    "build_$target"
done
