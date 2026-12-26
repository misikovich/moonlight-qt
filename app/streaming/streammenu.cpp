#include "streammenu.h"
#include "streamfade.h"
#include "streamutils.h"
#include "gui/consoleimageprovider.h"
#include "gui/motionstore.h"
#include "video/overlaymanager.h"

#include <QFontMetricsF>
#include <QGuiApplication>
#include <QPainter>
#include <QSvgRenderer>
#include <QtMath>

#include <algorithm>

// Same colors as the rest of the client, see Theme.qml
static const QColor k_TextColor(0xF5, 0xF7, 0xFF);
static const QColor k_SoftTextColor(0xB7, 0xC2, 0xE2);
static const QColor k_DimTextColor(0xA9, 0xB4, 0xD6);
static const QColor k_DarkTextColor(0x0B, 0x10, 0x20);
static const QColor k_ChangedColor(0x9C, 0xBA, 0xFF);
static const QColor k_ChangedDarkColor(0x35, 0x60, 0xE6);
static const QColor k_DangerColor(0xE5, 0x48, 0x4D);
static const QColor k_DangerDarkColor(0xB4, 0x23, 0x2A);

// Size of the panel in units of the 1280x720 design
#define PANEL_HEIGHT 380
#define CONTENT_WIDTH 1136

#define SLIDE_IN_MS 500
#define SLIDE_OUT_MS 500

// Time in ms after which about two thirds of a highlight change is done
#define HIGHLIGHT_TIME 55.0
#define SETTINGS_TIME 60.0

#define VOLUME_STEP 10

// Distance from center before a stick movement counts as navigation
#define STICK_NAV_THRESHOLD 16000

static StreamingPreferences::VideoCodecConfig normalizeCodec(StreamingPreferences::VideoCodecConfig codec)
{
    return codec == StreamingPreferences::VCC_FORCE_HEVC_HDR_DEPRECATED ?
               StreamingPreferences::VCC_FORCE_HEVC : codec;
}

static unsigned rowMask(int row)
{
    // SettingsRow values map to SettingsRowMask bits
    return 1u << row;
}

static bool isModifierKey(SDL_Keycode key)
{
    switch (key) {
    case SDLK_LCTRL:
    case SDLK_RCTRL:
    case SDLK_LSHIFT:
    case SDLK_RSHIFT:
    case SDLK_LALT:
    case SDLK_RALT:
    case SDLK_LGUI:
    case SDLK_RGUI:
        return true;
    default:
        return false;
    }
}

// Width of text drawn with font on the painter's device. The fractional advance is
// rounded up so a rect of this width really holds the text, since eliding compares
// the unrounded width and would cut text that is a fraction of a pixel wider.
static int textWidth(const QPainter& painter, const QFont& font, const QString& text)
{
    QFontMetricsF metrics(font, painter.device());
#if QT_VERSION >= QT_VERSION_CHECK(5, 11, 0)
    return qCeil(metrics.horizontalAdvance(text));
#else
    return qCeil(metrics.width(text));
#endif
}

// Draws a single line of text inside rect, shrinking it slightly and
// then eliding it if needed so long translations never overflow
static void drawFittedText(QPainter& painter, const QRect& rect, int flags, const QString& text)
{
    const QFont originalFont = painter.font();
    QFont font = originalFont;
    const int minPixelSize = qMax(1, font.pixelSize() * 3 / 4);
    while (font.pixelSize() > minPixelSize && textWidth(painter, font, text) > rect.width()) {
        font.setPixelSize(font.pixelSize() - 1);
    }

    painter.setFont(font);
    if (textWidth(painter, font, text) <= rect.width()) {
        painter.drawText(rect, flags, text);
    }
    else {
        QFontMetricsF metrics(font, painter.device());
        painter.drawText(rect, flags, metrics.elidedText(text, Qt::ElideRight, qMax(0, rect.width())));
    }
    painter.setFont(originalFont);
}

static QFont menuFont(double pixelSize, int weight = QFont::Normal)
{
    QFont font = QGuiApplication::font();
    font.setPixelSize(qMax(1, qRound(pixelSize)));
    font.setWeight((decltype(font.weight()))weight);
    return font;
}

static QColor withAlpha(const QColor& color, double alpha)
{
    QColor result = color;
    result.setAlphaF(qBound(0.0, alpha, 1.0));
    return result;
}

static QColor mixColors(const QColor& from, const QColor& to, double amount)
{
    auto mix = [amount](int a, int b) { return qRound(a + (b - a) * amount); };
    return QColor(mix(from.red(), to.red()), mix(from.green(), to.green()),
                  mix(from.blue(), to.blue()), mix(from.alpha(), to.alpha()));
}

static void fillRounded(QPainter& painter, const QRectF& rect, double radius, const QColor& color)
{
    painter.setPen(Qt::NoPen);
    painter.setBrush(color);
    painter.drawRoundedRect(rect, radius, radius);
}

// Moves value towards target, and returns true if it changed
static bool approach(double& value, double target, double elapsed, double time)
{
    if (value == target) {
        return false;
    }
    value += (target - value) * (1 - qExp(-elapsed / time));
    if (qAbs(target - value) < 0.01) {
        value = target;
    }
    return true;
}

StreamMenu::StreamMenu(Overlay::OverlayManager& overlayManager)
    : m_OverlayManager(overlayManager),
      m_Window(nullptr),
      m_Open(false),
      m_UsingGamepad(false),
      m_SwapFaceButtons(false),
      m_SelectedItem(ItemQuitStream),
      m_ForceQuitArmed(false),
      m_AdjustingVolume(false),
      m_Volume(100),
      m_DraggingVolume(false),
      m_LastMouseUp(0),
      m_WindowMode(StreamingPreferences::WM_FULLSCREEN),
      m_SettingsOpen(false),
      m_SettingsRow(RowResolution),
      m_SelectedButton(ButtonApply),
      m_AppliedRows(0),
      m_SavedSettings(),
      m_JustSaved(false),
      m_OptionIndex(),
      m_InitialIndex(),
      m_StickDirection(),
      m_Sliding(false),
      m_SettingsShown(0),
      m_Highlight(),
      m_Dirty(false),
      m_LastTick(0),
      m_Layout()
{
}

void StreamMenu::setApp(const QString& appName, const QString& pcName, const QString& boxArtPath)
{
    m_AppName = appName;
    m_PcName = pcName;
    m_BoxArtPath = boxArtPath;
    m_BaseKey.clear();
}

