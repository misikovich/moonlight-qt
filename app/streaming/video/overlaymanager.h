#pragma once

#include <QByteArray>
#include <QReadWriteLock>

#include <functional>

#include "SDL_compat.h"
#include <SDL_ttf.h>

namespace Overlay {

enum OverlayType {
    OverlayDebug,
    OverlayStatusUpdate,
    OverlayStreamMenu,
    OverlayMax
};

class IOverlayRenderer
{
public:
    virtual ~IOverlayRenderer() = default;

    virtual void notifyOverlayUpdated(OverlayType type) = 0;

    virtual bool supportsOverlay(OverlayType) {
        return true;
    }
};

class OverlayManager
{
public:
    OverlayManager();
    ~OverlayManager();

    bool isOverlayEnabled(OverlayType type);
    char* getOverlayText(OverlayType type);
    void updateOverlayText(OverlayType type, const char* text);
    int getOverlayMaxTextLength();
    void setOverlayTextUpdated(OverlayType type);
    void setOverlayState(OverlayType type, bool enabled);
    SDL_Color getOverlayColor(OverlayType type);
    int getOverlayFontSize(OverlayType type);
    SDL_Surface* getUpdatedOverlaySurface(OverlayType type);
    void updateOverlaySurface(OverlayType type, SDL_Surface* surface);

    // redraw is called when a pre-rendered overlay changed, so that its animations
    // don't have to wait for the next video frame
    void setOverlayRenderer(IOverlayRenderer* renderer, std::function<void()> redraw = nullptr);
    bool isOverlaySupported(OverlayType type);

private:
    void notifyOverlayUpdated(OverlayType type);
    SDL_Surface* RenderTextOutlinedWrapped(TTF_Font* font, const char* text, SDL_Color textColor, SDL_Color outlineColor, int outlineWidth, int wrapWidth);

    struct {
        bool enabled;
        bool prerendered;
        int fontSize;
        SDL_Color color;
        char text[1024];

        TTF_Font* font;
        SDL_Surface* surface;
    } m_Overlays[OverlayMax];
    IOverlayRenderer* m_Renderer;
    std::function<void()> m_Redraw;
    QByteArray m_FontData;
    QReadWriteLock m_OverlayRendererLock;
};

}
