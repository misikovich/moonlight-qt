#pragma once

#include <QObject>
#include <QStringList>
#include <QVariantMap>

// Keeps what was changed in the motion panel, and passes it on to the animations
// that are drawn in C++. gui/console/Motion.qml knows the defaults of all the others.
class MotionStore : public QObject
{
    Q_OBJECT

    // {speed, styles: {group: style}, tokens: {id: {ms, curve, handles, points}}}
    Q_PROPERTY(QVariantMap state READ state WRITE setState NOTIFY stateChanged)

    Q_PROPERTY(bool toolsEnabled READ toolsEnabled CONSTANT)

public:
    static MotionStore* get();

    // Whether this is a dev build, which has the motion panel and StreamTuner.
    // Other builds always use the defaults, even if something was changed before.
    static bool toolsEnabled();

    QVariantMap state() const { return m_State; }
    void setState(const QVariantMap& state);

    Q_INVOKABLE void copy(const QString& text) const;

    // Duration of an animation, or the default if it wasn't changed
    int ms(const QString& id, int defaultMs) const;

    // Progress of an animation at a time from 0 to 1, or the default if its curve wasn't changed
    double ease(const QString& id, double time, double defaultProgress) const;

    // Motion.qml describes the animations of the stream and the built-in curves here, for
    // StreamTuner: [{id, name, ms, curve}] and [{name, points}]
    Q_INVOKABLE void describe(const QVariantList& tokens, const QVariantList& curves);

    double speed() const;
    void setSpeed(double speed);

    // Settings of a described token, without the speed
    QString tokenName(const QString& id) const;
    int tokenMs(const QString& id) const;
    QString tokenCurve(const QString& id) const;
    bool isTokenChanged(const QString& id) const;
    void setTokenMs(const QString& id, int ms);
    void setTokenCurve(const QString& id, const QString& name);
    void resetToken(const QString& id);
    double easeToken(const QString& id, double time) const;

    // Names of the built-in curves
    QStringList curveNames() const;

    // A curve that was drawn in the motion panel: {curve, handles, points}
    QVariantMap customCurve(const QString& id) const;
    void setCustomCurve(const QString& id, const QVariantMap& curve);

signals:
    void stateChanged();

private:
    MotionStore();

    QVariantMap token(const QString& id) const;
    void setToken(const QString& id, const QVariantMap& change);
    QVariantList curvePoints(const QString& name) const;

    QVariantMap m_State;
    QVariantMap m_Tokens; // By id
    QVariantList m_Curves;
};
