#include "overlayslide.h"

#include <QtMath>

#include <string.h>

using namespace Overlay;

OverlaySlide::OverlaySlide()
    : m_Lock(0),
      m_From(0),
      m_Target(0),
      m_Start(0),
      m_Duration(0),
      m_Eased()
{
}

void OverlaySlide::start(double target, int durationMs, const std::function<double(double)>& ease)
{
    // The curve can come from the settings, which other threads must not read
    double eased[Steps + 1];
    for (int i = 0; i <= Steps; i++) {
        eased[i] = ease((double)i / Steps);
    }

    SDL_AtomicLock(&m_Lock);
    m_From = positionLocked(0);
    m_Target = target;
    m_Start = SDL_GetPerformanceCounter();
    m_Duration = m_From != target ? durationMs / 1000.0 : 0;
    memcpy(m_Eased, eased, sizeof(m_Eased));
    SDL_AtomicUnlock(&m_Lock);
}

void OverlaySlide::jump(double position)
{
    SDL_AtomicLock(&m_Lock);
    m_From = m_Target = position;
    m_Duration = 0;
    SDL_AtomicUnlock(&m_Lock);
}

double OverlaySlide::positionLocked(double secondsFromNow) const
{
    if (m_Duration <= 0) {
        return m_Target;
    }

    const double elapsed = (double)(SDL_GetPerformanceCounter() - m_Start) / SDL_GetPerformanceFrequency();
    const double progress = (elapsed + secondsFromNow) / m_Duration;
    if (progress >= 1) {
        return m_Target;
    }

    const double step = qMax(0.0, progress) * Steps;
    const int index = qMin((int)step, Steps - 1);
    const double eased = m_Eased[index] + (m_Eased[index + 1] - m_Eased[index]) * (step - index);
    return m_From + (m_Target - m_From) * eased;
}

double OverlaySlide::position(double secondsFromNow) const
{
    SDL_AtomicLock(&m_Lock);
    const double result = positionLocked(secondsFromNow);
    SDL_AtomicUnlock(&m_Lock);
    return result;
}

int OverlaySlide::visibleRows(int height, double secondsFromNow) const
{
    return qBound(0, qRound(height * position(secondsFromNow)), height);
}

bool OverlaySlide::isMoving() const
{
    SDL_AtomicLock(&m_Lock);
    const bool result = m_Duration > 0 &&
            (double)(SDL_GetPerformanceCounter() - m_Start) / SDL_GetPerformanceFrequency() < m_Duration;
    SDL_AtomicUnlock(&m_Lock);
    return result;
}

double OverlaySlide::target() const
{
    SDL_AtomicLock(&m_Lock);
    const double result = m_Target;
    SDL_AtomicUnlock(&m_Lock);
    return result;
}
