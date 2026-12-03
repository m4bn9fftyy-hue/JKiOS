#!/bin/sh
# JKiOS: builds the Jedi Outcast and Jedi Academy engines (OpenJK single
# player) as dylibs and puts them into a built JKiOS app. Needs macOS (Xcode,
# CMake, Ninja). See docs/jkios/PLAN.md, Step 3.
#
#   sh packaging/ios/openjk/build_openjk.sh <workspace dir> <JKiOS .app>
#
# The OpenJK iOS port is yoshisuga/OpenJK (branch claude/ios-ipa-release),
# pinned to OPENJK_COMMIT, with JKiOS's changes (openjk-jkios.patch):
#   - each engine a dylib exporting jkios_engine_run (JKIOS_ENGINE_DYLIB),
#     which JKiOS's game picker (src/Platform/iOS/iosApp.m) loads and runs;
#   - each game's data in its own folder: Documents/jo, Documents/ja;
#   - (the picker itself is JKiOS's, in the app).
# SDL2 gets OpenJK's UIScene patch, a message box fix for it
# (sdl2-messagebox-scene.patch), and its Objective-C classes renamed
# (rename_sdl2_objc.sh) so they don't clash with SDL3's in the app.
#
# Into the app: Frameworks/openjo_sp.dylib and Frameworks/openjk_sp.dylib (the
# engines), and next to the executable the renderers and game libraries the
# engines load from there. Each is signed ad hoc; the app itself is signed
# again afterwards by the caller.
set -e
echo "JKiOS: building Jedi Outcast and Jedi Academy (OpenJK) into $2"

WS=${1:?usage: build_openjk.sh <workspace dir> <JKiOS .app>}
APP=${2:?usage: build_openjk.sh <workspace dir> <JKiOS .app>}
HERE=$(cd "$(dirname "$0")" && pwd)
OPENJK_REPO=https://github.com/yoshisuga/OpenJK.git
OPENJK_BRANCH=claude/ios-ipa-release
OPENJK_COMMIT=251397d85bef57c11dbe671123aede7f41b9af5d
IDENTITY=${IOS_CODESIGN_IDENTITY:--}

APP=$(cd "$APP" && pwd)
mkdir -p "$WS"
WS=$(cd "$WS" && pwd)
cd "$WS"

# OpenJK, at the pinned commit, with JKiOS's patch
if [ ! -d OpenJK ]; then
    git clone --depth 20 -b "$OPENJK_BRANCH" "$OPENJK_REPO" OpenJK
fi
git -C OpenJK checkout -q "$OPENJK_COMMIT"
if git -C OpenJK apply --check "$HERE/openjk-jkios.patch" 2>/dev/null; then
    git -C OpenJK apply "$HERE/openjk-jkios.patch"
fi

# SDL2: UIScene patch, then the message box fix, then the renamed classes.
# (OpenJK's ios/build.sh would clone and patch SDL2 itself; it skips both
# once SDL2 is here and patched.)
if [ ! -d SDL2 ]; then
    git clone --depth 1 -b release-2.30.x https://github.com/libsdl-org/SDL.git SDL2
fi
if git -C SDL2 apply --check "$WS/OpenJK/ios/sdl2-uiscene.patch" 2>/dev/null; then
    git -C SDL2 apply "$WS/OpenJK/ios/sdl2-uiscene.patch"
fi
if git -C SDL2 apply --check "$HERE/sdl2-messagebox-scene.patch" 2>/dev/null; then
    git -C SDL2 apply "$HERE/sdl2-messagebox-scene.patch"
fi
sh "$HERE/rename_sdl2_objc.sh" SDL2

# The two engines. Each game's products are copied out as soon as it's
# built: OpenJK's ios/build.sh starts other games' build folders over when it
# doesn't recognise them (its fresh()), so the Jedi Academy run can remove
# the Jedi Outcast folder.
export IOS_PACKAGE=none
export OPENJK_EXTRA_CMAKE_ARGS="-DJKIOS_ENGINE_DYLIB=ON -DMakeApplicationBundles=OFF"
B=$WS/build/device
find_one() {
    F=$(find "$1" -name "$2" -type f | head -1)
    if [ -z "$F" ]; then
        echo "build_openjk.sh: no $2 in $1" >&2
        exit 1
    fi
    echo "$F"
}
STAGE=$WS/build/jkios-openjk
rm -rf "$STAGE"
mkdir -p "$STAGE/Frameworks"

# On failure, show why CMake's checks failed (the configure log isn't in the
# CI output otherwise)
explain_failure() {
    for log in "$B"/*/CMakeFiles/CMakeConfigureLog.yaml; do
        [ -f "$log" ] || continue
        echo "=== $log (errors)"
        grep -n -B2 -A12 -E "error:|ld: |exitCode: [1-9]" "$log" | head -120
    done
    exit 1
}
echo "Host: $(uname -m), $(xcode-select -p), SDK $(xcrun --sdk iphoneos --show-sdk-path)"

sh OpenJK/ios/build.sh device jo || explain_failure
cp "$(find_one "$B/openjk" 'libopenjo_sp*.dylib')" "$STAGE/Frameworks/openjo_sp.dylib"
cp "$(find_one "$B/openjk" 'rdjosp-vanilla_arm64.dylib')" "$STAGE/"
cp "$(find_one "$B/openjk" 'jospgamearm64.dylib')" "$STAGE/"

sh OpenJK/ios/build.sh device ja || explain_failure
cp "$(find_one "$B/openjk-ja" 'libopenjk_sp*.dylib')" "$STAGE/Frameworks/openjk_sp.dylib"
cp "$(find_one "$B/openjk-ja" 'rdsp-vanilla_arm64.dylib')" "$STAGE/"
cp "$(find_one "$B/openjk-ja" 'jagamearm64.dylib')" "$STAGE/"

mkdir -p "$APP/Frameworks"
cp "$STAGE"/Frameworks/*.dylib "$APP/Frameworks/"
cp "$STAGE"/*.dylib "$APP/"

for f in "$APP/Frameworks/openjo_sp.dylib" "$APP/Frameworks/openjk_sp.dylib" \
         "$APP/rdjosp-vanilla_arm64.dylib" "$APP/jospgamearm64.dylib" \
         "$APP/rdsp-vanilla_arm64.dylib" "$APP/jagamearm64.dylib"; do
    install_name_tool -id "@rpath/$(basename "$f")" "$f"
    codesign --force --sign "$IDENTITY" --timestamp=none "$f"
    # The engine must export the entry point the app's main() looks for
    case "$f" in
        */Frameworks/*) nm -gU "$f" | grep -q '_jkios_engine_run$' \
                            || { echo "build_openjk.sh: $f has no jkios_engine_run" >&2; exit 1; } ;;
    esac
done
echo "Added Jedi Outcast and Jedi Academy to $APP"
