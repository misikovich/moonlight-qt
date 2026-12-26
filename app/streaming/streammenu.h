#pragma once

#include <QCoreApplication>
#include <QHash>
#include <QImage>
#include <QRect>
#include <QString>
#include <QVector>

#include "SDL_compat.h"
#include "streamtuner.h"
#include "settings/streamingpreferences.h"

class QPainter;

namespace Overlay {
class OverlayManager;
}

// In-stream quick menu (Ctrl+Alt+Shift+O or Select+L1+R1+Y). It is a panel along the
// bottom of the stream that slides in and out, drawn as a pre-rendered overlay. It only
// manages its own state and drawing; the Session performs the selected action.
class StreamMenu
{
    Q_DECLARE_TR_FUNCTIONS(StreamMenu)

public:
    enum class Action
    {
        None,
        Close,
        QuitStream,
        ForceQuitApp,
        ApplySettings,
        SaveSettings,
        ToggleStatsOverlay,
        SetVolume,
        SetWindowMode,
    };

    struct StreamSettings
    {
        int width;
        int height;
        int fps;
        StreamingPreferences::VideoCodecConfig videoCodecConfig;
        StreamingPreferences::WindowMode windowMode;
    };

    enum SettingsRowMask : unsigned
    {
        RowMaskResolution = 1,
        RowMaskFrameRate = 2,
        RowMaskVideoCodec = 4,
        RowMaskDisplayMode = 8,
    };

    explicit StreamMenu(Overlay::OverlayManager& overlayManager);

    // Sets what the header shows. boxArtPath may be the path of a missing file.
    void setApp(const QString& appName, const QString& pcName, const QString& boxArtPath);

    // appliedRows are the rows already changed by an earlier Apply in this stream.
    // volume is the current client playback volume in percent.
    // windowModes are the display modes that the stream can switch between without
    // reconnecting. The display mode tile is hidden if there is no choice.
    void open(SDL_Window* window, const StreamSettings& current, const StreamSettings& saved,
              bool fromGamepad, bool swapFaceButtons, unsigned appliedRows, int volume,
              const QVector<StreamingPreferences::WindowMode>& windowModes);

    // Slides the menu out. It doesn't handle events anymore from now on.
    void close();

    // Removes the menu without an animation
    void hide();

    bool isOpen() const;

    // While this returns true, tick() must be called every few milliseconds
    bool needsTick() const;
    void tick();

    // Redraws the menu, for example after the window was resized
    void refresh();

    // The part of the menu that is on the screen now
    QImage getVisiblePanel() const;

    // Called after the selected settings were saved without reconnecting
    void setSavedSettings(const StreamSettings& saved);

    // Called when the display mode of the stream window changed. applied is
    // set if this was done in the menu rather than with a key combo.
    void setCurrentWindowMode(StreamingPreferences::WindowMode windowMode, bool applied);

    // Returns true if the event was consumed by the menu. Any action the
    // user selected is returned in action.
    bool handleEvent(const SDL_Event& event, Action& action);

    StreamSettings getSelectedSettings() const;

    // Volume in percent selected with the Volume tile (Action::SetVolume)
    int getVolume() const;

    // Display mode selected with the Display mode tile (Action::SetWindowMode)
    StreamingPreferences::WindowMode getWindowMode() const;

    // Returns true if the selected settings differ from the current stream
    bool hasSettingsChanges() const;

    // Rows whose selection differs from the current stream, combined with
    // the rows changed by an earlier Apply (SettingsRowMask values)
    unsigned getChangedRows() const;

private:
    enum MenuItem
    {
        ItemQuitStream,
        ItemStreamSettings,
        ItemVolume,
        ItemDisplayMode,
        ItemForceQuitApp,
        ItemMax
    };

    enum SettingsRow
    {
        RowResolution,
        RowFrameRate,
        RowVideoCodec,
        RowStats, // Changes right away, all rows above need Apply
        RowButtons,
        RowMax = RowButtons
    };

