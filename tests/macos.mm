// What the tests need from AppKit
#include "SDL_compat.h"
#include <SDL_syswm.h>

#import <AppKit/AppKit.h>

static NSWindow* nativeWindow(SDL_Window* window)
{
    SDL_SysWMinfo info;
    SDL_VERSION(&info.version);
    return SDL_GetWindowWMInfo(window, &info) ? info.info.cocoa.window : nil;
}

double nativeOpacity(SDL_Window* window)
{
    return nativeWindow(window).alphaValue;
}

// What macOS sends when a window becomes fullscreen
void sendFullScreenNotification(SDL_Window* window, bool entered)
{
    [NSNotificationCenter.defaultCenter postNotificationName:entered ? NSWindowDidEnterFullScreenNotification
                                                                     : NSWindowWillEnterFullScreenNotification
                                                      object:nativeWindow(window)];
}
