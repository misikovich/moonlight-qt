#include "frameanimationdriver.h"

#include <QQuickWindow>
#include <QScreen>

FrameAnimationDriver::FrameAnimationDriver(QObject* parent)
    : QAnimationDriver(parent),
      m_Window(nullptr)
{
    // The timer takes over when no frames are drawn, for example because
    // nothing visible is changing or the window is hidden
    m_Timer.setSingleShot(true);
    m_Timer.setTimerType(Qt::PreciseTimer);
    connect(&m_Timer, &QTimer::timeout, this, &FrameAnimationDriver::advance);
}

void FrameAnimationDriver::setWindow(QQuickWindow* window)
{
    m_Window = window;
    connect(window, &QQuickWindow::frameSwapped, this, &FrameAnimationDriver::handleFrameSwapped);
    connect(window, &QObject::destroyed, this, [this]() {
        m_Window = nullptr;
    });
}

int FrameAnimationDriver::frameInterval() const
{
    const qreal refreshRate = m_Window != nullptr && m_Window->screen() != nullptr ?
                m_Window->screen()->refreshRate() : 60;
    return qBound(2, qRound(1000 / qMax(refreshRate, 1.0)), 34);
}

void FrameAnimationDriver::start()
{
    QAnimationDriver::start();
    m_LastAdvance.start();
    m_Timer.start(frameInterval());
}

void FrameAnimationDriver::stop()
{
    m_Timer.stop();
    QAnimationDriver::stop();
}

void FrameAnimationDriver::advance()
{
    if (!isRunning()) {
        return;
    }

    // Leave enough time for a frame that is a little late
    m_LastAdvance.start();
    m_Timer.start(frameInterval() * 2);
    QAnimationDriver::advance();
}

void FrameAnimationDriver::handleFrameSwapped()
{
    if (!isRunning()) {
        return;
    }

    // Frames come faster than the display can show them if V-Sync isn't working
    const int remaining = frameInterval() * 3 / 4 - (int)m_LastAdvance.elapsed();
    if (remaining > 0) {
        m_Timer.start(remaining);
    }
    else {
        advance();
    }
}
