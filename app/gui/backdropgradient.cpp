#include "backdropgradient.h"
#include "consoleimageprovider.h"

#include <QAbstractAnimation>
#include <QHash>
#include <QQuickWindow>
#include <QRunnable>
#include <QSGSimpleTextureNode>
#include <QThreadPool>
#include <QVector>
#include <QtMath>

// The gradient is so soft that it can be scaled up a lot
#define GRADIENT_WIDTH 320
#define GRADIENT_HEIGHT 180

// The speed of the spring that the colors follow with, times the time it takes for
// nearly all of a change. Half of it takes about 1.7 / 6 of that time.
#define SPRING_TRAVEL 6.0

// Calls advance() for every frame until it is stopped
class BackdropAnimation : public QAbstractAnimation
{
public:
    explicit BackdropAnimation(BackdropGradient* gradient)
        : QAbstractAnimation(gradient),
          m_Gradient(gradient),
          m_LastTime(0)
    {
    }

    int duration() const override
    {
        return -1;
    }

protected:
    void updateCurrentTime(int time) override
    {
        const int elapsed = time - m_LastTime;
        m_LastTime = time;

        // The time starts over when the animation does
        if (elapsed > 0) {
            m_Gradient->advance(elapsed);
        }
    }

private:
    BackdropGradient* m_Gradient;
    int m_LastTime;
};

// Reading a cover takes too long for the main thread
class BackdropColorTask : public QObject, public QRunnable
{
    Q_OBJECT

public:
    explicit BackdropColorTask(const QString& art)
        : m_Art(art)
    {
    }

    void run() override
    {
        const QPair<QColor, QColor> colors = ConsoleImageProvider::coverColors(m_Art);
        emit finished(m_Art, colors.first, colors.second);
    }

signals:
    void finished(const QString& art, const QColor& main, const QColor& other);

private:
    QString m_Art;
};

// Colors of the covers that have been shown. Only used on the main thread.
static QHash<QString, QPair<QColor, QColor>> s_Colors;

BackdropGradient::BackdropGradient(QQuickItem* parent)
    : QQuickItem(parent),
      m_FollowTime(1000),
      m_Channels(),
      m_Animation(new BackdropAnimation(this)),
      m_ColorsChanged(true)
{
    setFlag(ItemHasContents);
    setOpacity(0);
}

void BackdropGradient::setArt(const QString& art)
{
    if (m_Art == art) {
        return;
    }
    m_Art = art;
    emit artChanged();

    if (art.isEmpty()) {
        handleColors(art, QColor(), QColor());
    }
    else if (s_Colors.contains(art)) {
        const QPair<QColor, QColor> colors = s_Colors.value(art);
        handleColors(art, colors.first, colors.second);
    }
    else {
        // The current colors stay until the new ones are known
        BackdropColorTask* task = new BackdropColorTask(art);
        connect(task, &BackdropColorTask::finished, this, &BackdropGradient::handleColors);
        QThreadPool::globalInstance()->start(task);
    }
}

void BackdropGradient::handleColors(const QString& art, const QColor& main, const QColor& other)
{
    if (main.isValid()) {
        s_Colors.insert(art, qMakePair(main, other));
    }
    if (art != m_Art) {
        // Something else was selected in the meantime
        return;
    }

    if (main.isValid()) {
        const double colors[] = { main.redF(), main.greenF(), main.blueF(), other.redF(), other.greenF(), other.blueF() };
        for (int i = 0; i < Visibility; i++) {
            m_Channels[i].target = colors[i] * 255;
            if (m_Channels[Visibility].value <= 0) {
                // Nothing is visible yet, so there is nothing to change from
                m_Channels[i].value = m_Channels[i].target;
                m_Channels[i].speed = 0;
                m_ColorsChanged = true;
            }
        }
    }
    m_Channels[Visibility].target = main.isValid() ? 255 : 0;

    if (m_Animation->state() != QAbstractAnimation::Running) {
        m_Animation->start();
    }
}