void StreamMenu::open(SDL_Window* window, const StreamSettings& current, const StreamSettings& saved,
                      bool fromGamepad, bool swapFaceButtons, unsigned appliedRows, int volume,
                      const QVector<StreamingPreferences::WindowMode>& windowModes)
{
    m_Window = window;
    m_AppliedRows = appliedRows;
    m_WindowModes = windowModes;
    m_WindowMode = current.windowMode;
    m_UsingGamepad = fromGamepad;
    m_SwapFaceButtons = swapFaceButtons;
    m_SelectedItem = ItemQuitStream;
    m_ForceQuitArmed = false;
    m_AdjustingVolume = false;
    m_Volume = volume;
    m_DraggingVolume = false;
    m_SettingsOpen = false;
    m_SettingsRow = RowResolution;
    m_SelectedButton = ButtonApply;
    m_SavedSettings = saved;
    m_SavedSettings.videoCodecConfig = normalizeCodec(saved.videoCodecConfig);
    m_JustSaved = false;
    m_StickDirection[0] = m_StickDirection[1] = 0;

    for (QVector<Option>& options : m_Options) {
        options.clear();
    }

    int nativeWidth = 0, nativeHeight = 0, nativeFps = 0;
    SDL_DisplayMode desktopMode;
    SDL_Rect safeArea;
    if (StreamUtils::getNativeDesktopMode(SDL_GetWindowDisplayIndex(window), &desktopMode, &safeArea)) {
        nativeWidth = desktopMode.w;
        nativeHeight = desktopMode.h;
        nativeFps = desktopMode.refresh_rate;
    }

    // Resolution
    QVector<Option>& resolutions = m_Options[RowResolution];
    resolutions = {
        { tr("720p"), 1280, 720 },
        { tr("1080p"), 1920, 1080 },
        { tr("1440p"), 2560, 1440 },
        { tr("4K"), 3840, 2160 },
    };
    auto hasResolution = [&resolutions](int width, int height) {
        return std::any_of(resolutions.cbegin(), resolutions.cend(), [=](const Option& option) {
            return option.a == width && option.b == height;
        });
    };
    if (nativeWidth > 0 && !hasResolution(nativeWidth, nativeHeight)) {
        resolutions.append({ tr("Native"), nativeWidth, nativeHeight });
    }
    if (!hasResolution(current.width, current.height)) {
        resolutions.append({ tr("%1×%2").arg(current.width).arg(current.height), current.width, current.height });
    }
    std::sort(resolutions.begin(), resolutions.end(), [](const Option& left, const Option& right) {
        return (qint64)left.a * left.b < (qint64)right.a * right.b;
    });

    // Frame rate
    QVector<int> frameRates = { 30, 60, 90, 120 };
    if (nativeFps > 0 && !frameRates.contains(nativeFps)) {
        frameRates.append(nativeFps);
    }
    if (!frameRates.contains(current.fps)) {
        frameRates.append(current.fps);
    }
    std::sort(frameRates.begin(), frameRates.end());
    for (int fps : frameRates) {
        m_Options[RowFrameRate].append({ tr("%1 FPS").arg(fps), fps, 0 });
    }

    // Video codec
    m_Options[RowVideoCodec] = {
        { tr("Auto"), StreamingPreferences::VCC_AUTO, 0 },
        { tr("H.264"), StreamingPreferences::VCC_FORCE_H264, 0 },
        { tr("HEVC"), StreamingPreferences::VCC_FORCE_HEVC, 0 },
        { tr("AV1"), StreamingPreferences::VCC_FORCE_AV1, 0 },
    };

    const StreamingPreferences::VideoCodecConfig currentCodec = normalizeCodec(current.videoCodecConfig);

    for (int row = 0; row < RowStats; row++) {
        m_OptionIndex[row] = 0;
        for (int i = 0; i < m_Options[row].size(); i++) {
            const Option& option = m_Options[row][i];
            if ((row == RowResolution && option.a == current.width && option.b == current.height) ||
                    (row == RowFrameRate && option.a == current.fps) ||
                    (row == RowVideoCodec && option.a == currentCodec)) {
                m_OptionIndex[row] = i;
                break;
            }
        }
        m_InitialIndex[row] = m_OptionIndex[row];
    }

    // Start with everything in its final state, only the panel itself moves
    m_Open = true;
    m_SettingsShown = 0;
    for (int element = 0; element < ElementMax; element++) {
        m_Highlight[element] = element == focusedElement() ? 1 : 0;
    }

    // The first drawing takes the longest, so do it before the slide starts
    paint();
    m_Dirty = false;

    m_OverlayManager.setOverlayState(Overlay::OverlayStreamMenu, true);
    present();
    slideTo(1);
}

void StreamMenu::close()
{
    if (m_Open) {
        m_Open = false;
        m_DraggingVolume = false;
        slideTo(0);
    }
}

void StreamMenu::hide()
{
    if (m_Open || m_Sliding) {
        m_Open = false;
        m_DraggingVolume = false;
        m_Dirty = false;
        m_Sliding = false;
        m_OverlayManager.slide().jump(0);
        m_OverlayManager.setOverlayState(Overlay::OverlayStreamMenu, false);
    }
}

bool StreamMenu::isOpen() const
{
    return m_Open;
}

void StreamMenu::slideTo(double target)
{
    startTicking();
    m_Sliding = true;

    // Fast start and a soft landing, without any overshoot
    const bool opening = target > m_OverlayManager.slide().position();
    const QString motion = opening ? "menuIn" : "menuOut";
    m_OverlayManager.slide().start(target, MotionStore::get()->ms(motion, opening ? SLIDE_IN_MS : SLIDE_OUT_MS),
                                   [&motion](double progress) {
        return MotionStore::get()->ease(motion, progress, 1 - qPow(1 - progress, 4));
    });
}

void StreamMenu::startTicking()
{
    // Don't count the time since the last animation
    if (!needsTick()) {
        m_LastTick = SDL_GetTicks();
    }
}

void StreamMenu::refresh()
{
    if (m_Open || m_Sliding) {
        startTicking();
        m_Dirty = true;
    }
}

bool StreamMenu::needsTick() const
{
    return m_Sliding || needsUpload();
}

bool StreamMenu::needsUpload() const
{
    if (m_Dirty) {
        return true;
    }
    if (!m_Open) {
        return false;
    }
    if (m_Tuner.needsTick()) {
        return true;
    }

    if (m_SettingsShown != (m_SettingsOpen ? 1 : 0)) {
        return true;
    }
    const int focused = focusedElement();
    for (int element = 0; element < ElementMax; element++) {
        if (m_Highlight[element] != (element == focused ? 1 : 0)) {
            return true;
        }
    }
    return false;
}

void StreamMenu::tick()
{
    if (!needsTick()) {
        return;
    }

    // Read this first, so that the last call shows the final position
    const bool sliding = m_OverlayManager.slide().isMoving();

    // Large panels take longer to draw and upload, so update them less often
    const bool rendererSlides = m_OverlayManager.isOverlaySlideSupported();
    const bool largeUpload = m_Panel.width() > 2560 && (needsUpload() || !rendererSlides);
    const Uint32 now = SDL_GetTicks();
    const Uint32 elapsed = now - m_LastTick;
    if (elapsed < (largeUpload ? 15u : 8u) && !m_Panel.isNull()) {
        return;
    }
    m_LastTick = now;

    bool paintNeeded = m_Dirty || m_Panel.isNull();
    bool presentNeeded = paintNeeded;
    m_Dirty = false;

    if (m_Open) {
        // Nothing was moving before after a longer pause, so begin with a normal step
        const double step = elapsed > 50 ? 16 : elapsed;
        paintNeeded |= approach(m_SettingsShown, m_SettingsOpen ? 1 : 0, step, SETTINGS_TIME);
        const int focused = focusedElement();
        for (int element = 0; element < ElementMax; element++) {
            paintNeeded |= approach(m_Highlight[element], element == focused ? 1 : 0, step, HIGHLIGHT_TIME);
        }
    }

    if (isTunerVisible() && m_Tuner.needsTick()) {
        m_Tuner.tick();
        presentNeeded = true;
    }

    if (m_Sliding) {
        m_Sliding = sliding;
        if (rendererSlides) {
            m_OverlayManager.redrawOverlay(Overlay::OverlayStreamMenu);
        }
        else {
            presentNeeded = true;
        }
    }

    const bool hidden = !m_Sliding && m_OverlayManager.slide().target() <= 0;
    if (hidden && m_Open) {
        // Only the tuner closes the menu without really closing it
        slideTo(1);
    }
    else if (hidden) {
        m_OverlayManager.setOverlayState(Overlay::OverlayStreamMenu, false);
        return;
    }

    if (paintNeeded) {
        paint();
    }
    if (paintNeeded || presentNeeded) {
        present();
    }
}

