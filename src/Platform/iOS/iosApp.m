// Added: entire file. See iosApp.h.
// Written to work with or without ARC, like iosTouch.m.

#ifdef TARGET_IOS

#import <Foundation/Foundation.h>
#include <stdlib.h>
#include <dlfcn.h>
#include <string.h>

// No engine headers here: types.h typedefs BOOL as int, which collides with
// Objective-C's BOOL. SDL's own header is fine (it uses bool).
#include <SDL.h>

#include "Platform/iOS/iosApp.h"
#include "Platform/iOS/iosLauncher.h"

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
// game's label, and its JKiOSLastGame number.
typedef struct {
    const char* label;
    NSString* engine;
    int game;
} iosApp_OtherGame;

static const iosApp_OtherGame iosApp_aOtherGames[] = {
    { "Jedi Outcast", @"openjo_sp", 2 },
    { "Jedi Academy", @"openjk_sp", 3 },
};

// The Force Engine, listed before the others (release order)
static const iosApp_OtherGame iosApp_darkForces = { "Dark Forces", @"tfe", 4 };

static int iosApp_HasEngine(NSString* engine)
{
    NSString* path = [[[NSBundle mainBundle] privateFrameworksPath]
                      stringByAppendingPathComponent:[engine stringByAppendingString:@".dylib"]];
    return [[NSFileManager defaultManager] fileExistsAtPath:path] ? 1 : 0;
}

typedef int (*iosApp_EngineRun)(int argc, char* argv[]);

