#!/bin/sh
# JKiOS: renames SDL2's own Objective-C classes and protocols (SDLUIKitDelegate,
# SDL_uikitview, ...) to JKSDL2_<name>, in an SDL2 checkout, before it's built.
#
#   sh packaging/ios/openjk/rename_sdl2_objc.sh <SDL2 checkout>
#
# The JKiOS executable links SDL3 (OpenJKDF2), whose classes have the same
# names; they register as soon as the app starts. The Jedi Outcast and Jedi
# Academy engines are dylibs with SDL2 linked in, so without this the
# Objective-C runtime would see two classes with one name and use either.
# Categories on Apple's classes (GCController (...)) are left alone. Runs
# once: a checkout that has the marker file is skipped.
set -e
SDL=${1:?usage: rename_sdl2_objc.sh <SDL2 checkout>}
MARK="$SDL/.jkios-objc-renamed"
[ -f "$MARK" ] && { echo "SDL2 classes already renamed"; exit 0; }

NAMES=$(grep -rhoE "@(interface|protocol|implementation) +[A-Za-z_][A-Za-z0-9_]*" "$SDL/src" \
          --include=*.m --include=*.h \
        | awk '{print $2}' | sort -u)
# Only names SDL declares itself (an @interface or @protocol not followed by
# a category's parenthesis), so Apple's classes are never touched
OWN=""
for n in $NAMES; do
    if grep -rqE "@(interface|protocol) +$n *([:<{]|$)" "$SDL/src" --include=*.m --include=*.h; then
        OWN="$OWN $n"
    fi
done
[ -n "$OWN" ] || { echo "rename_sdl2_objc.sh: found no classes" >&2; exit 1; }

# perl, not sed: macOS's sed has no \b
PATTERN=$(echo $OWN | tr ' ' '|')
FILES=$(grep -rlE "$PATTERN" "$SDL/src" --include=*.m --include=*.h --include=*.c || true)
for f in $FILES; do
    # (never a file name: SDL_uikitwindow.h is also a class's name)
    perl -pi -e "s/\\b($PATTERN)\\b(?!\\.[hmc]\\b)/JKSDL2_\$1/g" "$f"
done
touch "$MARK"
echo "Renamed $(echo $OWN | wc -w | tr -d ' ') SDL2 classes:$OWN"
