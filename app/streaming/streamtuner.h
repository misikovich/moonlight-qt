#pragma once

#include <QImage>
#include <QRect>
#include <QString>
#include <QVariantMap>
#include <QVector>

#include "SDL_compat.h"

class QPainter;

// Changes the animations of the stream while it is running. The motion panel of the UI
// (MotionPanel.qml) can't be used then, because Qt is suspended and its window is hidden.
// This is a box above the stream menu, which draws it and passes on the mouse. The changes
// go to MotionStore, so both share them. Its texts aren't translated.
class StreamTuner
{
public:
    enum class Result
    {
        None,
        Changed,
        PlayMenu,
    };

    StreamTuner();

    // Stays the same for the next stream, since some animations only play when it starts
    bool isOpen() const;
    void toggle();

    // The box for a scale of u pixels per unit of the design. Painted again only if needed.
    const QImage& image(double u);

    // Space that the box takes, including the gap below it
    static int height(double u);

    // While this returns true, tick() has to be called and the box has to be drawn again
    bool needsTick() const;
    void tick();

    // Positions are relative to the box
    Result press(const QPoint& pos);
    Result wheel(int delta);

    // Returns true if the box changed
    bool hover(const QPoint& pos);

private:
    enum Control
    {
        Name,
        Less,
        Ms,
        More,
        PreviousCurve,
        Curve,
        NextCurve,
        Play,
        ControlMax
    };

    struct Row
    {
        QString id; // Empty for the speed of everything
        bool playsMenu;
    };

    QRect rect(double x, double y, double width, double height) const;
    QRect controlRect(int row, int control) const;
    QRect resetRect() const;
    QRect closeRect() const;

    void changeMs(int row, int steps);
    void changeCurve(int row, int steps);
    void preview(int row);
    void paint();
    void paintButton(QPainter& painter, const QRect& rect, const QString& text);

    static bool s_Open;

    QVector<Row> m_Rows;
    double m_Scale;
    QImage m_Image;
    QPoint m_Hover;

    // Custom curves from the motion panel, to get back to them
    QVariantMap m_CustomCurves;

    // Dot that moves like the animation of this row, or -1
    int m_PreviewRow;
    Uint32 m_PreviewStart;
    double m_Preview;
};
