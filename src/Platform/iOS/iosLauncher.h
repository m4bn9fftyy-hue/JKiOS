// Added: entire file. JKiOS's Star Wars–themed game launcher (UIKit), shown
// at launch before any engine starts (iosApp_ChooseGame).
//
// A starfield with the games in release order. Moving the selection fires a
// blaster bolt to the new game with a zap; choosing a game ignites a
// lightsaber across it with a hum, then the stars stretch into a jump to
// lightspeed. Touch (tap a game) and game controllers (d-pad / stick, A).
// Every picture and sound is drawn or synthesised here: no Star Wars assets.

#ifndef _PLATFORM_IOS_IOSLAUNCHER_H
#define _PLATFORM_IOS_IOSLAUNCHER_H

#ifdef TARGET_IOS

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    const char* title;    // e.g. "Dark Forces II: Jedi Knight"
    const char* subtitle; // e.g. "1997 · Files › JKiOS › jk1"
    int id;               // returned when chosen
} iosLauncherGame;

// Shows the launcher and returns the chosen game's id, or -1 if it couldn't
// be shown (then the caller falls back to a plain picker). Blocks, running
// the main run loop, until a game is chosen.
int iosLauncher_Choose(const iosLauncherGame* games, int count, int selectedIndex);

#ifdef __cplusplus
}
#endif

#endif // TARGET_IOS

#endif // _PLATFORM_IOS_IOSLAUNCHER_H
