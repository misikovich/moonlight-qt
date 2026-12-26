#pragma once

#include "SDL_compat.h"

#include <functional>

namespace Overlay {

// Slides a pre-rendered overlay into the window from the bottom edge and back out.
//
// The renderer asks for the position each time it draws, so every picture shows the
// overlay where it belongs at that moment. The overlay is only uploaded once, and it
// keeps moving smoothly when the main thread is late.
class OverlaySlide
{
public:
    OverlaySlide();

    // Moves from the current position to target. ease turns the elapsed part of the
    // time into the covered part of the way. It isn't called anymore after this returns.
    void start(double target, int durationMs, const std::function<double(double)>& ease);

    // Goes to a position right away
    void jump(double position);

    // Everything below can be called on any thread. The time is in seconds from now,
    // for renderers that know when their picture will be on the screen.

    // From 0 (outside of the window) to 1 (completely visible)
    double position(double secondsFromNow = 0) const;

    // How many rows of an overlay with this height are in the window
    int visibleRows(int height, double secondsFromNow = 0) const;

    bool isMoving() const;
    double target() const;

private:
    // Enough to be off by less than a tenth of a pixel with linear interpolation
    enum { Steps = 128 };

    double positionLocked(double secondsFromNow) const;

    mutable SDL_SpinLock m_Lock;
    double m_From;
    double m_Target;
    Uint64 m_Start;
    double m_Duration; // In seconds, 0 if nothing moves
    double m_Eased[Steps + 1];
};

}
