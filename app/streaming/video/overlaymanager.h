#pragma once

#include <QByteArray>
#include <QReadWriteLock>

#include <functional>

#include "SDL_compat.h"
#include "overlayslide.h"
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

    // Whether pre-rendered overlays are drawn where OverlayManager::slide() says.
    // For other renderers, each step of the movement needs a new surface.
    virtual bool supportsOverlaySlide() {
        return false;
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

    // The rows of the surface from slideTop on follow slide(), if the renderer
    // supports it. The rows above stay in place, which are all of them by default.
    void updateOverlaySurface(OverlayType type, SDL_Surface* surface, int slideTop = -1);

    // For renderers, to be read in notifyOverlayUpdated() along with the surface
    int getOverlaySlideTop(OverlayType type);

    // Position of the stream menu, the only overlay that slides
    OverlaySlide& slide();
    bool isOverlaySlideSupported();

    // Draws a pre-rendered overlay again without a new surface, because it moved
    void redrawOverlay(OverlayType type);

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
        int slideTop;
    } m_Overlays[OverlayMax];
    OverlaySlide m_Slide;
    IOverlayRenderer* m_Renderer;
    std::function<void()> m_Redraw;
    QByteArray m_FontData;
    QReadWriteLock m_OverlayRendererLock;
};

}
