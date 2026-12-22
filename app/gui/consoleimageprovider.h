#pragma once

#include <QQuickImageProvider>

// Prepares artwork for the console-style UI on a worker thread, so QML only
// has to draw plain textures. Sources are URLs in hexadecimal UTF-8.
//
//   image://console/tile/<size>/<source>    square cover with rounded corners
//   image://console/glow/<source>           soft glow in the color of the art
//   image://console/glow/<rrggbb>           soft glow in a fixed color
//
// GFE and Moonlight placeholder covers give a 1x1 transparent image, so the
// UI can show the name of the app instead.
class ConsoleImageProvider : public QQuickImageProvider
{
public:
    ConsoleImageProvider();

    QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override;

    // Square cover from an image file, or a null image if there is no real cover
    static QImage coverTile(const QString& path, int size);

    // The main color of a cover, and another one that goes with it. Both are gray
    // for art without color, and invalid if there is no real cover.
    static QPair<QColor, QColor> coverColors(const QString& url);

    // Small repeatable noise from -0.5 to 0.5 that hides banding in dark gradients
    static double dither(int x, int y);

private:
    static QImage loadFile(const QString& path);
    static QImage loadUrl(const QUrl& url);
    static QImage createTile(const QImage& art, int size);
    static QImage createGlow(const QColor& color);

    static QPair<QColor, QColor> accentColors(const QImage& art);
};
