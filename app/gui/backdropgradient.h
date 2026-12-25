#pragma once

#include <QImage>
#include <QQuickItem>

class QAbstractAnimation;

// Full-window gradient in the colors of the artwork.
//
// It animates the colors themselves instead of fading between pictures. New
// artwork only changes where the colors are heading, and they keep their
// speed, so the background stays fluid no matter how fast the selection moves.
class BackdropGradient : public QQuickItem
{
    Q_OBJECT

    // Artwork to take the colors from. Fades out if it is empty or has no real cover.
    Q_PROPERTY(QString art MEMBER m_Art WRITE setArt NOTIFY artChanged)

    // Time in ms until the colors have nearly arrived
    Q_PROPERTY(int followTime MEMBER m_FollowTime NOTIFY followTimeChanged)

public:
    explicit BackdropGradient(QQuickItem* parent = nullptr);

    void setArt(const QString& art);

    // Moves the colors on by this many milliseconds
    void advance(int elapsed);

signals:
    void artChanged();
    void followTimeChanged();

protected:
    QSGNode* updatePaintNode(QSGNode* oldNode, UpdatePaintNodeData*) override;

private:
    // Red, green and blue of both colors, and the visibility. All are from 0 to 255.
    enum { ChannelCount = 7, Visibility = 6 };

    struct Channel
    {
        double value, speed, target;
    };

    void handleColors(const QString& art, const QColor& main, const QColor& other);
    QImage render() const;

    QString m_Art;
    int m_FollowTime;
    Channel m_Channels[ChannelCount];
    QAbstractAnimation* m_Animation;
    bool m_ColorsChanged;
};
