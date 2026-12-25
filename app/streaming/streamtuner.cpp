#include "streamtuner.h"
#include "gui/motionstore.h"

#include <QGuiApplication>
#include <QPainter>

// Sizes in units of the 1280x720 design
#define BOX_WIDTH 560
#define BOX_HEIGHT 316
#define BOX_GAP 6
#define FIRST_ROW_Y 48
#define ROW_HEIGHT 39

#define MS_STEP 10
#define MAX_MS 2000

static const QColor k_TextColor(0xF5, 0xF7, 0xFF);
static const QColor k_DimTextColor(0xA9, 0xB4, 0xD6);
static const QColor k_ChangedColor(0x9C, 0xBA, 0xFF);

// Same as in MotionPanel.qml
static const double k_Speeds[] = { 0.1, 0.25, 0.5, 1, 1.5, 2 };

bool StreamTuner::s_Open = false;

static QFont boxFont(double pixelSize, bool bold = false)
{
    QFont font = QGuiApplication::font();
    font.setPixelSize(qMax(1, qRound(pixelSize)));
    font.setBold(bold);
    return font;
}

StreamTuner::StreamTuner()
    : m_Rows({
          { QString(), false },
          { "menuIn", true },
          { "menuOut", true },
          { "streamIn", false },
          { "streamOut", false },
#ifdef Q_OS_DARWIN
          { "windowFade", false },
#endif
      }),
      m_Scale(0),
      m_Hover(-1, -1),
      m_PreviewRow(-1),
      m_PreviewStart(0),
      m_Preview(0)
{
}

bool StreamTuner::isOpen() const
{
    return s_Open;
}

void StreamTuner::toggle()
{
    s_Open = !s_Open;
    m_PreviewRow = -1;
    m_Hover = QPoint(-1, -1);
    m_Image = QImage();
}

int StreamTuner::height(double u)
{
    return qRound((BOX_HEIGHT + BOX_GAP) * u);
}

const QImage& StreamTuner::image(double u)
{
    if (m_Image.isNull() || m_Scale != u) {
        m_Scale = u;
        paint();
    }
    return m_Image;
}

QRect StreamTuner::rect(double x, double y, double width, double height) const
{
    return QRect(qRound(x * m_Scale), qRound(y * m_Scale), qRound(width * m_Scale), qRound(height * m_Scale));
}

QRect StreamTuner::controlRect(int row, int control) const
{
    static const struct { int x, width; } columns[ControlMax] = {
        { 18, 182 }, { 204, 30 }, { 236, 64 }, { 302, 30 },
        { 346, 30 }, { 378, 90 }, { 470, 30 }, { 512, 30 },
    };

    if (m_Rows[row].id.isEmpty() && control > More) {
        return QRect();
    }
    return rect(columns[control].x, FIRST_ROW_Y + row * ROW_HEIGHT + 4, columns[control].width, 30);
}

QRect StreamTuner::resetRect() const
{
    return rect(BOX_WIDTH - 124, 10, 66, 30);
}

QRect StreamTuner::closeRect() const
{
    return rect(BOX_WIDTH - 48, 10, 30, 30);
}

void StreamTuner::changeMs(int row, int steps)
{
    MotionStore* store = MotionStore::get();
    if (m_Rows[row].id.isEmpty()) {
        const int count = sizeof(k_Speeds) / sizeof(k_Speeds[0]);
        int index = 0;
        while (index < count - 1 && k_Speeds[index] < store->speed()) {
            index++;
        }
        store->setSpeed(k_Speeds[qBound(0, index + steps, count - 1)]);
    }
    else {
        const int ms = store->tokenMs(m_Rows[row].id);
        store->setTokenMs(m_Rows[row].id, qBound(0, ms + steps * MS_STEP, qMax(ms, MAX_MS)));
        preview(row);
    }
}

