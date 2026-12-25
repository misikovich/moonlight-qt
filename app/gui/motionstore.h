#pragma once

#include <QObject>
#include <QVariantMap>

// Keeps what was changed in the motion panel, and passes it on to the animations
// that are drawn in C++. gui/console/Motion.qml knows the defaults of all the others.
class MotionStore : public QObject
{
    Q_OBJECT

    // {speed, styles: {group: style}, tokens: {id: {ms, curve, handles, points}}}
    Q_PROPERTY(QVariantMap state READ state WRITE setState NOTIFY stateChanged)

public:
    static MotionStore* get();

    QVariantMap state() const { return m_State; }
    void setState(const QVariantMap& state);

    Q_INVOKABLE void copy(const QString& text) const;

    // Duration of an animation, or the default if it wasn't changed
    int ms(const QString& id, int defaultMs) const;

    // Progress of an animation at a time from 0 to 1, or the default if its curve wasn't changed
    double ease(const QString& id, double time, double defaultProgress) const;

signals:
    void stateChanged();

private:
    MotionStore();

    QVariantMap token(const QString& id) const;

    QVariantMap m_State;
};
