# JKiOS: the Jedi Knight series on iPhone

Play the whole **Star Wars: Jedi Knight** series in **one iPhone app**, in release order:

| Game | Engine | Status |
| --- | --- | --- |
| Dark Forces (1995) | [The Force Engine](https://github.com/luciusDXL/TheForceEngine) | In progress: runs and draws; screen size and controls being finished |
| Dark Forces II: Jedi Knight (1997) | [OpenJKDF2](https://github.com/shinyquagsire23/OpenJKDF2) | Plays |
| Mysteries of the Sith (1998) | OpenJKDF2 (MotS mode) | Plays |
| Jedi Outcast (2002) | [OpenJK](https://github.com/JACoders/OpenJK) | Plays, with a controller |
| Jedi Academy (2003) | OpenJK | Plays, with a controller |

It's an unofficial, personal project, built for an iPhone Duo with a GameSir G8+ controller. It's shared in case it's useful to someone else.

> **About how this was made:** almost all of the code and build work in this fork was done by [Claude Code](https://claude.com/claude-code), Anthropic's AI coding agent. The maintainer has no coding experience: he chose what to build, tested every build on his own phone and sent back the logs. Read the code with that in mind. Bug reports are welcome, but fixes may take a while.

**You need your own copy of each game. No game files are included, and none ever will be.** All five are sold on [GOG](https://www.gog.com) and [Steam](https://store.steampowered.com).

## What's in the app

- **A Star Wars-themed launcher** (starfield, lightsaber, lightspeed jump) to pick a game, with touch or a controller. It remembers the last game you played.
- **Each game keeps its own files and saves** in its own folder, so saves survive app updates and re-signing.
- **Controller first.** All five games play with a Bluetooth controller (DualShock 4 / DualSense, Xbox, MFi). Dark Forces II and Mysteries of the Sith also have full touch controls.

### Launcher sounds

The launcher's default sounds (saber ignition, hum, swings, the lightspeed jump) are **generated in code**, written for this project, so the app ships with no third-party audio and stays royalty-free.

You can use your own sounds instead: put MP3 files with these names in a `launcher-sounds` folder in the app's files: `ignite.mp3`, `hum.mp3` (required for the rest to be used), `whoosh1.mp3` to `whoosh5.mp3`, `blaster.mp3`, `off.mp3`, `hyperspace.mp3`. The maintainer uses his own set of clips this way. Those stay on his phone and are not part of this repository.

## Install

You need iOS 18 or newer. The app isn't on the App Store, so you sideload it yourself.

- **LiveContainer (the way it's tested):** in LiveContainer, tap **+**, choose the URL option, and paste:

  ```
  https://github.com/m4bn9fftyy-hue/JKiOS/releases/download/ios-latest/JKiOS-unsigned.ipa
  ```

  To update, do the same and choose to replace the existing app. Your files and saves stay.
- **SideStore, AltStore, Feather or Sideloadly:** download `JKiOS-unsigned.ipa` from the [ios-latest release](https://github.com/m4bn9fftyy-hue/JKiOS/releases/tag/ios-latest) and sign it with your tool.

`ios-latest` is rebuilt automatically from every change. Expect bugs, and back up your saves.

## Copy your game files

Copy the files from your own PC install into the app's folder (the Files app, Finder or iTunes File Sharing). Each game has its own folder:

| Folder | Game | What goes in it |
| --- | --- | --- |
| `df` | Dark Forces | from the Remaster (or original) install: `DARK.GOB`, `SOUNDS.GOB`, `SPRITES.GOB`, `TEXTURES.GOB`, the other `.GOB` files and the `LFD` folder |
| `jk1` (or any name, such as `jk2`) | Dark Forces II | `Episode`, `Resource` and `MUSIC` from the game folder |
| `mots` | Mysteries of the Sith | `Episode`, `Resource` and `MUSIC` from the game folder |
| `jo/base` | Jedi Outcast | the `.pk3` files from `GameData/base` |
| `ja/base` | Jedi Academy | the `.pk3` files from `GameData/base` |

The files must sit directly in those folders, not nested one level deeper (`df/DARK.GOB`, not `df/df/DARK.GOB`). For Dark Forces II and Mysteries of the Sith the folder name doesn't matter: if `jk1` or `mots` isn't there, the app looks through your folders for the game.

## Status

Testing has begun on an iPhone with a DualShock 4-style controller. All five games launch and start a level, and the controller works in play and in the menus. No full playthrough of any game has been attempted yet, so expect bugs.

## Controls

- **Dark Forces II and Mysteries of the Sith:** touch controls, or a controller. See the [setup guide](docs/ios/README.md).
- **Jedi Outcast and Jedi Academy:** controller (added for this app).
- **Dark Forces:** controller, with The Force Engine's built-in layout (R2 fire, L2 secondary fire). In the game's menus the left stick moves the pointer and Cross/A clicks. **Options** = Esc (game menu, skips cutscenes), **Share** = Enter. A tap on the screen moves to the next cutscene scene, and the on-screen keyboard comes up for the agent name.

## How it works

The launcher is OpenJKDF2's app. Picking another game loads that game's engine, built as its own library (`Frameworks/*.dylib`), in the same app. So one app holds four engines, and on a free Apple ID it takes **one** app slot. To switch games, close the app and pick again.

- OpenJKDF2 renders through [ANGLE](https://chromium.googlesource.com/angle/angle) on Metal.
- OpenJK and The Force Engine use the iPhone's OpenGL ES, with iOS fixes kept as patches in [`packaging/ios/`](packaging/ios/).
- Everything is built on GitHub Actions' macOS machines ([`.github/workflows/ios.yml`](.github/workflows/ios.yml)). No Mac is needed to make a build.

## Credits

This is built entirely on other people's work:

- [OpenJKDF2](https://github.com/shinyquagsire23/OpenJKDF2) by shinyquagsire23 and contributors, the Dark Forces II / MotS engine.
- [OpenJKDF2-iOS](https://github.com/sithewok13-dev/OpenJKDF2-iOS) by sithewok13-dev, the iOS port this repository is forked from (touch controls, the iOS app, the ANGLE setup).
- [OpenJK](https://github.com/JACoders/OpenJK) by the JACoders, with the iOS work of [Nodman/OpenJK-iOS](https://github.com/Nodman/OpenJK-iOS) and [yoshisuga/OpenJK](https://github.com/yoshisuga/OpenJK).
- [The Force Engine](https://github.com/luciusDXL/TheForceEngine) by luciusDXL and contributors.
- [SDL](https://www.libsdl.org/), [ANGLE](https://chromium.googlesource.com/angle/angle), and the libraries listed in each project.

## License

Each engine keeps its own license: OpenJKDF2's (see [LICENSE.md](LICENSE.md)), and GPL-2.0 for OpenJK and The Force Engine. The patches and code added here follow the license of the engine they change.

Star Wars, Jedi Knight, Dark Forces and LucasArts are trademarks of Lucasfilm Ltd. This project is not affiliated with or endorsed by Lucasfilm, Disney or any of the engines' authors.