void BackdropGradient::advance(int elapsed)
{
    // Continue where it was after a hitch instead of jumping ahead
    const double seconds = qMin(elapsed, 50) / 1000.0;
    const double springSpeed = SPRING_TRAVEL * 1000 / qMax(1, m_FollowTime);
    const double decay = qExp(-springSpeed * seconds);

    bool moving = false;
    for (int i = 0; i < ChannelCount; i++) {
        // Critically damped spring: gets there without overshooting
        Channel& channel = m_Channels[i];
        const double distance = channel.value - channel.target;
        const double step = (channel.speed + springSpeed * distance) * seconds;
        const double value = channel.target + (distance + step) * decay;
        channel.speed = (channel.speed - springSpeed * step) * decay;

        if (qAbs(value - channel.target) < 0.2 && qAbs(channel.speed) < 2) {
            channel.speed = 0;
            m_ColorsChanged |= i != Visibility && channel.value != channel.target;
            channel.value = channel.target;
        }
        else {
            channel.value = value;
            m_ColorsChanged |= i != Visibility;
            moving = true;
        }
    }

    setOpacity(qBound(0.0, m_Channels[Visibility].value / 255, 1.0));
    if (m_ColorsChanged) {
        update();
    }
    if (!moving) {
        m_Animation->stop();
    }
}

static double smoothStep(double t)
{
    t = qBound(0.0, t, 1.0);
    return t * t * (3 - 2 * t);
}

QImage BackdropGradient::render() const
{
    // How much of each color a pixel gets never changes
    struct Weights
    {
        float dark, main, other, noise[3];
    };
    static const QVector<Weights> weights = []() {
        QVector<Weights> result;
        result.reserve(GRADIENT_WIDTH * GRADIENT_HEIGHT);
        for (int y = 0; y < GRADIENT_HEIGHT; y++) {
            const double v = (double)y / (GRADIENT_HEIGHT - 1);
            for (int x = 0; x < GRADIENT_WIDTH; x++) {
                const double u = (double)x / (GRADIENT_WIDTH - 1);

                // The main color comes from the top left and the other one from the right.
                // Both fade into a dark shade of the main color, where the text is.
                const double mix = smoothStep(u + 0.35 * v - 0.2);
                const double strength = 1 - smoothStep((v + 0.12 * u) / 1.05);

                Weights pixel;
                pixel.dark = 1 - strength;
                pixel.main = strength * (1 - mix);
                pixel.other = strength * mix;
                for (int c = 0; c < 3; c++) {
                    // Includes what is needed to round to the nearest value
                    pixel.noise[c] = ConsoleImageProvider::dither(x + c * 977, y) + 0.5;
                }
                result.append(pixel);
            }
        }
        return result;
    }();

    float dark[3], main[3], other[3];
    for (int c = 0; c < 3; c++) {
        main[c] = m_Channels[c].value;
        other[c] = m_Channels[c + 3].value;
        dark[c] = 9 + main[c] * 0.07f;
    }

    QImage image(GRADIENT_WIDTH, GRADIENT_HEIGHT, QImage::Format_RGB32);
    const Weights* pixel = weights.constData();
    for (int y = 0; y < GRADIENT_HEIGHT; y++) {
        QRgb* line = reinterpret_cast<QRgb*>(image.scanLine(y));
        for (int x = 0; x < GRADIENT_WIDTH; x++, pixel++) {
            int color[3];
            for (int c = 0; c < 3; c++) {
                color[c] = qBound(0, (int)(dark[c] * pixel->dark + main[c] * pixel->main +
                                           other[c] * pixel->other + pixel->noise[c]), 255);
            }
            line[x] = qRgb(color[0], color[1], color[2]);
        }
    }
    return image;
}

QSGNode* BackdropGradient::updatePaintNode(QSGNode* oldNode, UpdatePaintNodeData*)
{
    QSGSimpleTextureNode* node = static_cast<QSGSimpleTextureNode*>(oldNode);
    if (node == nullptr) {
        node = new QSGSimpleTextureNode();
        node->setOwnsTexture(true);
        node->setFiltering(QSGTexture::Linear);
        m_ColorsChanged = true;
    }

    if (m_ColorsChanged) {
        m_ColorsChanged = false;
        node->setTexture(window()->createTextureFromImage(render()));
    }
    node->setRect(boundingRect());
    return node;
}

#include "backdropgradient.moc"