int StreamMenu::visibleHeight() const
{
    return m_OverlayManager.slide().visibleRows(m_Panel.height());
}

QImage StreamMenu::getVisiblePanel() const
{
    const int height = visibleHeight();
    return height > 0 ? m_Panel.copy(0, 0, m_Panel.width(), height) : QImage();
}

void StreamMenu::present()
{
    // Renderers put the overlay at the bottom of the window. If they can't make it
    // slide, the part of the panel that is still below the window is left out.
    const bool rendererSlides = m_OverlayManager.isOverlaySlideSupported();
    const int height = rendererSlides ? m_Panel.height() : visibleHeight();
    const bool tuner = isTunerVisible();
    if (height <= 0 && !tuner) {
        return;
    }

    // The tuner stays where it is while the menu moves
    const int top = tuner ? StreamTuner::height(m_Layout.u) + m_Panel.height() - height : 0;
    SDL_Surface* surface = StreamFade::createSurface(m_Panel.width(), top + height);
    if (surface == nullptr) {
        return;
    }

    if (tuner) {
        const QImage& image = m_Tuner.image(m_Layout.u);
        const int left = tunerLeft();
        const int width = qMin(image.width(), m_Panel.width() - left);
        for (int y = 0; y < image.height(); y++) {
            memcpy((Uint8*)surface->pixels + y * surface->pitch + left * 4, image.constScanLine(y), width * 4);
        }
    }

    for (int y = 0; y < height; y++) {
        memcpy((Uint8*)surface->pixels + (top + y) * surface->pitch, m_Panel.constScanLine(y), m_Panel.width() * 4);
    }

    m_OverlayManager.updateOverlaySurface(Overlay::OverlayStreamMenu, surface, rendererSlides ? top : -1);
}

void StreamMenu::setSavedSettings(const StreamSettings& saved)
{
    m_SavedSettings = saved;
    m_SavedSettings.videoCodecConfig = normalizeCodec(saved.videoCodecConfig);
    m_JustSaved = true;
    refresh();
}

void StreamMenu::setCurrentWindowMode(StreamingPreferences::WindowMode windowMode, bool applied)
{
    if (applied) {
        // Allow this mode to be saved later
        m_AppliedRows |= RowMaskDisplayMode;
    }
    m_WindowMode = windowMode;
    refresh();
}

StreamMenu::StreamSettings StreamMenu::getSelectedSettings() const
{
    StreamSettings settings;
    const Option& resolution = m_Options[RowResolution][m_OptionIndex[RowResolution]];
    settings.width = resolution.a;
    settings.height = resolution.b;
    settings.fps = m_Options[RowFrameRate][m_OptionIndex[RowFrameRate]].a;
    settings.videoCodecConfig = (StreamingPreferences::VideoCodecConfig)m_Options[RowVideoCodec][m_OptionIndex[RowVideoCodec]].a;
    settings.windowMode = m_WindowMode;
    return settings;
}

int StreamMenu::getVolume() const
{
    return m_Volume;
}

StreamingPreferences::WindowMode StreamMenu::getWindowMode() const
{
    return m_WindowMode;
}

bool StreamMenu::hasSettingsChanges() const
{
    for (int row = 0; row < RowStats; row++) {
        if (m_OptionIndex[row] != m_InitialIndex[row]) {
            return true;
        }
    }
    return false;
}

unsigned StreamMenu::getChangedRows() const
{
    unsigned rows = m_AppliedRows;
    for (int row = 0; row < RowStats; row++) {
        if (m_OptionIndex[row] != m_InitialIndex[row]) {
            rows |= rowMask(row);
        }
    }
    return rows;
}

bool StreamMenu::canSaveSettings() const
{
    // Only changed rows are saved, so unchanged rows can't enable Save
    unsigned changedRows = getChangedRows();
    StreamSettings selected = getSelectedSettings();

    if ((changedRows & RowMaskResolution) &&
            (selected.width != m_SavedSettings.width || selected.height != m_SavedSettings.height)) {
        return true;
    }
    if ((changedRows & RowMaskFrameRate) && selected.fps != m_SavedSettings.fps) {
        return true;
    }
    if ((changedRows & RowMaskVideoCodec) && selected.videoCodecConfig != m_SavedSettings.videoCodecConfig) {
        return true;
    }
    if ((changedRows & RowMaskDisplayMode) && selected.windowMode != m_SavedSettings.windowMode) {
        return true;
    }
    return false;
}

int StreamMenu::focusedElement() const
{
    if (!m_SettingsOpen) {
        return m_SelectedItem;
    }
    return m_SettingsRow == RowButtons ? buttonElement(m_SelectedButton) : rowElement(m_SettingsRow);
}

void StreamMenu::setSelectedItem(int item)
{
    if (item != m_SelectedItem) {
        m_SelectedItem = item;

        // Moving away disarms force quit
        m_ForceQuitArmed = false;
        m_AdjustingVolume = false;
    }
}

void StreamMenu::moveSelection(int delta)
{
    int item = m_SelectedItem;
    do {
        item = (item + delta + ItemMax) % ItemMax;
    } while (item == ItemDisplayMode && m_WindowModes.size() < 2);
    setSelectedItem(item);
}

void StreamMenu::openSettings()
{
    m_SettingsOpen = true;
    m_SettingsRow = RowResolution;
    m_SelectedButton = ButtonApply;
    m_JustSaved = false;
}

void StreamMenu::closeSettings()
{
    // Changes that were not applied would be invisible now, so drop them
    for (int row = 0; row < RowStats; row++) {
        m_OptionIndex[row] = m_InitialIndex[row];
    }
    m_SettingsOpen = false;
}

void StreamMenu::focusButtonRow()
{
    m_SettingsRow = RowButtons;
    m_SelectedButton = hasSettingsChanges() ? ButtonApply : canSaveSettings() ? ButtonSave : ButtonCancel;
}

StreamMenu::Action StreamMenu::activateButton(int button)
{
    switch (button) {
    case ButtonApply:
        return hasSettingsChanges() ? Action::ApplySettings : Action::None;
    case ButtonSave:
        return canSaveSettings() ? Action::SaveSettings : Action::None;
    default:
        closeSettings();
        return Action::None;
    }
}

StreamMenu::Action StreamMenu::adjustRow(int row, int delta)
{
    if (row == RowStats) {
        return Action::ToggleStatsOverlay;
    }

    m_OptionIndex[row] = qBound(0, m_OptionIndex[row] + delta, (int)m_Options[row].size() - 1);
    m_JustSaved = false;
    return Action::None;
}

