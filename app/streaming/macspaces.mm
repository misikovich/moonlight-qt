#include <QEventLoop>
#include <QTimer>
#include <QWindow>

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