void StreamTuner::changeCurve(int row, int steps)
{
    const QString id = m_Rows[row].id;
    if (id.isEmpty()) {
        return;
    }

    MotionStore* store = MotionStore::get();
    const QString current = store->tokenCurve(id);
    if (current == "Custom") {
        m_CustomCurves[id] = store->customCurve(id);
    }

    QStringList names = store->curveNames();
    if (m_CustomCurves.contains(id)) {
        names.append("Custom");
    }
    if (names.isEmpty()) {
        return;
    }

    const int count = names.size();
    const QString next = names[((names.indexOf(current) + steps) % count + count) % count];
    if (next == "Custom") {
        store->setCustomCurve(id, m_CustomCurves[id].toMap());
    }
    else {
        store->setTokenCurve(id, next);
    }
    preview(row);
}

void StreamTuner::preview(int row)
{
    m_PreviewRow = row;
    m_PreviewStart = SDL_GetTicks();
    m_Preview = 0;
}

bool StreamTuner::needsTick() const
{
    return s_Open && m_PreviewRow >= 0;
}

void StreamTuner::tick()
{
    if (!needsTick()) {
        return;
    }

    MotionStore* store = MotionStore::get();
    const QString id = m_Rows[m_PreviewRow].id;
    const double progress = (double)(SDL_GetTicks() - m_PreviewStart) / store->ms(id, store->tokenMs(id));
    m_Preview = progress >= 1 ? 1 : store->easeToken(id, progress);
    if (progress >= 1) {
        // The dot stays where it is
        m_PreviewRow = -1;
    }
    m_Image = QImage();
}

StreamTuner::Result StreamTuner::press(const QPoint& pos)
{
    m_Hover = pos;
    m_Image = QImage();

    if (closeRect().contains(pos)) {
        toggle();
        return Result::Changed;
    }
    if (resetRect().contains(pos)) {
        // The rest belongs to the motion panel
        MotionStore::get()->setSpeed(1);
        for (const Row& row : m_Rows) {
            if (!row.id.isEmpty()) {
                MotionStore::get()->resetToken(row.id);
            }
        }
        return Result::Changed;
    }

    for (int row = 0; row < m_Rows.size(); row++) {
        if (controlRect(row, Less).contains(pos)) {
            changeMs(row, -1);
        }
        else if (controlRect(row, More).contains(pos)) {
            changeMs(row, 1);
        }
        else if (controlRect(row, PreviousCurve).contains(pos)) {
            changeCurve(row, -1);
        }
        else if (controlRect(row, NextCurve).contains(pos) || controlRect(row, Curve).contains(pos)) {
            changeCurve(row, 1);
        }
        else if (controlRect(row, Play).contains(pos)) {
            preview(row);
            return m_Rows[row].playsMenu ? Result::PlayMenu : Result::Changed;
        }
    }
    return Result::Changed;
}

StreamTuner::Result StreamTuner::wheel(int delta)
{
    for (int row = 0; row < m_Rows.size(); row++) {
        if (controlRect(row, Less).united(controlRect(row, More)).contains(m_Hover)) {
            changeMs(row, delta);
        }
        else if (controlRect(row, PreviousCurve).united(controlRect(row, NextCurve)).contains(m_Hover)) {
            changeCurve(row, -delta);
        }
        else {
            continue;
        }
        m_Image = QImage();
        return Result::Changed;
    }
    return Result::None;
}

bool StreamTuner::hover(const QPoint& pos)
{
    // Draw only when the cursor enters or leaves a button
    auto buttonAt = [this](const QPoint& point) {
        if (closeRect().contains(point)) {
            return closeRect();
        }
        if (resetRect().contains(point)) {
            return resetRect();
        }
        for (int row = 0; row < m_Rows.size(); row++) {
            for (int control : { Less, More, PreviousCurve, NextCurve, Play }) {
                if (controlRect(row, control).contains(point)) {
                    return controlRect(row, control);
                }
            }
        }
        return QRect();
    };

    const bool changed = buttonAt(pos) != buttonAt(m_Hover);
    m_Hover = pos;
    if (changed) {
        m_Image = QImage();
    }
    return changed;
}