StreamMenu::Action StreamMenu::setVolume(int volume)
{
    volume = qBound(0, volume, 100);
    if (volume == m_Volume) {
        return Action::None;
    }

    m_Volume = volume;
    return Action::SetVolume;
}

// Up and down change the value of the selected tile
StreamMenu::Action StreamMenu::adjustItem(int item, int delta)
{
    if (item == ItemVolume) {
        return setVolume(m_Volume + delta * VOLUME_STEP);
    }
    else if (item == ItemDisplayMode && m_WindowModes.size() > 1) {
        const int count = m_WindowModes.size();
        const int index = qMax(0, (int)m_WindowModes.indexOf(m_WindowMode));
        m_WindowMode = m_WindowModes[(index - delta + count) % count];
        return Action::SetWindowMode;
    }
    return Action::None;
}

StreamMenu::Action StreamMenu::activateItem(int item)
{
    switch (item) {
    case ItemQuitStream:
        return Action::QuitStream;

    case ItemStreamSettings:
        openSettings();
        return Action::None;

    case ItemVolume:
        m_AdjustingVolume = !m_AdjustingVolume;
        return Action::None;

    case ItemDisplayMode:
        return adjustItem(item, -1);

    case ItemForceQuitApp:
        // Require a second confirmation before sending Alt+F4
        if (m_ForceQuitArmed) {
            return Action::ForceQuitApp;
        }
        m_ForceQuitArmed = true;
        return Action::None;
    }

    return Action::None;
}

StreamMenu::Action StreamMenu::navigate(Nav nav)
{
    // The Session redraws the menu after most actions, but it's cheap to ask twice
    const Action action = m_SettingsOpen ? navigateSettings(nav) : navigateTiles(nav);
    refresh();
    return action;
}

StreamMenu::Action StreamMenu::navigateTiles(Nav nav)
{
    switch (nav) {
    case NavLeft:
    case NavRight:
        if (m_AdjustingVolume) {
            return adjustItem(ItemVolume, nav == NavLeft ? -1 : 1);
        }
        moveSelection(nav == NavLeft ? -1 : 1);
        break;
    case NavPrev:
        moveSelection(-1);
        break;
    case NavNext:
        moveSelection(1);
        break;
    case NavUp:
        return adjustItem(m_SelectedItem, 1);
    case NavDown:
        return adjustItem(m_SelectedItem, -1);
    case NavAccept:
        return activateItem(m_SelectedItem);
    case NavBack:
        if (m_AdjustingVolume || m_ForceQuitArmed) {
            m_AdjustingVolume = m_ForceQuitArmed = false;
            break;
        }
        return Action::Close;
    }
    return Action::None;
}

StreamMenu::Action StreamMenu::navigateSettings(Nav nav)
{
    const bool onButtons = m_SettingsRow == RowButtons;

    switch (nav) {
    case NavUp:
    case NavPrev:
        // The shoulder buttons and Tab stop at each button
        if (onButtons && nav == NavPrev && m_SelectedButton > 0) {
            m_SelectedButton--;
        }
        else if (m_SettingsRow > 0) {
            m_SettingsRow--;
        }
        break;
    case NavDown:
    case NavNext:
        if (onButtons) {
            if (nav == NavNext && m_SelectedButton < ButtonMax - 1) {
                m_SelectedButton++;
            }
        }
        else if (m_SettingsRow == RowStats) {
            focusButtonRow();
        }
        else {
            m_SettingsRow++;
        }
        break;
    case NavLeft:
    case NavRight:
    {
        const int delta = nav == NavLeft ? -1 : 1;
        if (!onButtons) {
            return adjustRow(m_SettingsRow, delta);
        }
        m_SelectedButton = qBound(0, m_SelectedButton + delta, ButtonMax - 1);
        break;
    }
    case NavAccept:
        if (onButtons) {
            return activateButton(m_SelectedButton);
        }
        else if (m_SettingsRow == RowStats) {
            return adjustRow(RowStats, 1);
        }
        focusButtonRow();
        break;
    case NavBack:
        closeSettings();
        break;
    }
    return Action::None;
}

QPoint StreamMenu::windowToPanel(int x, int y) const
{
    int windowWidth, windowHeight;
    SDL_GetWindowSize(m_Window, &windowWidth, &windowHeight);
    const QSize drawable = StreamFade::drawableSize(m_Window);

    // Mouse coordinates are in window points but the overlay is in pixels
    if (windowWidth > 0 && windowHeight > 0) {
        x = x * drawable.width() / windowWidth;
        y = y * drawable.height() / windowHeight;
    }

    // Renderers place the overlay at the bottom of the drawable area
    return QPoint(x - (drawable.width() - m_Panel.width()) / 2, y - (drawable.height() - visibleHeight()));
}

int StreamMenu::volumeAt(int x) const
{
    const QRect& bar = m_Layout.volumeBar;
    const double position = (double)(x - bar.left()) / qMax(1, bar.width());
    return qBound(0, qRound(position * 100 / VOLUME_STEP) * VOLUME_STEP, 100);
}

bool StreamMenu::isTunerVisible() const
{
    return m_Open && m_Tuner.isOpen() && !m_Panel.isNull();
}

int StreamMenu::tunerLeft()
{
    // Aligned with the back button
    return qMax(0, m_Layout.back.right() + 1 - m_Tuner.image(m_Layout.u).width());
}

// Returns true if the event is for the tuner instead of the menu
bool StreamMenu::handleTunerEvent(const SDL_Event& event)
{
    if (!isTunerVisible() || m_DraggingVolume) {
        return false;
    }

    // Position in the box, which is above the space of the whole menu
    auto toTuner = [this](int x, int y) {
        return windowToPanel(x, y) + QPoint(-tunerLeft(), StreamTuner::height(m_Layout.u) + m_Panel.height() - visibleHeight());
    };

    if (event.type == SDL_MOUSEMOTION) {
        const QPoint pos = toTuner(event.motion.x, event.motion.y);
        if (m_Tuner.hover(pos)) {
            refresh();
        }
        return m_Tuner.image(m_Layout.u).rect().contains(pos);
    }
    if (event.type == SDL_MOUSEWHEEL) {
        if (event.wheel.y == 0 || m_Tuner.wheel(event.wheel.y > 0 ? 1 : -1) == StreamTuner::Result::None) {
            return false;
        }
        refresh();
        return true;
    }
    if (event.type == SDL_MOUSEBUTTONDOWN) {
        const QPoint pos = toTuner(event.button.x, event.button.y);
        if (!m_Tuner.image(m_Layout.u).rect().contains(pos)) {
            return false;
        }

        // See handleMouseEvent() for the short clicks
        if (event.button.button == SDL_BUTTON_LEFT &&
                (m_LastMouseUp == 0 || event.button.timestamp - m_LastMouseUp >= 10)) {
            refresh();
            if (m_Tuner.press(pos) == StreamTuner::Result::PlayMenu) {
                slideTo(0);
            }
        }
        return true;
    }
    return false;
}

