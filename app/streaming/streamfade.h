#pragma once

#include <QImage>
#include <QSize>

#include "SDL_compat.h"

#include <functional>

namespace Overlay {
class OverlayManager;
}

// Fades the stream in from black when it starts and out to black when it ends.
// It borrows the overlay of the stream menu, so only one of them can be active.
// Nothing happens on renderers that can't draw this overlay.
class StreamFade
{
public:
    explicit StreamFade(Overlay::OverlayManager& overlayManager);

    // Covers the stream until its first frame was rendered, then fades it in.
    // Requires calls to tick() while isActive() returns true.
    void fadeIn(SDL_Window* window);
    bool isActive() const;
    void tick(bool frameRendered);

    // Draws the current state again for a new window size or renderer
    void refresh();

    // Shows the stream right away
    void cancel();

    // Fades to black and returns when done. menu is the visible part of the stream
    // menu, which fades along. pump is called repeatedly and has to wait for a moment.
    void fadeOut(SDL_Window* window, const QImage& menu, const std::function<void()>& pump);

    // Size of the window in pixels rather than points
    static QSize drawableSize(SDL_Window* window);

    // Creates a surface for a pre-rendered overlay. Returns nullptr on failure.
    static SDL_Surface* createSurface(int width, int height);

private:
    bool isSupported() const;
    void present(double darkness, const QImage& menu = QImage());

    enum class State
    {
        Idle,
        Covered,
        FadingIn,
    };

    Overlay::OverlayManager& m_OverlayManager;
    SDL_Window* m_Window;
    State m_State;
    Uint32 m_StartTime;
    Uint32 m_LastTick;
    double m_Darkness;
};
