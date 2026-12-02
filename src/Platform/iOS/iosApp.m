// Added: entire file. See iosApp.h.
// Written to work with or without ARC, like iosTouch.m.

#ifdef TARGET_IOS

#import <Foundation/Foundation.h>

// No engine headers here: types.h typedefs BOOL as int, which collides with
// Objective-C's BOOL. SDL's own header is fine (it uses bool).
#include <SDL.h>

#include "Platform/iOS/iosApp.h"

// JKiOS: the game picked at launch (iosApp_ChooseGame), -1 until then.
static int iosApp_chosenGame = -1;

static NSString* const kIosAppLastGameKey = @"JKiOSLastGame";

// The OpenJKDF2Game key of a bundle made by make_mots_app.sh: 1 = mots,
// 0 = some other value, -1 = no key (the JKiOS app itself).
static int iosApp_BundleGame(void)
{
    static int bundleGame = -2;

    if (bundleGame == -2) {
        @autoreleasepool {
            id game = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"OpenJKDF2Game"];
            if (![game isKindOfClass:[NSString class]]) {
                bundleGame = -1;
            }
            else {
                bundleGame = ([(NSString*)game caseInsensitiveCompare:@"mots"] == NSOrderedSame) ? 1 : 0;
            }
        }
    }
    return bundleGame;
}

int iosApp_IsMots(void)
{
    int bundleGame = iosApp_BundleGame();
    if (bundleGame >= 0) {
        return bundleGame;
    }
    return iosApp_chosenGame == IOSAPP_GAME_MOTS ? 1 : 0;
}

int iosApp_ChosenGame(void)
{
    if (iosApp_BundleGame() >= 0) {
        return iosApp_BundleGame() ? IOSAPP_GAME_MOTS : IOSAPP_GAME_DF2;
    }
    return iosApp_chosenGame < 0 ? IOSAPP_GAME_DF2 : iosApp_chosenGame;
}

void iosApp_ChooseGame(void)
{
    // A bundle that names its game (the old separate OpenMoTS app) starts it
    // straight away, and the picker only ever shows once per launch.
    if (iosApp_BundleGame() >= 0 || iosApp_chosenGame >= 0) {
        return;
    }

    int lastGame = IOSAPP_GAME_DF2;
    @autoreleasepool {
        NSInteger saved = [[NSUserDefaults standardUserDefaults] integerForKey:kIosAppLastGameKey];
        if (saved == IOSAPP_GAME_MOTS) {
            lastGame = IOSAPP_GAME_MOTS;
        }
    }

    // In release order. Each game has its own folder for its files and
    // saves (Files > On My iPhone > JKiOS > jk1, mots); close the app to
    // switch games.
    const SDL_MessageBoxButtonData buttons[] = {
        { lastGame == IOSAPP_GAME_DF2 ? SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT : 0,
          IOSAPP_GAME_DF2, "Dark Forces II: Jedi Knight" },
        { lastGame == IOSAPP_GAME_MOTS ? SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT : 0,
          IOSAPP_GAME_MOTS, "Mysteries of the Sith" },
    };
    const SDL_MessageBoxData data = {
        SDL_MESSAGEBOX_INFORMATION,
        NULL,
        "JKiOS",
        "Choose a game.\n\n"
        "Each game keeps its own files and saves in Files > JKiOS "
        "(jk1 for Dark Forces II, mots for Mysteries of the Sith). "
        "Close the app to switch games.\n\n"
        "Coming later: Dark Forces, Jedi Outcast, Jedi Academy.",
        SDL_arraysize(buttons),
        buttons,
        NULL
    };

    int buttonId = -1;
    if (!SDL_ShowMessageBox(&data, &buttonId) || buttonId < 0) {
        // No picker (or it was dismissed): the game played last.
        buttonId = lastGame;
    }
    iosApp_chosenGame = (buttonId == IOSAPP_GAME_MOTS) ? IOSAPP_GAME_MOTS : IOSAPP_GAME_DF2;

    @autoreleasepool {
        [[NSUserDefaults standardUserDefaults] setInteger:iosApp_chosenGame forKey:kIosAppLastGameKey];
    }
}

#endif // TARGET_IOS