StreamMenu::Action StreamMenu::handleMouseEvent(const SDL_Event& event)
{
    switch (event.type) {
    case SDL_MOUSEMOTION:
    {
        const QPoint pos = windowToPanel(event.motion.x, event.motion.y);

        if (m_DraggingVolume) {
            return setVolume(volumeAt(pos.x()));
        }

        // The element below the cursor gets the focus
        if (m_SettingsOpen) {
            for (int row = 0; row < RowMax; row++) {
                if (m_Layout.rows[row].contains(pos)) {
                    m_SettingsRow = row;
                }
            }
            for (int button = 0; button < ButtonMax; button++) {
                if (m_Layout.buttons[button].contains(pos)) {
                    m_SettingsRow = RowButtons;
                    m_SelectedButton = button;
                }
            }
        }
        else {
            for (int item = 0; item < ItemMax; item++) {
                if (m_Layout.tiles[item].contains(pos) && m_SelectedItem != item) {
                    setSelectedItem(item);
                    refresh();
                }
            }
        }
        return Action::None;
    }

    case SDL_MOUSEBUTTONDOWN:
    {
        // On X11, SDL can report very short clicks (like taps on a touchpad)
        // twice in a row. Nobody clicks again within a few milliseconds.
        if (m_LastMouseUp != 0 && event.button.timestamp - m_LastMouseUp < 10) {
            return Action::None;
        }

        if (event.button.button == SDL_BUTTON_RIGHT) {
            return navigate(NavBack);
        }
        else if (event.button.button != SDL_BUTTON_LEFT) {
            return Action::None;
        }

        refresh();
        const QPoint pos = windowToPanel(event.button.x, event.button.y);

        // Clicking outside of the menu closes it
        if (pos.y() < 0) {
            return Action::Close;
        }
        if (m_Layout.back.contains(pos)) {
            if (m_SettingsOpen) {
                closeSettings();
                return Action::None;
            }
            return Action::Close;
        }

        if (m_SettingsOpen) {
            for (int row = 0; row < RowMax; row++) {
                if (m_Layout.rows[row].contains(pos)) {
                    m_SettingsRow = row;

                    // Clicking next to the arrows goes through all values
                    if (m_Layout.previous[row].contains(pos)) {
                        return adjustRow(row, -1);
                    }
                    else if (row != RowStats && !m_Layout.next[row].contains(pos) &&
                             m_OptionIndex[row] == m_Options[row].size() - 1) {
                        return adjustRow(row, -m_OptionIndex[row]);
                    }
                    return adjustRow(row, 1);
                }
            }
            for (int button = 0; button < ButtonMax; button++) {
                if (m_Layout.buttons[button].contains(pos)) {
                    m_SettingsRow = RowButtons;
                    m_SelectedButton = button;
                    return activateButton(button);
                }
            }
            return Action::None;
        }

        for (int item = 0; item < ItemMax; item++) {
            if (m_Layout.tiles[item].contains(pos)) {
                setSelectedItem(item);
                if (item != ItemVolume) {
                    return activateItem(item);
                }

                // The bar is thin, so accept clicks around it as well
                const int margin = qRound(14 * m_Layout.u);
                if (m_Layout.volumeBar.adjusted(-margin, -margin, margin, margin).contains(pos)) {
                    m_DraggingVolume = true;
                    return setVolume(volumeAt(pos.x()));
                }
            }
        }
        return Action::None;
    }

    case SDL_MOUSEBUTTONUP:
        m_LastMouseUp = event.button.timestamp;
        m_DraggingVolume = false;
        return Action::None;

    case SDL_MOUSEWHEEL:
        if (event.wheel.y != 0) {
            const int delta = event.wheel.y > 0 ? 1 : -1;
            if (!m_SettingsOpen && m_SelectedItem == ItemVolume) {
                return adjustItem(ItemVolume, delta);
            }
            else if (m_SettingsOpen && m_SettingsRow < RowStats) {
                refresh();
                return adjustRow(m_SettingsRow, delta);
            }
        }
        return Action::None;
    }

    return Action::None;
}

bool StreamMenu::handleEvent(const SDL_Event& event, Action& action)
{
    action = Action::None;

    if (!m_Open) {
        return false;
    }

    bool wasUsingGamepad = m_UsingGamepad;

    switch (event.type) {
    case SDL_KEYDOWN:
    {
        const SDL_Keysym& keysym = event.key.keysym;
        const bool comboModifiers = (keysym.mod & KMOD_CTRL) && (keysym.mod & KMOD_ALT) && (keysym.mod & KMOD_SHIFT);
        if (comboModifiers && (keysym.sym == SDLK_o || keysym.scancode == SDL_SCANCODE_O)) {
            // The shortcut that opened the menu closes it again, but holding
            // it must not close the menu it just opened
            m_UsingGamepad = false;
            if (!event.key.repeat) {
                action = Action::Close;
            }
            return true;
        }
        else if (comboModifiers && !isModifierKey(keysym.sym)) {
            // Let the input handler perform its other key combos while the menu is open
            return false;
        }

        m_UsingGamepad = false;

        // Same keys as for the motion panel of the UI, see MotionLab.qml. Only in dev builds.
#ifdef Q_OS_DARWIN
        const int tunerModifiers = KMOD_CTRL | KMOD_GUI;
#else
        const int tunerModifiers = KMOD_CTRL;
#endif
        if (MotionStore::toolsEnabled() && (keysym.mod & tunerModifiers) && (keysym.mod & KMOD_SHIFT) &&
                (keysym.sym == SDLK_m || keysym.scancode == SDL_SCANCODE_M)) {
            if (!event.key.repeat) {
                m_Tuner.toggle();
                refresh();
            }
            return true;
        }

        // Holding a key must not flip through the display modes
        if (event.key.repeat && !m_SettingsOpen && m_SelectedItem == ItemDisplayMode &&
                (keysym.sym == SDLK_UP || keysym.sym == SDLK_DOWN)) {
            return true;
        }

        switch (keysym.sym) {
        case SDLK_LEFT:
            action = navigate(NavLeft);
            break;
        case SDLK_RIGHT:
            action = navigate(NavRight);
            break;
        case SDLK_UP:
            action = navigate(NavUp);
            break;
        case SDLK_DOWN:
            action = navigate(NavDown);
            break;
        case SDLK_TAB:
            action = navigate((keysym.mod & KMOD_SHIFT) ? NavPrev : NavNext);
            break;
        case SDLK_RETURN:
        case SDLK_KP_ENTER:
        case SDLK_SPACE:
            if (!event.key.repeat) {
                action = navigate(NavAccept);
            }
            break;
        case SDLK_ESCAPE:
        case SDLK_BACKSPACE:
            if (!event.key.repeat) {
                action = navigate(NavBack);
            }
            break;
        default:
            break;
        }
        break;
    }

    case SDL_KEYUP:
        // The input handler only forwards releases of keys it saw pressed. Keys were
        // raised when the menu opened, so releases of menu keys are dropped there, while
        // keys passed through above (Ctrl+Alt+Shift combos) are released on the host.
        return false;

    case SDL_TEXTINPUT:
    case SDL_TEXTEDITING:
        // Keys were raised on the host when the menu opened
        return true;

    case SDL_MOUSEMOTION:
    case SDL_MOUSEBUTTONDOWN:
    case SDL_MOUSEBUTTONUP:
    case SDL_MOUSEWHEEL:
        m_UsingGamepad = false;
        if (!handleTunerEvent(event)) {
            action = handleMouseEvent(event);
        }
        break;

    case SDL_FINGERDOWN:
    case SDL_FINGERMOTION:
    case SDL_FINGERUP:
        // SDL synthesizes mouse events from touches, which we use instead
        return true;

    case SDL_CONTROLLERBUTTONDOWN:
    {
        m_UsingGamepad = true;

        Uint8 button = event.cbutton.button;
        if (m_SwapFaceButtons) {
            if (button == SDL_CONTROLLER_BUTTON_A) {
                button = SDL_CONTROLLER_BUTTON_B;
            }
            else if (button == SDL_CONTROLLER_BUTTON_B) {
                button = SDL_CONTROLLER_BUTTON_A;
            }
        }

        switch (button) {
        case SDL_CONTROLLER_BUTTON_DPAD_LEFT:
            action = navigate(NavLeft);
            break;
        case SDL_CONTROLLER_BUTTON_DPAD_RIGHT:
            action = navigate(NavRight);
            break;
        case SDL_CONTROLLER_BUTTON_DPAD_UP:
            action = navigate(NavUp);
            break;
        case SDL_CONTROLLER_BUTTON_DPAD_DOWN:
            action = navigate(NavDown);
            break;
        case SDL_CONTROLLER_BUTTON_LEFTSHOULDER:
            action = navigate(NavPrev);
            break;
        case SDL_CONTROLLER_BUTTON_RIGHTSHOULDER:
            action = navigate(NavNext);
            break;
        case SDL_CONTROLLER_BUTTON_A:
            action = navigate(NavAccept);
            break;
        case SDL_CONTROLLER_BUTTON_B:
            action = navigate(NavBack);
            break;
        case SDL_CONTROLLER_BUTTON_START:
            action = Action::Close;
            break;
        default:
            break;
        }
        break;
    }

    case SDL_CONTROLLERBUTTONUP:
        // Let the input handler see button releases to keep its gamepad state in sync
        return false;

    case SDL_CONTROLLERAXISMOTION:
    {
        int axis;
        if (event.caxis.axis == SDL_CONTROLLER_AXIS_LEFTX) {
            axis = 0;
        }
        else if (event.caxis.axis == SDL_CONTROLLER_AXIS_LEFTY) {
            axis = 1;
        }
        else {
            return true;
        }

        int direction = event.caxis.value > STICK_NAV_THRESHOLD ? 1 :
                        event.caxis.value < -STICK_NAV_THRESHOLD ? -1 : 0;
        if (direction != m_StickDirection[axis]) {
            m_StickDirection[axis] = direction;
            if (direction != 0) {
                m_UsingGamepad = true;
                if (axis == 0) {
                    action = navigate(direction < 0 ? NavLeft : NavRight);
                }
                else {
                    action = navigate(direction < 0 ? NavUp : NavDown);
                }
            }
        }
        return true;
    }

#if SDL_VERSION_ATLEAST(2, 0, 14)
    case SDL_CONTROLLERSENSORUPDATE:
    case SDL_CONTROLLERTOUCHPADDOWN:
    case SDL_CONTROLLERTOUCHPADUP:
    case SDL_CONTROLLERTOUCHPADMOTION:
        return true;
#endif

    default:
        return false;
    }

    // Update the hints if the input device changed
    if (wasUsingGamepad != m_UsingGamepad) {
        refresh();
    }

    return true;
}

