// Added: entire file. Which game this app runs.
//
// JKiOS is one app for the Jedi Knight series. At launch it asks which game
// to play (iosApp_ChooseGame, called from main() before anything reads
// argv); Mysteries of the Sith then starts the way -motsCompat does on a
// desktop. Each game keeps its data and saves in its own folder of the app's
// Documents (jk1, mots), so they never mix. Switching games means closing the
// app; the in-game "Expansions & Mods" switch is hidden on iOS.
//
// A bundle made by packaging/ios/make_mots_app.sh (the older separate OpenMoTS
// app) still works: its Info.plist has OpenJKDF2Game = mots, which skips the
// picker and always starts Mysteries of the Sith.

#ifndef _PLATFORM_IOS_IOSAPP_H
#define _PLATFORM_IOS_IOSAPP_H

#ifdef TARGET_IOS

#ifdef __cplusplus
extern "C" {
#endif

#define IOSAPP_GAME_DF2  0
#define IOSAPP_GAME_MOTS 1

// Shows the game picker once per launch (does nothing in a bundle that names
// its game). Call it before iosApp_IsMots.
void iosApp_ChooseGame(void);

// IOSAPP_GAME_DF2 or IOSAPP_GAME_MOTS.
int iosApp_ChosenGame(void);

// 1 when this launch plays Mysteries of the Sith, else 0.
int iosApp_IsMots(void);

#ifdef __cplusplus
}
#endif

#endif // TARGET_IOS

#endif // _PLATFORM_IOS_IOSAPP_H
