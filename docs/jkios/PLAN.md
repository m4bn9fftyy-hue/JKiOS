# JKiOS: the Jedi Knight series in one iOS app

Goal: one sideloaded app (one free-account slot) that plays, in release order,
Dark Forces, Dark Forces II: Jedi Knight, Mysteries of the Sith, Jedi Outcast
and Jedi Academy. Each game keeps its own files and saves. Closing the app to
switch games is fine; per-game saves must survive app closes and refreshes.

Target device: iPhone Duo (iOS 27), inner display landscape, GameSir G8+.

## Engines

| Game | Engine | Source used | SDL | Graphics |
| --- | --- | --- | --- | --- |
| Dark Forces II, MotS | OpenJKDF2 | this repo (fork of sithewok13-dev/OpenJKDF2-iOS) | SDL 3.4 (static) | GLES 3 via ANGLE (Metal) |
| Jedi Outcast, Jedi Academy | OpenJK SP | yoshisuga/OpenJK `claude/ios-ipa-release` (OpenJO / OpenJA apps) | SDL 2.30 + UIScene patch (static) | GL 1.x via gl4es -> GLES 2 |
| Dark Forces | The Force Engine | luciusDXL/TheForceEngine (no iOS port exists) | SDL2 | GL 3.3 core: needs a GLES 3 / ANGLE path |

## Status

- [x] Step 1: DF2 + MotS in one app with a launch picker (`iosApp_ChooseGame`,
      `Documents/jk1`, `Documents/mots`). Commit ee16d19.
- [x] Step 2: the picker runs other engines in-process (`src/Platform/iOS/iosApp.m`). Untested.
- [x] Step 3: OpenJK SP (Jedi Outcast, Jedi Academy) dylibs (`packaging/ios/openjk/`). Commit ec9ca8f. Untested; first CI run pending.
- [ ] Step 4: The Force Engine iOS port (Dark Forces): assessed, software renderer first.

## Step 2: one picker, every engine in the same process

The picker runs at the start of OpenJKDF2's main (UIKit already running,
started by OpenJKDF2's SDL3, which has not initialised anything else yet).
Dark Forces II / MotS go on as before. For another engine's game it
`dlopen`s `Frameworks/<engine>.dylib` and calls `jkios_engine_run(argc, argv)`,
which runs that engine's main in this process (SDL2: `SDL_SetMainReady` +
`SDL_main`; SDL2 finds the app's window scene through the UIScene patch). No
restart. Switching games later means closing the app (engines don't shut
down cleanly).

SDL2's Objective-C classes are renamed (`JKSDL2_...`) at build time, since
SDL3's classes of the same names are already in the process. Known gap: SDL2
gets no app lifecycle callbacks (the app delegate is SDL3's), so going to the
background may not pause Outcast/Academy cleanly.

Keys (NSUserDefaults): `JKiOSLastGame` (0 DF2, 1 MotS, 2 JO, 3 JA, 4 DF).

## Step 3: OpenJK

- Build from yoshisuga/OpenJK `claude/ios-ipa-release` in CI (pinned commit),
  with JKiOS patches kept in `packaging/ios/openjk/*.patch`:
  - engine target as a SHARED library on iOS, exporting `jkios_engine_run`,
    instead of `openjo_sp.arm64` / `openjk_sp.arm64` executables;
  - data folders: `+set fs_basepath <Documents>/jo` (Jedi Outcast) and
    `<Documents>/ja` (Jedi Academy), so the two games' `base` folders don't
    mix (each game's GameData/base pk3s go in `jo/base` or `ja/base`);
- Bundle: `Frameworks/openjo_sp.dylib`, `Frameworks/openjk_sp.dylib`, and the
  renderer and game dylibs next to them (`rdjosp-vanilla_arm64.dylib`,
  `jospgamearm64.dylib`, `rdsp-vanilla_arm64.dylib`, `jagamearm64.dylib`);
  check where OpenJK looks for them (binary path) once it's a dylib.
- Info.plist: JKiOS's must also cover SDL2's needs (UIScene manifest without
  multiple scenes, file sharing; already compatible).

## Step 4: The Force Engine (Dark Forces)

No iOS port exists. Assessed from luciusDXL/TheForceEngine de95062 (2026-11-28):

- Build: CMake; needs SDL2 + SDL2_image (pkg-config on Linux/macOS), RtMidi
  optional (`ENABLE_SYSMIDI=OFF`), editor off by default. C++17.
- Graphics: desktop OpenGL through glad, GLSL 130/330 (410 on macOS),
  51 shader files. The GPU renderer uses texture buffers (`samplerBuffer`,
  `glTexBuffer`), `glPolygonMode`, `glGetTexImage`, `glReadBuffer`,
  `glClearDepth`: not in OpenGL ES 3.0 (ANGLE Metal). The **Classic
  (software) renderer** draws on the CPU and only needs the blit / 2D / UI
  shaders, so iOS starts with software rendering only, which is also the
  DOS look. GPU renderer (needed for Remaster HD art) is a later step.
- Port work, as a JKiOS patch set like OpenJK's (`packaging/ios/tfe/`):
  1. iOS CMake target: TFE as a dylib exporting `jkios_engine_run`
     (`SDL_SetMainReady` + its main), static SDL2 (UIScene patch, message box
     fix, classes renamed, as for OpenJK) and SDL2_image.
  2. GL: ANGLE's GLES 3.0 (already in the app: `Frameworks/libEGL`,
     `libGLESv2`) instead of glad/desktop GL; `#version 300 es` + precision
     for the shaders the software path uses; ImGui's OpenGL3 backend in ES3
     mode; force the software renderer on iOS.
  3. Paths: data in `Documents/df` (Remaster or original install: DARK.GOB,
     etc.), settings/saves there too.
  4. Input: SDL2 game controller (G8+) first; touch overlay later (reuse
     JKiOS's design).
- Picker: add "Dark Forces" (JKiOSLastGame 4, engine `tfe`) once the dylib
  builds.

## Step 5: Star Wars–themed launcher (Hunter's request)

Replaces the SDL message box picker with a full-screen UIKit launcher in
`iosApp.m` (shown at the same moment, before any engine starts):
- starfield background; the five games in release order;
- moving the selection: a blaster bolt streaks to the new entry, with a short
  zap;
- selecting: a lightsaber ignites across the entry, with a hum;
- then a jump to lightspeed (stars stretch to streaks, white flash) into the
  game;
- G8+ (GCController d-pad/stick + A) and touch; landscape, Duo inner display.
All effects original (drawn with Core Animation, sounds synthesized at run
time): no Star Wars audio, music, logos or film footage.
Order: build it if the first Dark Forces attempt fails to compile, alongside
that fix.

## Testing

No Mac: every build is CI (macos-15). Hunter tests on the Duo. Push only when a
test build is wanted (pushes publish `ios-latest`).
