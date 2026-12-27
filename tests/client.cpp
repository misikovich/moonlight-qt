#include "streaming/streammenu.h"
#include "streaming/video/overlaymanager.h"

#include <QQuickItem>
#include <QQuickWindow>
#include <QtTest>

using Action = StreamMenu::Action;
using Prefs = StreamingPreferences;

class ClientTests : public QObject
{
    Q_OBJECT
public:
    explicit ClientTests(QQuickWindow* window) : ui(window) {}

private:
    QQuickWindow* ui;
    SDL_Window* window = nullptr;
    Overlay::OverlayManager overlays;
    StreamMenu menu{overlays};
    const StreamMenu::StreamSettings initial{1280, 720, 30, Prefs::VCC_FORCE_H264, Prefs::WM_WINDOWED};

    void open(bool swap = false)
    {
        menu.open(window, initial, initial, false, swap, 0, 95,
                  {Prefs::WM_WINDOWED, Prefs::WM_FULLSCREEN});
    }

    Action send(SDL_Event event)
    {
        Action action = Action::None;
        if (!menu.handleEvent(event, action))
            QTest::qFail("Menu did not consume input", __FILE__, __LINE__);
        return action;
    }

    Action key(SDL_Keycode code, bool repeat = false)
    {
        SDL_Event event{};
        event.type = SDL_KEYDOWN;
        event.key.keysym.sym = code;
        event.key.repeat = repeat;
        return send(event);
    }

    Action button(Uint8 code)
    {
        SDL_Event event{};
        event.type = SDL_CONTROLLERBUTTONDOWN;
        event.cbutton.button = code;
        return send(event);
    }

    bool settled()
    {
        menu.tick();
        return !menu.needsTick();
    }

    // Check for rendered foreground pixels without relying on platform font metrics.
    static bool hasContent(const QImage& image)
    {
        int light = 0, dark = 0;
        for (int y = 0; y < image.height(); y += 2) {
            for (int x = 0; x < image.width(); x += 2) {
                const auto pixel = image.pixel(x, y);
                if (qAlpha(pixel) > 128) {
                    light += qGray(pixel) > 180;
                    dark += qGray(pixel) < 100;
                }
            }
        }
        return light > 100 && dark > 100;
    }

    bool focused(const char* property)
    {
        bool found = false;
        for (auto item = ui->activeFocusItem(); item; item = item->parentItem()) {
            // StackView can transfer focus while it still ignores Escape.
            if (item->property("busy").toBool())
                return false;
            found |= item->property(property).isValid();
        }
        return found;
    }

private slots:
    void initTestCase()
    {
        QVERIFY(ui);
        QVERIFY2(SDL_InitSubSystem(SDL_INIT_VIDEO) == 0, SDL_GetError());
        window = SDL_CreateWindow("Test", 0, 0, 1280, 720, SDL_WINDOW_HIDDEN);
        QVERIFY2(window, SDL_GetError());
        menu.setApp("Test game", "Test PC", {});
    }

    void cleanup() { menu.hide(); }

    void cleanupTestCase()
    {
        SDL_DestroyWindow(window);
        SDL_QuitSubSystem(SDL_INIT_VIDEO);
    }

    void settingsNavigation()
    {
        QTRY_VERIFY(focused("reopenUuid"));
        QTRY_VERIFY(hasContent(ui->grabWindow()));
        const auto home = ui->grabWindow();
        QVERIFY(home.save("home.png"));
        QTest::keyClick(ui, Qt::Key_S);
        QTRY_VERIFY(focused("shownCategory"));
        const auto settings = ui->grabWindow();
        QVERIFY(settings.save("preferences.png"));
        QVERIFY(hasContent(settings));
        QVERIFY(settings != home);
        QTest::keyClick(ui, Qt::Key_Escape);
        QTRY_VERIFY(focused("reopenUuid"));
    }