    enum Button
    {
        ButtonApply,
        ButtonSave,
        ButtonCancel,
        ButtonMax
    };

    enum Nav
    {
        NavLeft,
        NavRight,
        NavUp,
        NavDown,
        NavNext,
        NavPrev,
        NavAccept,
        NavBack,
    };

    struct Option
    {
        QString label;
        int a;
        int b;
    };

    struct Layout
    {
        QSize size;
        double u; // Pixels per unit of the design, which is 1280x720
        QRect art;
        QRect name;
        QRect subtitle;
        QRect back;
        QRect tiles[ItemMax];
        QRect volumeBar;
        QRect rows[RowMax];
        QRect previous[RowMax];
        QRect next[RowMax];
        QRect buttons[ButtonMax];
    };

    Action navigate(Nav nav);
    Action navigateTiles(Nav nav);
    Action navigateSettings(Nav nav);
    Action activateItem(int item);
    Action adjustItem(int item, int delta);
    Action activateButton(int button);
    Action adjustRow(int row, int delta);
    Action setVolume(int volume);
    void moveSelection(int delta);
    void setSelectedItem(int item);
    void openSettings();
    void closeSettings();
    void focusButtonRow();
    bool canSaveSettings() const;

    Action handleMouseEvent(const SDL_Event& event);
    QPoint windowToPanel(int x, int y) const;
    int volumeAt(int x) const;
    bool handleTunerEvent(const SDL_Event& event);
    bool isTunerVisible() const;
    int tunerLeft();

    // Elements that can be focused, for the highlight animation
    int focusedElement() const;
    static int rowElement(int row) { return ItemMax + row; }
    static int buttonElement(int button) { return ItemMax + RowMax + button; }
    enum { ElementMax = ItemMax + RowMax + ButtonMax };

    // Whether something other than the position of the panel changes
    bool needsUpload() const;

    void slideTo(double target);
    int visibleHeight() const;
    void startTicking();

    void computeLayout();
    void paint();
    void present();
    void paintBase();
    void paintTiles(QPainter& painter);
    void paintSettings(QPainter& painter);
    void drawIcon(QPainter& painter, const QString& name, const QRect& rect, const QColor& color, bool flipped = false);
    QString backKeyName() const;
    QString currentValue(int row) const;

    Overlay::OverlayManager& m_OverlayManager;
    SDL_Window* m_Window;
    bool m_Open;
    bool m_UsingGamepad;
    bool m_SwapFaceButtons;

    QString m_AppName;
    QString m_PcName;
    QString m_BoxArtPath;

    int m_SelectedItem;
    bool m_ForceQuitArmed;
    bool m_AdjustingVolume; // Left and right change the volume too
    int m_Volume;
    bool m_DraggingVolume;
    Uint32 m_LastMouseUp;
    QVector<StreamingPreferences::WindowMode> m_WindowModes;
    StreamingPreferences::WindowMode m_WindowMode;

    bool m_SettingsOpen;
    int m_SettingsRow;
    int m_SelectedButton;
    unsigned m_AppliedRows;
    StreamSettings m_SavedSettings;
    bool m_JustSaved;
    QVector<Option> m_Options[RowStats];
    int m_OptionIndex[RowStats];
    int m_InitialIndex[RowStats];

    // Left stick direction last used for navigation, per axis
    int m_StickDirection[2];

    // The position is in OverlayManager::slide(). This is set until its end was handled.
    bool m_Sliding;

    // Animation, all from 0 to 1
    double m_SettingsShown;
    double m_Highlight[ElementMax];
    bool m_Dirty;
    Uint32 m_LastTick;

    // Developer tool above the menu
    StreamTuner m_Tuner;

    Layout m_Layout;
    QImage m_Base;  // Background and header, which rarely change
    QString m_BaseKey;
    QImage m_Panel; // Complete panel, not premultiplied
    QHash<QString, QImage> m_IconCache;
};