// Loads another engine's dylib from Frameworks and runs its game. Returns
// only if the engine can't be loaded (after saying so) or the game ends.
static int iosApp_RunEngine(NSString* engine, const char* label)
{
    NSString* path = [[[NSBundle mainBundle] privateFrameworksPath]
                      stringByAppendingPathComponent:[engine stringByAppendingString:@".dylib"]];
    void* handle = dlopen([path fileSystemRepresentation], RTLD_NOW | RTLD_LOCAL);
    iosApp_EngineRun run = handle ? (iosApp_EngineRun)dlsym(handle, "jkios_engine_run") : NULL;
    if (!run) {
        char msg[512];
        SDL_snprintf(msg, sizeof(msg), "%s couldn't start: %s", label, handle ? "no jkios_engine_run" : dlerror());
        SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, "JKiOS", msg, NULL);
        return 1;
    }
    // The engine finds its renderer and game library next to the app's
    // executable, from argv[0]
    NSString* exe = [[NSBundle mainBundle] executablePath];
    char* argv[2] = { strdup([exe fileSystemRepresentation]), NULL };
    int code = run(1, argv);
    if (code != 0) {
        // An engine that stops at startup returns quietly; say so instead of
        // just closing the app.
        char msg[512];
        SDL_snprintf(msg, sizeof(msg), "%s stopped (code %d).%s", label, code,
                     [engine isEqualToString:@"tfe"]
                         ? " Details: Files > JKiOS > df > tfe > jkios_tfe_boot.txt and the_force_engine_log.txt."
                         : "");
        SDL_ShowSimpleMessageBox(SDL_MESSAGEBOX_ERROR, "JKiOS", msg, NULL);
    }
    return code;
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
        if (saved >= IOSAPP_GAME_MOTS && saved <= 4) {
            lastGame = (int)saved;
        }
    }

    // In release order. Each game has its own folder for its files and
    // saves (Files > On My iPhone > JKiOS); close the app to switch games.
    SDL_MessageBoxButtonData buttons[3 + SDL_arraysize(iosApp_aOtherGames)];
    int numButtons = 0;
    // Dark Forces (1995) first, when its engine is in the app
    if (iosApp_HasEngine(iosApp_darkForces.engine)) {
        buttons[numButtons++] = (SDL_MessageBoxButtonData){
            lastGame == iosApp_darkForces.game ? SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT : 0,
            iosApp_darkForces.game, iosApp_darkForces.label };
    }
    buttons[numButtons++] = (SDL_MessageBoxButtonData){
        lastGame == IOSAPP_GAME_DF2 ? SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT : 0,
        IOSAPP_GAME_DF2, "Dark Forces II: Jedi Knight" };
    buttons[numButtons++] = (SDL_MessageBoxButtonData){
        lastGame == IOSAPP_GAME_MOTS ? SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT : 0,
        IOSAPP_GAME_MOTS, "Mysteries of the Sith" };
    for (size_t i = 0; i < SDL_arraysize(iosApp_aOtherGames); i++) {
        if (iosApp_HasEngine(iosApp_aOtherGames[i].engine)) {
            buttons[numButtons++] = (SDL_MessageBoxButtonData){
                lastGame == iosApp_aOtherGames[i].game ? SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT : 0,
                iosApp_aOtherGames[i].game, iosApp_aOtherGames[i].label };
        }
    }

    const SDL_MessageBoxData data = {
        SDL_MESSAGEBOX_INFORMATION,
        NULL,
        "JKiOS",
        "Choose a game.\n\n"
        "Each game keeps its own files and saves in Files > JKiOS "
        "(jk1 for Dark Forces II, mots for Mysteries of the Sith, "
        "jo for Jedi Outcast, ja for Jedi Academy, df for Dark Forces). "
        "Close the app to switch games.",
        numButtons,
        buttons,
        NULL
    };

    // The Star Wars-themed launcher (iosLauncher.m); the plain message box
    // above only if it can't be shown.
    iosLauncherGame launcherGames[SDL_arraysize(buttons)];
    int launcherSelected = 0;
    for (int i = 0; i < numButtons; i++) {
        const char* subtitle = "";
        switch (buttons[i].buttonID) {
            case 4: subtitle = "1995  ·  Files › JKiOS › df"; break;
            case IOSAPP_GAME_DF2: subtitle = "1997  ·  Files › JKiOS › jk1"; break;
            case IOSAPP_GAME_MOTS: subtitle = "1998  ·  Files › JKiOS › mots"; break;
            case 2: subtitle = "2002  ·  Files › JKiOS › jo › base"; break;
            case 3: subtitle = "2003  ·  Files › JKiOS › ja › base"; break;
        }
        launcherGames[i] = (iosLauncherGame){ buttons[i].text, subtitle, buttons[i].buttonID };
        if (buttons[i].flags & SDL_MESSAGEBOX_BUTTON_RETURNKEY_DEFAULT) {
            launcherSelected = i;
        }
    }
    int buttonId = iosLauncher_Choose(launcherGames, numButtons, launcherSelected);
    if (buttonId < 0 && (!SDL_ShowMessageBox(&data, &buttonId) || buttonId < 0)) {
        // No picker (or it was dismissed): the game played last.
        buttonId = lastGame;
    }

    if (buttonId == iosApp_darkForces.game) {
        @autoreleasepool {
            [[NSUserDefaults standardUserDefaults] setInteger:iosApp_darkForces.game forKey:kIosAppLastGameKey];
        }
        exit(iosApp_RunEngine(iosApp_darkForces.engine, iosApp_darkForces.label));
    }

    // A game of another engine: run that engine here, in this process. Its
    // dylib's jkios_engine_run never returns while the game runs; this
    // engine (OpenJKDF2) hasn't started anything yet, so nothing is shared.
    for (size_t i = 0; i < SDL_arraysize(iosApp_aOtherGames); i++) {
        if (buttonId == iosApp_aOtherGames[i].game) {
            @autoreleasepool {
                [[NSUserDefaults standardUserDefaults] setInteger:iosApp_aOtherGames[i].game forKey:kIosAppLastGameKey];
            }
            exit(iosApp_RunEngine(iosApp_aOtherGames[i].engine, iosApp_aOtherGames[i].label));
        }
    }

    iosApp_chosenGame = (buttonId == IOSAPP_GAME_MOTS) ? IOSAPP_GAME_MOTS : IOSAPP_GAME_DF2;

    @autoreleasepool {
        NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
        [defaults setInteger:iosApp_chosenGame forKey:kIosAppLastGameKey];
    }
}

#endif // TARGET_IOS