    void panel()
    {
        open();
        QTRY_VERIFY(settled());
        const auto tiles = menu.getVisiblePanel();
        QCOMPARE(tiles.size(), QSize(1280, 380));
        QVERIFY(hasContent(tiles));
        QVERIFY(tiles.save("menu.png"));
        key(SDLK_RIGHT);
        key(SDLK_RETURN);
        QTRY_VERIFY(settled());
        const auto settings = menu.getVisiblePanel();
        QVERIFY(settings.save("settings.png"));
        QVERIFY(hasContent(settings));
        QVERIFY(settings != tiles);
        key(SDLK_ESCAPE);
        QTRY_VERIFY(settled());
        const auto back = menu.getVisiblePanel();
        key(SDLK_RETURN);
        QTRY_VERIFY(settled());
        QCOMPARE(menu.getVisiblePanel(), settings);
        QVERIFY(back != settings);
        menu.close();
        QTRY_VERIFY(settled());
        QVERIFY(menu.getVisiblePanel().isNull());
        QVERIFY(!overlays.isOverlayEnabled(Overlay::OverlayStreamMenu));
    }

    void cancelChanges()
    {
        open();
        key(SDLK_RIGHT);
        key(SDLK_RETURN);
        key(SDLK_DOWN);
        key(SDLK_RIGHT);
        QCOMPARE(menu.getChangedRows(), unsigned(StreamMenu::RowMaskFrameRate));
        QVERIFY(menu.getSelectedSettings().fps > initial.fps);
        key(SDLK_ESCAPE);
        QCOMPARE(menu.getSelectedSettings().fps, initial.fps);
        QVERIFY(!menu.hasSettingsChanges());
        QCOMPARE(key(SDLK_ESCAPE), Action::Close);
    }

    void applyAndSave()
    {
        open();
        key(SDLK_RIGHT);
        key(SDLK_RETURN);
        key(SDLK_DOWN);
        key(SDLK_DOWN);
        key(SDLK_RIGHT);
        QCOMPARE(menu.getSelectedSettings().videoCodecConfig, Prefs::VCC_FORCE_HEVC);
        key(SDLK_RETURN);
        QCOMPARE(key(SDLK_RETURN), Action::ApplySettings);
        key(SDLK_RIGHT);
        QCOMPARE(key(SDLK_RETURN), Action::SaveSettings);
        menu.setSavedSettings(menu.getSelectedSettings());
        QCOMPARE(key(SDLK_RETURN), Action::None);
    }

    void controller()
    {
        open(true);
        QCOMPARE(button(SDL_CONTROLLER_BUTTON_A), Action::Close);
        QCOMPARE(button(SDL_CONTROLLER_BUTTON_B), Action::QuitStream);
        button(SDL_CONTROLLER_BUTTON_DPAD_RIGHT);
        button(SDL_CONTROLLER_BUTTON_DPAD_RIGHT);
        QCOMPARE(button(SDL_CONTROLLER_BUTTON_DPAD_UP), Action::SetVolume);
        QCOMPARE(menu.getVolume(), 100);
        QCOMPARE(button(SDL_CONTROLLER_BUTTON_DPAD_UP), Action::None);
        QCOMPARE(button(SDL_CONTROLLER_BUTTON_DPAD_DOWN), Action::SetVolume);
        QCOMPARE(menu.getVolume(), 90);
    }

    void displayMode()
    {
        open();
        key(SDLK_LEFT);
        key(SDLK_LEFT);
        QCOMPARE(key(SDLK_DOWN), Action::SetWindowMode);
        QCOMPARE(menu.getWindowMode(), Prefs::WM_FULLSCREEN);
        QCOMPARE(key(SDLK_DOWN, true), Action::None);
        QCOMPARE(menu.getWindowMode(), Prefs::WM_FULLSCREEN);
    }

    void forceQuitConfirmation()
    {
        open();
        key(SDLK_LEFT);
        QCOMPARE(key(SDLK_RETURN), Action::None);
        QCOMPARE(key(SDLK_RETURN, true), Action::None);
        key(SDLK_RIGHT);
        key(SDLK_LEFT);
        QCOMPARE(key(SDLK_RETURN), Action::None);
        QCOMPARE(key(SDLK_RETURN), Action::ForceQuitApp);
    }
};

int runRegressionTests(QQuickWindow* window, const QStringList& arguments);

int runClientTests(QQuickWindow* window)
{
    const QStringList arguments{"client", "-o", "results.xml,junitxml", "-o", "-,txt"};
    if (qgetenv("MOONLIGHT_TEST_SUITE") == "regressions")
        return runRegressionTests(window, arguments);
    ClientTests tests(window);
    return QTest::qExec(&tests, arguments);
}

#include "client.moc"
