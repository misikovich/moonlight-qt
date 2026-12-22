#include "consoleimageprovider.h"

#include <QImageReader>
#include <QPainter>
#include <QPainterPath>
#include <QUrl>
#include <QtMath>

// Corner radius of a tile relative to its size. Keep in sync with Theme.tileRadius.
#define TILE_RADIUS (1.0 / 6.0)

#define GLOW_SIZE 768

ConsoleImageProvider::ConsoleImageProvider()
    : QQuickImageProvider(QQuickImageProvider::Image,
                          QQuickImageProvider::ForceAsynchronousImageLoading)
{
}

QImage ConsoleImageProvider::requestImage(const QString& id, QSize* size, const QSize&)
{
    QImage result;
    const QStringList parts = id.split('/');
    const QString kind = parts.first();
    const QString source = parts.last();

    if (kind == "glow" && source.length() == 6) {
        result = createGlow(QColor("#" + source));
    }
    else {
        const QImage art = loadUrl(QUrl(QString::fromUtf8(QByteArray::fromHex(source.toLatin1()))));
        if (!art.isNull()) {
            if (kind == "tile" && parts.size() == 3) {
                result = createTile(art, qBound(16, parts[1].toInt(), 2048));
            }
            else if (kind == "glow") {
                result = createGlow(accentColors(art).first);
            }
        }
    }

    if (result.isNull()) {
        result = QImage(1, 1, QImage::Format_ARGB32_Premultiplied);
        result.fill(Qt::transparent);
    }

    if (size != nullptr) {
        *size = result.size();
    }
    return result;
}

QImage ConsoleImageProvider::loadUrl(const QUrl& url)
{
    return loadFile(url.scheme() == "qrc" ? ":" + url.path() : url.toLocalFile());
}

QImage ConsoleImageProvider::coverTile(const QString& path, int size)
{
    const QImage art = loadFile(path);
    return art.isNull() ? art : createTile(art, size);
}

QPair<QColor, QColor> ConsoleImageProvider::coverColors(const QString& url)
{
    const QImage art = loadUrl(QUrl(url));
    return art.isNull() ? QPair<QColor, QColor>() : accentColors(art);
}

QImage ConsoleImageProvider::loadFile(const QString& path)
{
    if (path.isEmpty()) {
        return QImage();
    }

    // The file extension of cached covers may not match their format
    QImageReader reader(path);
    reader.setDecideFormatFromContent(true);
    const QImage image = reader.read();

    // Placeholder covers of GFE 2.0, GFE 3.0 and Moonlight
    if (image.size() == QSize(130, 180) || image.size() == QSize(628, 888) || image.size() == QSize(200, 266)) {
        return QImage();
    }

    return image;
}

QImage ConsoleImageProvider::createTile(const QImage& art, int size)
{
    const QImage scaled = art.scaled(size, size, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);

    QImage tile(size, size, QImage::Format_ARGB32_Premultiplied);
    tile.fill(Qt::transparent);

    QPainterPath shape;
    shape.addRoundedRect(tile.rect(), size * TILE_RADIUS, size * TILE_RADIUS);

    // Covers are portrait and usually have their subject above the center
    QBrush brush(scaled);
    brush.setTransform(QTransform::fromTranslate(-(scaled.width() - size) / 2, -(scaled.height() - size) * 2 / 5));

    QPainter painter(&tile);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.fillPath(shape, brush);
    return tile;
}

double ConsoleImageProvider::dither(int x, int y)
{
    const quint32 n = (quint32)x * 374761393u + (quint32)y * 668265263u;
    const quint32 hash = (n ^ (n >> 13)) * 1274126177u;
    return (double)((hash ^ (hash >> 16)) & 0xFFFF) / 0xFFFF - 0.5;
}

QImage ConsoleImageProvider::createGlow(const QColor& color)
{
    QImage glow(GLOW_SIZE, GLOW_SIZE, QImage::Format_ARGB32_Premultiplied);
    const double center = (GLOW_SIZE - 1) / 2.0;
    for (int y = 0; y < GLOW_SIZE; y++) {
        QRgb* line = reinterpret_cast<QRgb*>(glow.scanLine(y));
        for (int x = 0; x < GLOW_SIZE; x++) {
            const double distance = qMin(1.0, std::hypot(x - center, y - center) / center);

            // Eases out at both the center and the edge
            const double strength = 0.5 + 0.5 * qCos(distance * M_PI);
            const int alpha = strength <= 0 ? 0 : qBound(0, qRound(strength * 255 + 2 * dither(x, y)), 255);
            line[x] = qPremultiply(qRgba(color.red(), color.green(), color.blue(), alpha));
        }
    }
    return glow;
}

