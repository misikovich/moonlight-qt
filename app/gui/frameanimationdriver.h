#pragma once

#include <QAnimationDriver>
#include <QElapsedTimer>
#include <QTimer>

class QQuickWindow;

// Advances animations right after each frame of a window was shown. The basic render
// loop of Qt Quick uses a 16 ms timer instead, which doesn't match any display and is
// too slow for the ones with a high refresh rate.
class FrameAnimationDriver : public QAnimationDriver
{
    Q_OBJECT

public:
    explicit FrameAnimationDriver(QObject* parent = nullptr);

    void setWindow(QQuickWindow* window);

    void advance() override;

protected:
    void start() override;
    void stop() override;

private slots:
    void handleFrameSwapped();

private:
    int frameInterval() const;

    QQuickWindow* m_Window;
    QTimer m_Timer;
    QElapsedTimer m_LastAdvance;
};
