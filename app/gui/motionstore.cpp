#include "motionstore.h"

#include <QClipboard>
#include <QEasingCurve>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>

#define SER_MOTION "motion"

// QEasingCurve has a buffer of this size and doesn't check it
#define MAX_SEGMENTS 10

MotionStore* MotionStore::get()
{
    // Never deleted, because QML and the stream may both still use it at exit
    static MotionStore* store = new MotionStore();
    return store;
}

MotionStore::MotionStore()
{
    const QByteArray json = QSettings().value(SER_MOTION).toString().toUtf8();
    m_State = QJsonDocument::fromJson(json).object().toVariantMap();
}

void MotionStore::setState(const QVariantMap& state)
{
    if (m_State == state) {
        return;
    }
    m_State = state;

    QSettings settings;
    if (state.isEmpty()) {
        settings.remove(SER_MOTION);
    }
    else {
        const QJsonDocument json(QJsonObject::fromVariantMap(state));
        settings.setValue(SER_MOTION, QString::fromUtf8(json.toJson(QJsonDocument::Compact)));
    }
    emit stateChanged();
}

void MotionStore::copy(const QString& text) const
{
    QGuiApplication::clipboard()->setText(text);
}

QVariantMap MotionStore::token(const QString& id) const
{
    return m_State.value("tokens").toMap().value(id).toMap();
}

int MotionStore::ms(const QString& id, int defaultMs) const
{
    const double speed = qBound(0.01, m_State.value("speed", 1.0).toDouble(), 100.0);
    const double ms = token(id).value("ms", defaultMs).toDouble();

    // Callers divide by this
    return qMax(1, qRound(ms / speed));
}

double MotionStore::ease(const QString& id, double time, double defaultProgress) const
{
    const QVariantList points = token(id).value("points").toList();
    if (points.isEmpty() || points.size() % 6 != 0 || points.size() > 6 * MAX_SEGMENTS) {
        return defaultProgress;
    }

    QEasingCurve curve(QEasingCurve::BezierSpline);
    for (int i = 0; i < points.size(); i += 6) {
        curve.addCubicBezierSegment(QPointF(points[i].toDouble(), points[i + 1].toDouble()),
                                    QPointF(points[i + 2].toDouble(), points[i + 3].toDouble()),
                                    QPointF(points[i + 4].toDouble(), points[i + 5].toDouble()));
    }
    return curve.valueForProgress(qBound(0.0, time, 1.0));
}