void StreamMenu::computeLayout()
{
    const QSize drawable = StreamFade::drawableSize(m_Window);
    const double u = SDL_max(0.1, SDL_min(drawable.width() / 1280.0, drawable.height() / 720.0));

    Layout layout = {};
    layout.u = u;
    layout.size = QSize(drawable.width(), qMin(drawable.height(), qRound(PANEL_HEIGHT * u)));

    // The panel is as wide as the window, with the content in the middle
    const double left = (drawable.width() - CONTENT_WIDTH * u) / 2;
    auto rect = [=](double x, double y, double width, double height) {
        return QRect(qRound(left + x * u), qRound(y * u), qRound(width * u), qRound(height * u));
    };

    layout.art = rect(0, 56, 54, 54);
    layout.name = rect(72, 58, 760, 28);
    layout.subtitle = rect(72, 86, 760, 21);
    layout.back = rect(CONTENT_WIDTH - 260, 60, 260, 46); // Shrinks to its text in paintBase()

    // Tiles
    const int count = m_WindowModes.size() > 1 ? ItemMax : ItemMax - 1;
    const double gap = 16;
    const double tileWidth = (CONTENT_WIDTH - gap * (count - 1)) / count;
    double x = 0;
    for (int item = 0; item < ItemMax; item++) {
        if (item == ItemDisplayMode && count < ItemMax) {
            continue;
        }
        layout.tiles[item] = rect(x, 144, tileWidth, 164);
        if (item == ItemVolume) {
            layout.volumeBar = rect(x + 22, 144 + 128, tileWidth - 44, 8);
        }
        x += tileWidth + gap;
    }

    // Settings, with the second half of the rows in the right column
    const double rowWidth = (CONTENT_WIDTH - 12) / 2.0;
    for (int row = 0; row < RowMax; row++) {
        const double rowX = row / 2 * (rowWidth + 12);
        const double rowY = 136 + row % 2 * (68 + 12);
        layout.rows[row] = rect(rowX, rowY, rowWidth, 68);
        if (row != RowStats) {
            layout.previous[row] = rect(rowX + rowWidth - 212, rowY + 12, 44, 44);
            layout.next[row] = rect(rowX + rowWidth - 56, rowY + 12, 44, 44);
        }
    }
    x = 0;
    for (int button = 0; button < ButtonMax; button++) {
        layout.buttons[button] = rect(x, 304, 132, 50);
        x += 132 + 12;
    }

    m_Layout = layout;
}

QString StreamMenu::backKeyName() const
{
    // Swapped face buttons go back with the physical A button
    if (m_UsingGamepad) {
        return m_SwapFaceButtons ? QStringLiteral("A") : QStringLiteral("B");
    }
    return tr("Esc");
}

QString StreamMenu::currentValue(int row) const
{
    return m_Options[row][m_InitialIndex[row]].label;
}

void StreamMenu::drawIcon(QPainter& painter, const QString& name, const QRect& rect, const QColor& color, bool flipped)
{
    // The icons are white and get their color each time, since it is animated
    const QString key = QString("%1|%2").arg(name).arg(rect.width());
    auto it = m_IconCache.constFind(key);
    if (it == m_IconCache.constEnd()) {
        QImage icon(rect.size(), QImage::Format_ARGB32_Premultiplied);
        icon.fill(Qt::transparent);

        QSvgRenderer renderer(QString(":/res/console/%1.svg").arg(name));
        QPainter iconPainter(&icon);
        iconPainter.setRenderHint(QPainter::Antialiasing);
        renderer.render(&iconPainter);
        iconPainter.end();

        it = m_IconCache.insert(key, icon);
    }

    QImage icon = flipped ? it->transformed(QTransform::fromScale(1, -1)) : *it;
    QPainter iconPainter(&icon);
    iconPainter.setCompositionMode(QPainter::CompositionMode_SourceIn);
    iconPainter.fillRect(icon.rect(), color);
    iconPainter.end();

    painter.drawImage(rect.topLeft(), icon);
}

