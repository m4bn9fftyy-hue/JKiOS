// Added: entire file. See iosApp.h.
// Written to work with or without ARC, like iosTouch.m.

#ifdef TARGET_IOS

#import <Foundation/Foundation.h>
#include <stdlib.h>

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

// Another engine's game (docs/jkios/PLAN.md): its dylib in Frameworks, the
// value for JKiOSEngine, and its JKiOSLastGame number.
typedef struct {
    const char* label;
    NSString* engine;
    int game;
} iosApp_OtherGame;

static const iosApp_OtherGame iosApp_aOtherGames[] = {
    { "Jedi Outcast", @"openjo_sp", 2 },
    { "Jedi Academy", @"openjk_sp", 3 },
};

static int iosApp_HasEngine(NSString* engine)
{
    NSString* path = [[[NSBundle mainBundle] privateFrameworksPath]
                      stringByAppendingPathComponent:[engine stringByAppendingString:@".dylib"]];
    return [[NSFileManager defaultManager] fileExistsAtPath:path] ? 1 : 0;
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
    // saves (Files > On My iPhone > JKiOS); close the app to switch games.
    SDL_MessageBoxButtonData buttons[2 + SDL_arraysize(iosApp_aOtherGames)];
    int numButtons = 0;
    buttons[numButtons++] = (SDL_MessageBoxButtonData){
        lastGame == IOSAPP_GAME_DF2 ? SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT : 0,
        IOSAPP_GAME_DF2, "Dark Forces II: Jedi Knight" };
    buttons[numButtons++] = (SDL_MessageBoxButtonData){
        lastGame == IOSAPP_GAME_MOTS ? SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT : 0,
        IOSAPP_GAME_MOTS, "Mysteries of the Sith" };
    for (size_t i = 0; i < SDL_arraysize(iosApp_aOtherGames); i++) {
        if (iosApp_HasEngine(iosApp_aOtherGames[i].engine)) {
            buttons[numButtons++] = (SDL_MessageBoxButtonData){
                0, iosApp_aOtherGames[i].game, iosApp_aOtherGames[i].label };
        }
    }

    const SDL_MessageBoxData data = {
        SDL_MESSAGEBOX_INFORMATION,
        NULL,
        "JKiOS",
        "Choose a game.\n\n"
        "Each game keeps its own files and saves in Files > JKiOS "
        "(jk1 for Dark Forces II, mots for Mysteries of the Sith, "
        "jo for Jedi Outcast, ja for Jedi Academy). "
        "Close the app to switch games.",
        numButtons,
        buttons,
        NULL
    };

    int buttonId = -1;
    if (!SDL_ShowMessageBox(&data, &buttonId) || buttonId < 0) {
        // No picker (or it was dismissed): the game played last.
        buttonId = lastGame;
    }

    // A game of another engine: remember it, and start it on the next launch.
    for (size_t i = 0; i < SDL_arraysize(iosApp_aOtherGames); i++) {
        if (buttonId == iosApp_aOtherGames[i].game) {
            @autoreleasepool {
                NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
                [defaults setObject:iosApp_aOtherGames[i].engine forKey:@"JKiOSEngine"];
                [defaults setInteger:iosApp_aOtherGames[i].game forKey:kIosAppLastGameKey];
                [defaults synchronize];
            }
            char msg[256];
            SDL_snprintf(msg, sizeof(msg),
                         "%s starts the next time JKiOS opens.\n\n"
                         "Close JKiOS (swipe it away in the app switcher) and open it again.",
                         iosApp_aOtherGames[i].label);
            SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_INFORMATION, "JKiOS", msg, NULL);
            exit(0);
        }
    }

    iosApp_chosenGame = (buttonId == IOSAPP_GAME_MOTS) ? IOSAPP_GAME_MOTS : IOSAPP_GAME_DF2;

    @autoreleasepool {
        NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
        [defaults setInteger:iosApp_chosenGame forKey:kIosAppLastGameKey];
        [defaults setObject:@"df2" forKey:@"JKiOSEngine"];
    }
}

#endif // TARGET_IOS
