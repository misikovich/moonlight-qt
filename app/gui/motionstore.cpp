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
    if (!toolsEnabled()) {
        return;
    }

    const QByteArray json = QSettings().value(SER_MOTION).toString().toUtf8();
    m_State = QJsonDocument::fromJson(json).object().toVariantMap();
}

bool MotionStore::toolsEnabled()
{
#ifdef MOTION_TOOLS
    return true;
#else
    return false;
#endif
}

void MotionStore::setState(const QVariantMap& state)
{
    if (!toolsEnabled() || m_State == state) {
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

static double easePoints(const QVariantList& points, double time, double defaultProgress)
{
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

double MotionStore::ease(const QString& id, double time, double defaultProgress) const
{
    return easePoints(token(id).value("points").toList(), time, defaultProgress);
}

double MotionStore::easeToken(const QString& id, double time) const
{
    return ease(id, time, easePoints(curvePoints(tokenCurve(id)), time, time));
}

void MotionStore::describe(const QVariantList& tokens, const QVariantList& curves)
{
    m_Tokens.clear();
    for (const QVariant& token : tokens) {
        m_Tokens[token.toMap().value("id").toString()] = token;
    }
    m_Curves = curves;
}

double MotionStore::speed() const
{
    return m_State.value("speed", 1.0).toDouble();
}

void MotionStore::setSpeed(double speed)
{
    QVariantMap state = m_State;
    if (speed == 1) {
        state.remove("speed");
    }
    else {
        state["speed"] = speed;
    }
    setState(state);
}

QString MotionStore::tokenName(const QString& id) const
{
    return m_Tokens.value(id).toMap().value("name", id).toString();
}

int MotionStore::tokenMs(const QString& id) const
{
    return qRound(token(id).value("ms", m_Tokens.value(id).toMap().value("ms")).toDouble());
}

QString MotionStore::tokenCurve(const QString& id) const
{
    return token(id).value("curve", m_Tokens.value(id).toMap().value("curve")).toString();
}

bool MotionStore::isTokenChanged(const QString& id) const
{
    return !token(id).isEmpty();
}

// Only differences from the defaults are kept, like in Motion.qml
void MotionStore::setToken(const QString& id, const QVariantMap& change)
{
    QVariantMap tokens = m_State.value("tokens").toMap();
    if (change.isEmpty()) {
        tokens.remove(id);
    }
    else {
        tokens[id] = change;
    }

    QVariantMap state = m_State;
    if (tokens.isEmpty()) {
        state.remove("tokens");
    }
    else {
        state["tokens"] = tokens;
    }
    setState(state);
}

void MotionStore::setTokenMs(const QString& id, int ms)
{
    QVariantMap change = token(id);
    if (ms == m_Tokens.value(id).toMap().value("ms").toInt()) {
        change.remove("ms");
    }
    else {
        change["ms"] = ms;
    }
    setToken(id, change);
}

void MotionStore::setTokenCurve(const QString& id, const QString& name)
{
    QVariantMap change = token(id);
    change.remove("curve");
    change.remove("handles");
    change.remove("points");
    if (name != m_Tokens.value(id).toMap().value("curve").toString()) {
        change["curve"] = name;
        change["points"] = curvePoints(name);
    }
    setToken(id, change);
}

void MotionStore::resetToken(const QString& id)
{
    setToken(id, QVariantMap());
}

QVariantMap MotionStore::customCurve(const QString& id) const
{
    QVariantMap curve = token(id);
    curve.remove("ms");
    return curve;
}

void MotionStore::setCustomCurve(const QString& id, const QVariantMap& curve)
{
    QVariantMap change = token(id);
    for (auto it = curve.constBegin(); it != curve.constEnd(); ++it) {
        change[it.key()] = it.value();
    }
    setToken(id, change);
}

QStringList MotionStore::curveNames() const
{
    QStringList names;
    for (const QVariant& curve : m_Curves) {
        names.append(curve.toMap().value("name").toString());
    }
    return names;
}

QVariantList MotionStore::curvePoints(const QString& name) const
{
    for (const QVariant& curve : m_Curves) {
        if (curve.toMap().value("name").toString() == name) {
            return curve.toMap().value("points").toList();
        }
    }
    return QVariantList();
}