void StreamMenu::paintBase()
{
    const double u = m_Layout.u;
    const QString backText = m_SettingsOpen ? tr("Back") : tr("Back to game");
    const QString backKey = backKeyName();

    m_Base = QImage(m_Layout.size, QImage::Format_ARGB32_Premultiplied);
    m_Base.fill(Qt::transparent);

    QPainter painter(&m_Base);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.setRenderHint(QPainter::TextAntialiasing);
    painter.setRenderHint(QPainter::SmoothPixmapTransform);

    // The top blends into the stream
    QLinearGradient gradient(0, 0, 0, m_Layout.size.height());
    for (int i = 0; i <= 10; i++) {
        const double eased = 0.5 - 0.5 * qCos(i / 10.0 * M_PI);
        gradient.setColorAt(i / 10.0 * 0.34, QColor(6, 10, 28, qRound(238 * eased)));
    }
    gradient.setColorAt(1, QColor(6, 10, 28, 250));
    painter.setCompositionMode(QPainter::CompositionMode_Source);
    painter.fillRect(m_Base.rect(), gradient);
    painter.setCompositionMode(QPainter::CompositionMode_SourceOver);

    // App
    const QImage art = ConsoleImageProvider::coverTile(m_BoxArtPath, m_Layout.art.width());
    if (!art.isNull()) {
        painter.drawImage(m_Layout.art.topLeft(), art);
    }
    else {
        fillRounded(painter, m_Layout.art, m_Layout.art.width() / 6.0, QColor(0x1A, 0x28, 0x57));
        painter.setFont(menuFont(22 * u, QFont::Bold));
        painter.setPen(k_TextColor);
        painter.drawText(m_Layout.art, Qt::AlignCenter, m_AppName.left(1).toUpper());
    }
    painter.setFont(menuFont(20 * u, QFont::Bold));
    painter.setPen(k_TextColor);
    drawFittedText(painter, m_Layout.name, Qt::AlignLeft | Qt::AlignVCenter, m_AppName);
    painter.setFont(menuFont(14 * u));
    painter.setPen(k_DimTextColor);
    drawFittedText(painter, m_Layout.subtitle, Qt::AlignLeft | Qt::AlignVCenter, tr("From %1").arg(m_PcName));

    // Back button
    const QFont keyFont = menuFont(11 * u, QFont::Bold);
    const QFont backFont = menuFont(15 * u, QFont::DemiBold);
    const int keyHeight = qRound(20 * u);
    const int keyWidth = qMax(keyHeight, textWidth(painter, keyFont, backKey) + qRound(12 * u));
    const int backWidth = textWidth(painter, backFont, backText);
    const int padding = qRound(20 * u), spacing = qRound(10 * u);
    m_Layout.back.setLeft(qMax(m_Layout.back.left(),
                               m_Layout.back.right() + 1 - (2 * padding + keyWidth + spacing + backWidth)));
    fillRounded(painter, m_Layout.back, 15 * u, withAlpha(Qt::white, 0.14));

    const QRect key(m_Layout.back.left() + padding, m_Layout.back.center().y() - keyHeight / 2 + 1, keyWidth, keyHeight);
    painter.setBrush(Qt::NoBrush);
    painter.setPen(QPen(k_TextColor, qMax(1.0, 1.5 * u)));
    painter.drawRoundedRect(key, 6 * u, 6 * u);
    painter.setFont(keyFont);
    painter.drawText(key, Qt::AlignCenter, backKey);
    painter.setFont(backFont);
    drawFittedText(painter, QRect(key.right() + 1 + spacing, m_Layout.back.top(),
                                  m_Layout.back.right() - padding - key.right() - spacing + 1, m_Layout.back.height()),
                   Qt::AlignLeft | Qt::AlignVCenter, backText);
}

void StreamMenu::paint()
{
    const Layout previous = m_Layout;
    computeLayout();
    if (m_Layout.size.isEmpty()) {
        m_Panel = QImage();
        return;
    }

    const QString baseKey = QString("%1x%2|%3|%4").arg(m_Layout.size.width()).arg(m_Layout.size.height())
            .arg(m_SettingsOpen).arg(backKeyName());
    if (previous.size != m_Layout.size) {
        m_IconCache.clear();
    }
    if (m_BaseKey != baseKey) {
        paintBase();
        m_BaseKey = baseKey;
    }
    else {
        m_Layout.back = previous.back;
    }

    QImage image = m_Base;
    QPainter painter(&image);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.setRenderHint(QPainter::TextAntialiasing);

    // The tiles move out of the way before the settings come in
    const double distance = 36 * m_Layout.u;
    if (m_SettingsShown < 0.5) {
        painter.save();
        painter.setOpacity(1 - 2 * m_SettingsShown);
        painter.translate(-distance * 2 * m_SettingsShown, 0);
        paintTiles(painter);
        painter.restore();
    }
    else {
        painter.save();
        painter.setOpacity(2 * m_SettingsShown - 1);
        painter.translate(distance * 2 * (1 - m_SettingsShown), 0);
        paintSettings(painter);
        painter.restore();
    }
    painter.end();

    m_Panel = image.convertToFormat(QImage::Format_ARGB32);
}

