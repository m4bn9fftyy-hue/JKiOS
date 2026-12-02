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
- [x] Step 2: launcher `main()` (`src/Platform/iOS/jkiosMain.m`) + picker for other engines. Commit 3042501. Untested.
- [x] Step 3: OpenJK SP (Jedi Outcast, Jedi Academy) dylibs (`packaging/ios/openjk/`). Commit ec9ca8f. Untested; first CI run pending.
- [ ] Step 4: The Force Engine iOS port (Dark Forces).

## Step 2: one launcher, one engine per launch

An iOS app has one executable, and `UIApplicationMain` runs once per process.
Each engine brings its own SDL, whose UIKit classes (`SDLUIKitDelegate`, ...)
share names across SDL2 and SDL3. So:

- The app's executable owns `main()` (OpenJKDF2 built with `SDL_MAIN_NOIMPL`, so
  `SDL_main.h` emits no `main`). `main()` reads `JKiOSEngine` from
  NSUserDefaults (`df2`, the default; `openjk-jo`; `openjk-ja`; later `tfe`).
  - `df2`: `SDL_RunApp(argc, argv, SDL_main, NULL)`, exactly as today.
  - otherwise: `dlopen("@executable_path/Frameworks/<engine>.dylib")`,
    `dlsym("jkios_engine_main")`, call it with argv. That function runs the
    engine's own SDL app loop (SDL2: `SDL_UIKitRunApp`).
- No two SDLs ever run in one process, but the executable still contains
  SDL3's Objective-C classes, which register at load. SDL2's classes inside the
  OpenJK dylibs must therefore be renamed at build time (prefix `SDL2_`, by a
  script over SDL2's `src/video/uikit` and `src/joystick/apple` before
  building), or the runtime picks either copy.
- The picker (one list of all games) is shown by whichever engine starts. If
  the player picks a game of another engine, it saves `JKiOSEngine` +
  `JKiOSLastGame` and says "Close JKiOS and open it again to start <game>".
  Picking a game of the running engine starts it straight away.
- Shared keys (NSUserDefaults, also readable from C via CFPreferences):
  `JKiOSEngine`, `JKiOSLastGame` (0 DF2, 1 MotS, 2 JO, 3 JA, 4 DF).

## Step 3: OpenJK

- Build from yoshisuga/OpenJK `claude/ios-ipa-release` in CI (pinned commit),
  with JKiOS patches kept in `packaging/ios/openjk/*.patch`:
  - engine target as a SHARED library on iOS, exporting `jkios_engine_main`
    (wraps the engine's SDL main), instead of `openjo_sp.arm64` /
    `openjk_sp.arm64` executables;
  - data folders: `+set fs_basepath <Documents>/jo` (Jedi Outcast) and
    `<Documents>/ja` (Jedi Academy), so the two games' `base` folders don't
    mix (each game's GameData/base pk3s go in `jo/base` or `ja/base`);
  - the shared picker.
- Bundle: `Frameworks/openjo_sp.dylib`, `Frameworks/openjk_sp.dylib`, and the
  renderer and game dylibs next to them (`rdjosp-vanilla_arm64.dylib`,
  `jospgamearm64.dylib`, `rdsp-vanilla_arm64.dylib`, `jagamearm64.dylib`);
  check where OpenJK looks for them (binary path) once it's a dylib.
- Info.plist: JKiOS's must also cover SDL2's needs (UIScene manifest without
  multiple scenes, file sharing; already compatible).

## Step 4: The Force Engine

No iOS port exists. Needs: an iOS CMake target, SDL2 (renamed classes as in
Step 3, or SDL3), its GL 3.3 renderer moved to GLES 3.0 (ANGLE is already in
the app), touch overlay (reuse JKiOS's), data in `Documents/df` (Remaster or
original DOS files; Hunter owns the Remaster on GOG).

## Testing

No Mac: every build is CI (macos-15). Hunter tests on the Duo. Push only when a
test build is wanted (pushes publish `ios-latest`).
