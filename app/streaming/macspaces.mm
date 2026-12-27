#include <QEventLoop>
#include <QTimer>
#include <QWindow>

#include "SDL_compat.h"
#include <SDL_syswm.h>

#import <AppKit/AppKit.h>

// Waits until macOS shows the space of a window that was just ordered to the front.
// The timeout is only for the case that macOS decides not to go there.
void waitForSpaceOfWindow(QWindow* window, int timeoutMs)
{
    NSWindow* nsWindow = reinterpret_cast<NSView*>(window->winId()).window;
    if (!NSApp.active || nsWindow.onActiveSpace) {
        return;
    }

    QEventLoop loop;
    QEventLoop* loopPtr = &loop;
    NSNotificationCenter* center = NSWorkspace.sharedWorkspace.notificationCenter;
    id observer = [center addObserverForName:NSWorkspaceActiveSpaceDidChangeNotification
                                      object:nil
                                       queue:nil
                                  usingBlock:^(NSNotification*) {
        if (nsWindow.onActiveSpace) {
            loopPtr->quit();
        }
    }];
    QTimer::singleShot(timeoutMs, &loop, &QEventLoop::quit);
    loop.exec(QEventLoop::ExcludeUserInputEvents);
    [center removeObserver:observer];
}

static NSWindow* s_HiddenWindow;
static id s_HiddenWindowObservers[2];

// SDL shows a window with its title bar and its windowed size before macOS makes it fullscreen,
// and macOS keeps showing a picture of that until the window draws something in its new size.
// SDL also makes the window opaque twice on the way, so SDL_SetWindowOpacity() isn't enough.
void hideUntilFirstFrame(SDL_Window* window)
{
    SDL_SysWMinfo info;
    SDL_VERSION(&info.version);
    if (!SDL_GetWindowWMInfo(window, &info)) {
        return;
    }

    // macOS may treat a window that is fully transparent as covered
    static const CGFloat k_HiddenAlpha = 0.01;

    s_HiddenWindow = [info.info.cocoa.window retain];
    s_HiddenWindow.alphaValue = k_HiddenAlpha;

    // SDL observes the same notifications, but it did so first, so it is called first
    NSString* const names[] = { NSWindowWillEnterFullScreenNotification, NSWindowDidEnterFullScreenNotification };
    for (int i = 0; i < 2; i++) {
        s_HiddenWindowObservers[i] =
                [[NSNotificationCenter.defaultCenter addObserverForName:names[i]
                                                                 object:s_HiddenWindow
                                                                  queue:nil
                                                             usingBlock:^(NSNotification* notification) {
            static_cast<NSWindow*>(notification.object).alphaValue = k_HiddenAlpha;
        }] retain];
    }
}

void showFirstFrame()
{
    for (id& observer : s_HiddenWindowObservers) {
        if (observer != nil) {
            [NSNotificationCenter.defaultCenter removeObserver:observer];
            [observer release];
            observer = nil;
        }
    }

    s_HiddenWindow.alphaValue = 1;
    [s_HiddenWindow release];
    s_HiddenWindow = nil;
}
