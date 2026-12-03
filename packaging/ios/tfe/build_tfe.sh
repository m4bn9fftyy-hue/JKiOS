#!/bin/sh
# JKiOS: builds Dark Forces (The Force Engine) as a dylib and puts it into a
# built JKiOS app. Needs macOS, and runs after packaging/ios/openjk/build_openjk.sh
# in the same workspace: it reuses that SDL2 (UIScene patch, message box fix,
# classes renamed) and OpenJK's iOS toolchain file. See docs/jkios/PLAN.md,
# Step 4.
#
#   sh packaging/ios/tfe/build_tfe.sh <workspace dir> <JKiOS .app>
#
# TFE is luciusDXL/TheForceEngine, pinned to TFE_COMMIT, with JKiOS's
# changes (tfe-jkios.patch): a dylib exporting jkios_engine_run, OpenGL ES 3.0
# (software renderer forced; the GPU renderer needs texture buffers), data in
# Documents/df. SDL2_image is built here, static, with its stb backend.
#
# Into the app: Frameworks/tfe.dylib, and TFE's support folders (Shaders,
# Fonts, UI_Images, ...) next to the executable, where TFE looks for them.
set -e
echo "JKiOS: building Dark Forces (The Force Engine) into $2"

WS=${1:?usage: build_tfe.sh <workspace dir> <JKiOS .app>}
APP=${2:?usage: build_tfe.sh <workspace dir> <JKiOS .app>}
HERE=$(cd "$(dirname "$0")" && pwd)
TFE_REPO=https://github.com/luciusDXL/TheForceEngine.git
TFE_COMMIT=de950626437c5f30d3b791eb1a8c32f7c606ef72
IDENTITY=${IOS_CODESIGN_IDENTITY:--}

APP=$(cd "$APP" && pwd)
WS=$(cd "$WS" && pwd)
cd "$WS"
TC=$WS/OpenJK/ios/cmake/ios-device.cmake
P=$WS/build/device/prefix
[ -f "$TC" ] && [ -d "$P/lib/cmake/SDL2" ] || { echo "build_tfe.sh: run build_openjk.sh first" >&2; exit 1; }

if [ ! -d TheForceEngine ]; then
    git clone --depth 50 "$TFE_REPO" TheForceEngine
fi
git -C TheForceEngine checkout -q "$TFE_COMMIT"
if git -C TheForceEngine apply --check "$HERE/tfe-jkios.patch" 2>/dev/null; then
    git -C TheForceEngine apply "$HERE/tfe-jkios.patch"
fi

# SDL2_image, static, PNG/JPG through stb (what TFE's UI images need).
# Cross-compiling for iOS, CMake looks for packages under the SDK unless the
# prefix is a find root too, so SDL2 is also named outright.
if [ ! -d SDL2_image ]; then
    git clone --depth 1 -b release-2.8.x https://github.com/libsdl-org/SDL_image.git SDL2_image
fi
if [ ! -f "$P/lib/libSDL2_image.a" ]; then
    cmake -S SDL2_image -B build/device/SDL2_image -G Ninja --toolchain "$TC" -DCMAKE_BUILD_TYPE=Release \
        -DBUILD_SHARED_LIBS=OFF -DCMAKE_PREFIX_PATH="$P" -DCMAKE_INSTALL_PREFIX="$P" \
        -DCMAKE_FIND_ROOT_PATH="$P" -DSDL2_DIR="$P/lib/cmake/SDL2" \
        -DSDL2_LIBRARY="$P/lib/libSDL2.a" -DSDL2_INCLUDE_DIR="$P/include/SDL2" \
        -DSDL2IMAGE_SAMPLES=OFF -DSDL2IMAGE_TESTS=OFF -DSDL2IMAGE_VENDORED=OFF \
        -DSDL2IMAGE_BACKEND_STB=ON -DSDL2IMAGE_BACKEND_IMAGEIO=OFF \
        -DSDL2IMAGE_AVIF=OFF -DSDL2IMAGE_JXL=OFF -DSDL2IMAGE_TIF=OFF -DSDL2IMAGE_WEBP=OFF
    cmake --build build/device/SDL2_image
    cmake --install build/device/SDL2_image
fi
# Its CMake config asks for system libjpeg/libpng even with the stb backend
# (they're built in, so there's nothing to find on iOS): drop those lookups.
sed -i '' -e 's/find_dependency(JPEG)//' -e 's/find_dependency(PNG)//' "$P/lib/cmake/SDL2_image/SDL2_imageConfig.cmake"

# AngelScript's ARM64 call glue (as_callfunc_arm64_xcode.S) is added only
# when the processor reads "aarch64"; the iOS toolchain says "arm64", which
# TFE maps for macOS only. Map it for iOS too.
sed -i '' 's/^if (APPLE AND NOT IOS)$/if (APPLE)/' TheForceEngine/TheForceEngine/TFE_ForceScript/CMakeLists.txt
grep -q '^if (APPLE)$' TheForceEngine/TheForceEngine/TFE_ForceScript/CMakeLists.txt
cmake -S TheForceEngine -B build/device/tfe -G Ninja --toolchain "$TC" -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_PREFIX_PATH="$P" -DCMAKE_FIND_ROOT_PATH="$P" \
    -DSDL2_DIR="$P/lib/cmake/SDL2" -DSDL2_image_DIR="$P/lib/cmake/SDL2_image" \
    -DENABLE_SYSMIDI=OFF -DENABLE_EDITOR=OFF -DENABLE_ADJUSTABLEHUD_MOD=OFF
cmake --build build/device/tfe

LIB=$(find build/device/tfe -name 'libtfe*.dylib' -o -name 'libtheforceengine*.dylib' | head -1)
[ -n "$LIB" ] || { echo "build_tfe.sh: no TFE dylib" >&2; exit 1; }
# Checked before anything goes into the app, so a failed build leaves it as it was
nm -gU "$LIB" | grep -q '_jkios_engine_run$' \
    || { echo "build_tfe.sh: $LIB has no jkios_engine_run" >&2; exit 1; }
cp "$LIB" build/device/tfe.dylib
install_name_tool -id "@rpath/tfe.dylib" build/device/tfe.dylib
codesign --force --sign "$IDENTITY" --timestamp=none build/device/tfe.dylib
mkdir -p "$APP/Frameworks"
cp build/device/tfe.dylib "$APP/Frameworks/tfe.dylib"

for d in Captions Documentation ExternalData Fonts Mods Shaders SoundFonts UI_Images UI_Text; do
    if [ -d "TheForceEngine/TheForceEngine/$d" ]; then
        rm -rf "$APP/$d"
        cp -R "TheForceEngine/TheForceEngine/$d" "$APP/$d"
    fi
done
echo "Added Dark Forces to $APP"