void StreamMenu::paintTiles(QPainter& painter)
{
    const double u = m_Layout.u;

    static const char* const k_Icons[ItemMax] = { "power", "sliders", "speaker", "display", "close" };
    const QString labels[ItemMax] = {
        tr("Quit stream"),
        tr("Stream settings"),
        tr("Volume"),
        tr("Display mode"),
        m_ForceQuitArmed ? tr("Confirm Alt+F4") : tr("Force quit app"),
    };

    QString details[ItemMax];
    details[ItemStreamSettings] = QStringList({ currentValue(RowResolution), currentValue(RowFrameRate),
                                                currentValue(RowVideoCodec) }).join(QStringLiteral("   "));
    details[ItemDisplayMode] =
            m_WindowMode == StreamingPreferences::WM_FULLSCREEN ? tr("Fullscreen") :
            m_WindowMode == StreamingPreferences::WM_FULLSCREEN_DESKTOP ? tr("Borderless") : tr("Windowed");

    for (int item = 0; item < ItemMax; item++) {
        if (m_Layout.tiles[item].isNull()) {
            continue;
        }

        // The selected tile turns white
        const double highlight = m_Highlight[item];
        const QRectF tile = m_Layout.tiles[item];
        const bool danger = item == ItemForceQuitApp;
        QColor background = danger ? mixColors(withAlpha(k_DangerColor, 0.2), Qt::white, highlight) :
                                     withAlpha(Qt::white, 0.1 + 0.9 * highlight);
        QColor foreground = mixColors(k_TextColor, danger ? k_DangerDarkColor : k_DarkTextColor, highlight);
        if (danger && m_ForceQuitArmed) {
            background = k_DangerColor;
            foreground = Qt::white;
        }
        fillRounded(painter, tile, 24 * u, background);

        const int padding = qRound(22 * u);
        const int iconSize = qRound(28 * u);
        const QRect inner = tile.toAlignedRect().adjusted(padding, padding, -padding, -padding);
        drawIcon(painter, k_Icons[item], QRect(inner.topLeft(), QSize(iconSize, iconSize)), foreground);

        // Value or arrows at the top right
        int right = inner.right() + 1;
        if (item == ItemVolume) {
            const QString percent = tr("%1%").arg(m_Volume);
            const QFont font = menuFont(15 * u, QFont::Bold);
            const int width = textWidth(painter, font, percent);
            painter.setFont(font);
            painter.setPen(foreground);
            painter.drawText(QRect(right - width, inner.top(), width, iconSize), Qt::AlignRight | Qt::AlignVCenter, percent);
            right -= width + qRound(8 * u);
        }
        if ((item == ItemVolume || item == ItemDisplayMode) && highlight > 0) {
            const int arrowSize = qRound(13 * u);
            const QColor color = withAlpha(foreground, highlight * 0.7);
            const int center = inner.top() + iconSize / 2;
            drawIcon(painter, "chevron_down", QRect(right - arrowSize, center - arrowSize + qRound(u), arrowSize, arrowSize), color, true);
            drawIcon(painter, "chevron_down", QRect(right - arrowSize, center - qRound(u), arrowSize, arrowSize), color);
        }

        // Label, above the detail text or the volume bar if there is one
        const bool secondLine = !details[item].isEmpty() || item == ItemVolume;
        const int labelHeight = qRound(24 * u), detailHeight = qRound(20 * u);
        const int labelTop = inner.bottom() + 1 - labelHeight - (secondLine ? detailHeight + qRound(4 * u) : 0);
        painter.setFont(menuFont(17 * u, QFont::Bold));
        painter.setPen(foreground);
        drawFittedText(painter, QRect(inner.left(), labelTop, inner.width(), labelHeight),
                       Qt::AlignLeft | Qt::AlignVCenter, labels[item]);

        if (item == ItemVolume) {
            // Thicker while left and right change it as well
            const double grow = m_AdjustingVolume ? 1.5 * u : 0;
            const QRectF bar = QRectF(m_Layout.volumeBar).adjusted(0, -grow, 0, grow);
            const double radius = bar.height() / 2;
            fillRounded(painter, bar, radius, withAlpha(foreground, 0.22));
            if (m_Volume > 0) {
                QRectF filled = bar;
                filled.setWidth(qMax(bar.height(), bar.width() * m_Volume / 100));
                fillRounded(painter, filled, radius, m_AdjustingVolume ? k_ChangedDarkColor : foreground);
            }
        }
        else if (secondLine) {
            painter.setFont(menuFont(13 * u));
            painter.setPen(withAlpha(foreground, 0.75));
            drawFittedText(painter, QRect(inner.left(), inner.bottom() + 1 - detailHeight, inner.width(), detailHeight),
                           Qt::AlignLeft | Qt::AlignVCenter, details[item]);
        }
    }
}

void StreamMenu::paintSettings(QPainter& painter)
{
    const double u = m_Layout.u;

    const QString labels[RowMax] = {
        tr("Resolution"),
        tr("Frame rate"),
        tr("Video codec"),
        tr("Stats overlay"),
    };

    for (int row = 0; row < RowMax; row++) {
        const double highlight = m_Highlight[rowElement(row)];
        const QRect& rect = m_Layout.rows[row];
        const QColor foreground = mixColors(k_TextColor, k_DarkTextColor, highlight);
        fillRounded(painter, rect, 18 * u, withAlpha(Qt::white, 0.1 + 0.9 * highlight));

        const int padding = qRound(22 * u);
        int right = rect.right() + 1 - padding;

        if (row == RowStats) {
            // Switch
            const bool on = m_OverlayManager.isOverlayEnabled(Overlay::OverlayDebug);
            const QRectF track(right - 46 * u, rect.center().y() - 13 * u, 46 * u, 26 * u);
            fillRounded(painter, track, track.height() / 2, on ? QColor(0x4C, 0x7D, 0xFF) : withAlpha(foreground, 0.22));
            const double knob = 20 * u, inset = 3 * u;
            fillRounded(painter, QRectF(on ? track.right() - inset - knob : track.left() + inset, track.top() + inset, knob, knob),
                        knob / 2, Qt::white);
            right = qRound(track.left() - 12 * u);
        }
        else {
            const bool changed = m_OptionIndex[row] != m_InitialIndex[row];
            const QRect& previous = m_Layout.previous[row];
            const QRect& next = m_Layout.next[row];

            // The arrows fade at the ends of the range
            const int arrowSize = qRound(16 * u);
            auto drawArrow = [&](const char* icon, const QRect& area, bool enabled) {
                drawIcon(painter, icon, QRect(area.center().x() - arrowSize / 2, area.center().y() - arrowSize / 2, arrowSize, arrowSize),
                         withAlpha(foreground, enabled ? 0.8 : 0.2));
            };
            drawArrow("chevron_left", previous, m_OptionIndex[row] > 0);
            drawArrow("chevron_right", next, m_OptionIndex[row] < m_Options[row].size() - 1);

            painter.setFont(menuFont(17 * u, QFont::Bold));
            painter.setPen(changed ? mixColors(k_ChangedColor, k_ChangedDarkColor, highlight) : foreground);
            drawFittedText(painter, QRect(previous.right() + 1, rect.top(), next.left() - previous.right() - 1, rect.height()),
                           Qt::AlignCenter, m_Options[row][m_OptionIndex[row]].label);
            right = previous.left();

            // Value of the current stream
            if (changed) {
                QFont font = menuFont(14 * u);
                font.setStrikeOut(true);
                const int width = qMin(textWidth(painter, font, currentValue(row)), qRound(110 * u));
                painter.setFont(font);
                painter.setPen(mixColors(k_DimTextColor, QColor(0x5A, 0x64, 0x80), highlight));
                drawFittedText(painter, QRect(right - width, rect.top(), width, rect.height()),
                               Qt::AlignRight | Qt::AlignVCenter, currentValue(row));
                right -= width + qRound(12 * u);
            }
        }

        painter.setFont(menuFont(15 * u, QFont::DemiBold));
        painter.setPen(mixColors(k_SoftTextColor, k_DarkTextColor, highlight));
        drawFittedText(painter, QRect(rect.left() + padding, rect.top(), right - rect.left() - padding, rect.height()),
                       Qt::AlignLeft | Qt::AlignVCenter, labels[row]);
    }

    const bool canSave = canSaveSettings();
    const bool enabled[ButtonMax] = { hasSettingsChanges(), canSave, true };
    const QString buttonLabels[ButtonMax] = {
        tr("Apply"),
        m_JustSaved && !canSave ? tr("Saved") : tr("Save"),
        tr("Cancel"),
    };
    for (int button = 0; button < ButtonMax; button++) {
        const double highlight = m_Highlight[buttonElement(button)];
        const double strength = enabled[button] ? 1 : 0.45;
        const double resting = button == ButtonCancel ? 0.05 : 0.16;
        const QRect& rect = m_Layout.buttons[button];
        fillRounded(painter, rect, 16 * u, withAlpha(Qt::white, (resting + (1 - resting) * highlight) * strength));

        const int inset = qRound(10 * u);
        painter.setFont(menuFont(16 * u, QFont::Bold));
        painter.setPen(withAlpha(mixColors(k_TextColor, k_DarkTextColor, highlight), enabled[button] ? 1 : 0.55));
        drawFittedText(painter, rect.adjusted(inset, 0, -inset, 0), Qt::AlignCenter, buttonLabels[button]);
    }
}
