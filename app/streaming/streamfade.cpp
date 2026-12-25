#include "streamfade.h"
#include "gui/motionstore.h"
#include "video/overlaymanager.h"

#include <QtMath>

#if !SDL_VERSION_ATLEAST(2, 26, 0)
#if SDL_VERSION_ATLEAST(2, 0, 6)
#include <SDL_vulkan.h>
#endif
#if SDL_VERSION_ATLEAST(2, 0, 14)
#include <SDL_metal.h>
#endif
#endif

#define FADE_IN_MS 420
#define FADE_OUT_MS 260

// Time between two steps of a fade
#define FADE_STEP_MS 12

// Don't keep the stream covered for longer if we never hear about a frame
#define MAX_COVERED_MS 3000

static double easeInOut(double t)
{
    return 0.5 - 0.5 * qCos(qBound(0.0, t, 1.0) * M_PI);
}

StreamFade::StreamFade(Overlay::OverlayManager& overlayManager)
    : m_OverlayManager(overlayManager),
      m_Window(nullptr),
      m_State(State::Idle),
      m_StartTime(0),
      m_LastTick(0),
      m_Darkness(0)
{
}

QSize StreamFade::drawableSize(SDL_Window* window)
{
    int width = 0, height = 0;

#if SDL_VERSION_ATLEAST(2, 26, 0)
    SDL_GetWindowSizeInPixels(window, &width, &height);
#else
    // Window points differ from pixels on HiDPI displays, so ask the
    // graphics API of the renderer for the drawable size
    Uint32 flags = SDL_GetWindowFlags(window);
    if (flags & SDL_WINDOW_OPENGL) {
        SDL_GL_GetDrawableSize(window, &width, &height);
    }
#if SDL_VERSION_ATLEAST(2, 0, 6)
    else if (flags & SDL_WINDOW_VULKAN) {
        SDL_Vulkan_GetDrawableSize(window, &width, &height);
    }
#endif
#if SDL_VERSION_ATLEAST(2, 0, 14)
    else if (flags & SDL_WINDOW_METAL) {
        SDL_Metal_GetDrawableSize(window, &width, &height);
    }
#endif
    else {
        SDL_GetWindowSize(window, &width, &height);
    }
#endif

    return QSize(width, height);
}

SDL_Surface* StreamFade::createSurface(int width, int height)
{
    // Overlays use non-premultiplied ARGB8888 surfaces like SDL_ttf produces
    SDL_Surface* surface = SDL_CreateRGBSurfaceWithFormat(0, width, height, 32, SDL_PIXELFORMAT_ARGB8888);
    if (surface == nullptr) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION,
                     "SDL_CreateRGBSurfaceWithFormat() failed: %s",
                     SDL_GetError());
    }
    return surface;
}

bool StreamFade::isSupported() const
{
    // Without a compositor, each step would need a new framebuffer for the display
    const char* driver = SDL_GetCurrentVideoDriver();
    if (driver != nullptr && SDL_strcasecmp(driver, "KMSDRM") == 0) {
        return false;
    }

    return m_OverlayManager.isOverlaySupported(Overlay::OverlayStreamMenu);
}

void StreamFade::fadeIn(SDL_Window* window)
{
    if (!isSupported()) {
        return;
    }

    m_Window = window;
    m_State = State::Covered;
    m_StartTime = SDL_GetTicks();
    m_Darkness = 1;
    m_OverlayManager.setOverlayState(Overlay::OverlayStreamMenu, true);
    present(m_Darkness);
}

bool StreamFade::isActive() const
{
    return m_State != State::Idle;
}

void StreamFade::tick(bool frameRendered)
{
    const Uint32 now = SDL_GetTicks();

    if (m_State == State::Covered) {
        if (frameRendered || now - m_StartTime > MAX_COVERED_MS) {
            m_State = State::FadingIn;
            m_StartTime = m_LastTick = now;
        }
    }
    else if (m_State == State::FadingIn && now - m_LastTick >= FADE_STEP_MS) {
        m_LastTick = now;

        const double progress = (double)(now - m_StartTime) / MotionStore::get()->ms("streamIn", FADE_IN_MS);
        if (progress >= 1) {
            cancel();
        }
        else {
            m_Darkness = 1 - MotionStore::get()->ease("streamIn", progress, easeInOut(progress));
            present(m_Darkness);
        }
    }
}

void StreamFade::refresh()
{
    if (!isActive()) {
        return;
    }

    if (isSupported()) {
        present(m_Darkness);
    }
    else {
        cancel();
    }
}

void StreamFade::cancel()
{
    if (isActive()) {
        m_State = State::Idle;
        m_OverlayManager.setOverlayState(Overlay::OverlayStreamMenu, false);
    }
}

void StreamFade::fadeOut(SDL_Window* window, const QImage& menu, const std::function<void()>& pump)
{
    if (!isSupported()) {
        return;
    }

    // Continue from here if the stream is still fading in
    const double from = isActive() ? m_Darkness : 0;
    m_State = State::Idle;
    m_Window = window;

    present(from, menu);
    m_OverlayManager.setOverlayState(Overlay::OverlayStreamMenu, true);

    const Uint32 duration = MotionStore::get()->ms("streamOut", FADE_OUT_MS);
    const Uint32 start = SDL_GetTicks();
    Uint32 last = start;
    for (;;) {
        pump();

        const Uint32 now = SDL_GetTicks();
        if (now - start >= duration) {
            break;
        }
        if (now - last >= FADE_STEP_MS) {
            last = now;
            const double progress = (double)(now - start) / duration;
            present(from + (1 - from) * MotionStore::get()->ease("streamOut", progress, easeInOut(progress)), menu);
        }
    }

    // Give the renderer some time to show the last step
    present(1);
    while (SDL_GetTicks() - start < duration + 50) {
        pump();
    }
}

void StreamFade::present(double darkness, const QImage& menu)
{
    const QSize size = drawableSize(m_Window);
    if (size.isEmpty()) {
        return;
    }

    SDL_Surface* surface = createSurface(size.width(), size.height());
    if (surface == nullptr) {
        return;
    }

    const int black = qBound(0, qRound(darkness * 255), 255);
    SDL_FillRect(surface, nullptr, (Uint32)black << 24);

    // The menu is at the bottom, below the black layer
    if (menu.width() == size.width() && menu.height() <= size.height() && black < 255) {
        // Blending black onto a color only scales it, by a factor that depends on its alpha
        Uint32 alphas[256], factors[256];
        for (int alpha = 0; alpha < 256; alpha++) {
            const double visible = alpha * (255 - black) / 255.0;
            const double result = black + visible;
            alphas[alpha] = (Uint32)qRound(result) << 24;
            factors[alpha] = result > 0 ? (Uint32)qRound(256 * visible / result) : 0;
        }

        for (int y = 0; y < menu.height(); y++) {
            const QRgb* source = reinterpret_cast<const QRgb*>(menu.constScanLine(y));
            Uint32* target = reinterpret_cast<Uint32*>((Uint8*)surface->pixels +
                                                       (size.height() - menu.height() + y) * surface->pitch);
            for (int x = 0; x < menu.width(); x++) {
                const QRgb pixel = source[x];
                const Uint32 factor = factors[qAlpha(pixel)];
                target[x] = alphas[qAlpha(pixel)] |
                        ((((pixel & 0xFF00FF) * factor) >> 8) & 0xFF00FF) |
                        ((((pixel & 0x00FF00) * factor) >> 8) & 0x00FF00);
            }
        }
    }

    m_OverlayManager.updateOverlaySurface(Overlay::OverlayStreamMenu, surface);
}