// Makes a color dark enough for white text on top of it
static QColor toBackground(double red, double green, double blue)
{
    double hue, saturation, value;
    QColor color = QColor::fromRgbF(qBound(0.0, red, 1.0), qBound(0.0, green, 1.0), qBound(0.0, blue, 1.0));
    hue = qMax(0.0, (double)color.hsvHueF());
    saturation = qMin(0.78, (double)color.hsvSaturationF());
    value = qBound(0.34, (double)color.valueF() * 0.75, 0.56);
    color = QColor::fromHsvF(hue, saturation, value);

    // Yellow and green look a lot brighter than blue
    const double luma = 0.299 * color.redF() + 0.587 * color.greenF() + 0.114 * color.blueF();
    return luma <= 0.34 ? color : QColor::fromHsvF(hue, saturation, value * 0.34 / luma);
}

QPair<QColor, QColor> ConsoleImageProvider::accentColors(const QImage& art)
{
    struct Bin
    {
        double red, green, blue, weight;
    };
    const int binCount = 24;
    Bin bins[binCount] = {};
    double colorfulness = 0, brightness = 0;

    const QImage small = art.scaled(48, 48, Qt::IgnoreAspectRatio, Qt::SmoothTransformation)
            .convertToFormat(QImage::Format_RGB32);
    for (int y = 0; y < small.height(); y++) {
        const QRgb* line = reinterpret_cast<const QRgb*>(small.constScanLine(y));
        for (int x = 0; x < small.width(); x++) {
            // Chroma, so that nearly black or white pixels don't count
            const QColor pixel(line[x]);
            const double chroma = pixel.hsvSaturationF() * pixel.valueF();
            colorfulness += chroma;
            brightness += pixel.valueF();
            if (chroma > 0.08) {
                const double weight = chroma * chroma;
                Bin& bin = bins[(int)(qMax(0.0, (double)pixel.hsvHueF()) * binCount) % binCount];
                bin.red += pixel.redF() * weight;
                bin.green += pixel.greenF() * weight;
                bin.blue += pixel.blueF() * weight;
                bin.weight += weight;
            }
        }
    }
    const int pixels = small.width() * small.height();
    colorfulness /= pixels;
    brightness /= pixels;

    // Neighbors belong to the same color
    const auto weightAround = [&bins](int index) {
        return bins[(index + binCount - 1) % binCount].weight * 0.6 + bins[index].weight + bins[(index + 1) % binCount].weight * 0.6;
    };
    const auto colorAround = [&bins](int index) {
        Bin sum = {};
        for (int offset : { binCount - 1, 0, 1 }) {
            const Bin& bin = bins[(index + offset) % binCount];
            sum.red += bin.red;
            sum.green += bin.green;
            sum.blue += bin.blue;
            sum.weight += bin.weight;
        }
        return toBackground(sum.red / sum.weight, sum.green / sum.weight, sum.blue / sum.weight);
    };

    int main = 0;
    for (int i = 1; i < binCount; i++) {
        if (weightAround(i) > weightAround(main)) {
            main = i;
        }
    }

    if (colorfulness < 0.045 || bins[main].weight <= 0) {
        const double gray = qBound(0.2, brightness * 0.5, 0.34);
        return qMakePair(QColor::fromRgbF(gray, gray, gray), QColor::fromRgbF(gray * 0.7, gray * 0.7, gray * 0.7));
    }

    // Look for a second color that is clearly different
    int other = -1;
    for (int i = 0; i < binCount; i++) {
        const int distance = qMin(qAbs(i - main), binCount - qAbs(i - main));
        if (distance >= 3 && bins[i].weight > 0 && (other < 0 || weightAround(i) > weightAround(other))) {
            other = i;
        }
    }

    const QColor mainColor = colorAround(main);
    if (other < 0 || weightAround(other) < 0.12 * weightAround(main)) {
        return qMakePair(mainColor, mainColor.darker(150));
    }
    return qMakePair(mainColor, colorAround(other));
}