void StreamTuner::paintButton(QPainter& painter, const QRect& rect, const QString& text)
{
    painter.setPen(Qt::NoPen);
    painter.setBrush(QColor(255, 255, 255, rect.contains(m_Hover) ? 70 : 28));
    painter.drawRoundedRect(rect, 9 * m_Scale, 9 * m_Scale);
    painter.setPen(k_TextColor);
    painter.drawText(rect, Qt::AlignCenter, text);
}

void StreamTuner::paint()
{
    MotionStore* store = MotionStore::get();

    // The stream menu copies the pixels to a surface of this format
    m_Image = QImage(rect(0, 0, BOX_WIDTH, BOX_HEIGHT).size(), QImage::Format_ARGB32_Premultiplied);
    m_Image.fill(Qt::transparent);

    QPainter painter(&m_Image);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.setRenderHint(QPainter::TextAntialiasing);

    painter.setPen(Qt::NoPen);
    painter.setBrush(QColor(16, 22, 48, 242));
    painter.drawRoundedRect(m_Image.rect(), 20 * m_Scale, 20 * m_Scale);

    painter.setFont(boxFont(18 * m_Scale, true));
    painter.setPen(k_TextColor);
    painter.drawText(rect(18, 10, 300, 30), Qt::AlignLeft | Qt::AlignVCenter, "Stream animations");
    painter.setFont(boxFont(13 * m_Scale));
    paintButton(painter, resetRect(), "Reset");
    paintButton(painter, closeRect(), QString(QChar(0x00D7)));

    for (int row = 0; row < m_Rows.size(); row++) {
        const QString id = m_Rows[row].id;
        const bool isSpeed = id.isEmpty();
        const bool changed = isSpeed ? store->speed() != 1 : store->isTokenChanged(id);

        painter.setFont(boxFont(14 * m_Scale));
        painter.setPen(k_TextColor);
        painter.drawText(controlRect(row, Name), Qt::AlignLeft | Qt::AlignVCenter,
                         isSpeed ? "Speed of everything" : store->tokenName(id));

        painter.setPen(changed ? k_ChangedColor : k_DimTextColor);
        painter.setFont(boxFont(13 * m_Scale));
        painter.drawText(controlRect(row, Ms), Qt::AlignCenter,
                         isSpeed ? QString::number(store->speed()) + QChar(0x00D7) :
                                   QString("%1 ms").arg(store->tokenMs(id)));
        if (!isSpeed) {
            painter.drawText(controlRect(row, Curve), Qt::AlignCenter, store->tokenCurve(id));
        }

        painter.setFont(boxFont(16 * m_Scale));
        paintButton(painter, controlRect(row, Less), QString(QChar(0x2212)));
        paintButton(painter, controlRect(row, More), "+");
        if (!isSpeed) {
            paintButton(painter, controlRect(row, PreviousCurve), QString(QChar(0x2039)));
            paintButton(painter, controlRect(row, NextCurve), QString(QChar(0x203A)));

            const QRect play = controlRect(row, Play);
            paintButton(painter, play, QString());
            const QPointF center = QRectF(play).center();
            const QPointF triangle[] = {
                center + QPointF(-4, -6) * m_Scale, center + QPointF(7, 0) * m_Scale, center + QPointF(-4, 6) * m_Scale,
            };
            painter.setPen(Qt::NoPen);
            painter.setBrush(k_TextColor);
            painter.drawPolygon(triangle, 3);
        }
    }

    // Leaves room for curves that overshoot
    const double trackWidth = BOX_WIDTH - 36;
    const double dot = 14;
    const double x = 18 + (0.12 + 0.76 * m_Preview) * (trackWidth - dot);
    painter.setPen(Qt::NoPen);
    painter.setBrush(QColor(255, 255, 255, 28));
    painter.drawRoundedRect(rect(18, BOX_HEIGHT - 20, trackWidth, 4), 2 * m_Scale, 2 * m_Scale);
    painter.setBrush(k_ChangedColor);
    painter.drawEllipse(QRectF(x * m_Scale, (BOX_HEIGHT - 25) * m_Scale, dot * m_Scale, dot * m_Scale));
    painter.end();

    m_Image = m_Image.convertToFormat(QImage::Format_ARGB32);
}
