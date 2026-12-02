// Added: entire file. JKiOS's real main(): picks which engine this launch runs.
// See docs/jkios/PLAN.md (Step 2).
//
// iOS runs UIApplicationMain once per process, and each engine brings its own
// SDL. So the engine is chosen here, before any of them starts:
//   - "df2" (the default): OpenJKDF2, linked into this executable, started
//     through SDL3's SDL_RunApp as SDL_main.h would have done (main.c is built
//     with SDL_MAIN_NOIMPL). It plays Dark Forces II or Mysteries of the Sith.
//   - any other engine: Frameworks/<name>.dylib, loaded with dlopen; its
//     jkios_engine_main(argc, argv) runs that engine's own SDL app loop.
// JKiOSEngine (NSUserDefaults) names the engine; the game picker sets it.

#ifdef TARGET_IOS

#import <Foundation/Foundation.h>
#include <dlfcn.h>
// SDL_MAIN_HANDLED: declares SDL_RunApp and SDL_main without renaming this
// file's main() (main.c's main() is SDL_main).
#define SDL_MAIN_HANDLED
#include <SDL.h>
#include <SDL_main.h>

typedef int (*jkios_engine_main_t)(int argc, char* argv[]);

static int jkios_RunEngineDylib(NSString* name, int argc, char* argv[])
{
    NSString* path = [[[NSBundle mainBundle] privateFrameworksPath]
                      stringByAppendingPathComponent:[name stringByAppendingString:@".dylib"]];
    void* handle = dlopen([path fileSystemRepresentation], RTLD_NOW | RTLD_LOCAL);
    if (!handle) {
        NSLog(@"JKiOS: can't load %@: %s", path, dlerror());
        return -1;
    }
    jkios_engine_main_t entry = (jkios_engine_main_t)dlsym(handle, "jkios_engine_main");
    if (!entry) {
        NSLog(@"JKiOS: %@ has no jkios_engine_main", path);
        return -1;
    }
    return entry(argc, argv);
}

int main(int argc, char* argv[])
{
    NSString* engine = nil;
    @autoreleasepool {
        id saved = [[NSUserDefaults standardUserDefaults] objectForKey:@"JKiOSEngine"];
        if ([saved isKindOfClass:[NSString class]]) {
            engine = [(NSString*)saved copy];
        }
    }

    if (engine.length && ![engine isEqualToString:@"df2"]) {
        int ret = jkios_RunEngineDylib(engine, argc, argv);
        if (ret != -1) {
            return ret;
        }
        // Missing or broken engine: forget it and fall back to OpenJKDF2,
        // whose picker can choose again.
        @autoreleasepool {
            [[NSUserDefaults standardUserDefaults] setObject:@"df2" forKey:@"JKiOSEngine"];
        }
    }

    return SDL_RunApp(argc, argv, SDL_main, NULL);
}

#endif // TARGET_IOS
