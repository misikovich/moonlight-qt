// Bugs that shipped before, or were only found by hand. Each check fails if its bug comes
// back; tests/eval puts them back one at a time to prove that. The profile has one saved PC.
#include "backend/computermanager.h"
#include "gui/backdropgradient.h"
#include "streaming/session.h"
#include "streaming/video/ffmpeg-renderers/pacer/pacer.h"

#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlExpression>
#include <QQuickItem>
#include <QQuickWindow>
#include <QSemaphore>
#include <QSettings>
#include <QTcpServer>
#include <QThreadPool>
#include <QtTest>

using Prefs = StreamingPreferences;

#ifdef Q_OS_DARWIN
// macspaces.mm
void hideUntilFirstFrame(SDL_Window* window);
void showFirstFrame();

// macos.mm
double nativeOpacity(SDL_Window* window);
void sendFullScreenNotification(SDL_Window* window, bool entered);
#endif

// Explicit instantiation may name private members, so upstream headers stay unchanged
template <typename Tag, typename Tag::Type Member>
struct Access
{
    friend typename Tag::Type get(Tag) { return Member; }
};

struct ActiveSession
{
    using Type = Session**;
    friend Type get(ActiveSession);
};
template struct Access<ActiveSession, &Session::s_ActiveSession>;

struct KnownHosts
{
    using Type = QMap<QString, QSharedPointer<NvComputer>> ComputerManager::*;
    friend Type get(KnownHosts);
};
template struct Access<KnownHosts, &ComputerManager::m_KnownHosts>;

struct HostsLock
{
    using Type = QReadWriteLock ComputerManager::*;
    friend Type get(HostsLock);
};
template struct Access<HostsLock, &ComputerManager::m_Lock>;

// Notes what is drawn instead of drawing it. Slides and redraws like Vulkan and Metal.
class FakeRenderer : public IFFmpegRenderer
{
public:
    FakeRenderer() : IFFmpegRenderer(RendererType::Unknown) {}

    bool initialize(PDECODER_PARAMETERS) override { return true; }
    bool prepareDecoderContext(AVCodecContext*, AVDictionary**) override { return true; }
    bool isFrameRedrawSupported() override { return true; }
    bool supportsOverlaySlide() override { return true; }
    void notifyOverlayUpdated(Overlay::OverlayType) override { uploads++; }

    void renderFrame(AVFrame* frame) override
    {
        {
            QMutexLocker locker(&lock);
            frames.append(frame->pts);
        }
        started.release();
        if (blocking)
            finish.acquire();
    }

    QList<qint64> drawn()
    {
        QMutexLocker locker(&lock);
        return frames;
    }

    std::atomic<int> uploads{0};
    std::atomic<bool> blocking{false};
    QSemaphore started, finish;

private:
    QMutex lock;
    QList<qint64> frames;
};

class RegressionTests : public QObject
{
    Q_OBJECT
public:
    explicit RegressionTests(QQuickWindow* window) : ui(window) {}

private:
    QQuickWindow* ui;
    SDL_Window* window = nullptr;
    QString cover;

    // --- User interface ---

    QObject* byId(const char* id) { return qmlContext(ui)->objectForName(id); }

    QQuickItem* page() { return byId("stackView")->property("currentItem").value<QQuickItem*>(); }

    // Whether the current page has this property, which tells the pages apart
    bool onPage(const char* property)
    {
        return page() && page()->property(property).isValid() && !byId("stackView")->property("busy").toBool();
    }

    static void collect(QQuickItem* item, const std::function<bool(QQuickItem*)>& wanted, QList<QQuickItem*>& found)
    {
        if (wanted(item))
            found.append(item);
        for (QQuickItem* child : item->childItems())
            collect(child, wanted, found);
    }

    static QList<QQuickItem*> withProperty(QQuickItem* root, const char* property)
    {
        QList<QQuickItem*> found;
        collect(root, [=](QQuickItem* item) { return item->property(property).isValid(); }, found);
        return found;
    }

    static QList<QQuickItem*> ofType(QQuickItem* root, const char* type)
    {
        QList<QQuickItem*> found;
        collect(root, [=](QQuickItem* item) { return item->inherits(type); }, found);
        return found;
    }

    // Items keep their place when only the transform moves them, so compare what is drawn
    static bool inPlace(QQuickItem* item, QQuickItem* slot)
    {
        const QRectF drawn = item->mapRectToItem(slot, item->boundingRect());
        const QRectF wanted = slot->boundingRect();
        return qAbs(drawn.x() - wanted.x()) < 1 && qAbs(drawn.y() - wanted.y()) < 1 &&
               qAbs(drawn.width() - wanted.width()) < 1 && item->isVisible();
    }

    void resize(int width, int height)
    {
        ui->resize(width, height);
        QTRY_COMPARE(ui->contentItem()->size().toSize(), QSize(width, height));
    }

    bool openShelf()
    {
        if (!QTest::qWaitFor([this] { return onPage("reopenUuid"); }))
            return false;
        page()->setProperty("selectedIndex", 0);
        QTest::keyClick(ui, Qt::Key_Return);
        return QTest::qWaitFor([this] { return onPage("computerUuid"); });
    }

    // Everything that is visible, and where it is drawn
    QHash<QQuickItem*, QRectF> places()
    {
        QHash<QQuickItem*, QRectF> found;
        QList<QQuickItem*> items;
        collect(ui->contentItem(), [](QQuickItem* item) { return item->isVisible() && item->opacity() > 0; }, items);
        for (QQuickItem* item : items) {
            // The icon of a PC that is searched for pulses all the time
            if (!QByteArray(item->metaObject()->className()).startsWith("Icon_"))
                found.insert(item, item->mapRectToItem(ui->contentItem(), item->boundingRect()));
        }
        return found;
    }

    // Waits for all animations of places and sizes to end
    bool comesToRest()
    {
        auto before = places();
        return QTest::qWaitFor([&] {
            QTest::qWait(100);
            const auto now = places();
            const bool same = now == before;
            before = now;
            return same;
        });
    }

    // Opens the last row with options on the current page of the settings
    QQuickItem* openRow()
    {
        QQuickItem* last = nullptr;
        for (QQuickItem* row : withProperty(page(), "valueText")) {
            if (row->isVisible() && row->isEnabled() && !row->property("grid").toBool())
                last = row;
        }
        if (last) {
            last->forceActiveFocus();
            last->setProperty("open", true);
        }
        return last;
    }

    void goHome()
    {
        QMetaObject::invokeMethod(byId("pcPanel"), "close");
        QQmlExpression pop(qmlContext(ui), ui, "stackView.pop(null, 0)");
        pop.evaluate();
        QTRY_VERIFY(onPage("reopenUuid"));
        QTRY_VERIFY(!byId("pcPanel")->property("visible").toBool());
        // It stays on its last page, which could hide mistakes in how the next test opens it
        byId("pcPanel")->setProperty("page", "list");
    }

    void evaluate(const QString& code)
    {
        QQmlExpression expression(qmlContext(ui), ui, code);
        expression.evaluate();
        QVERIFY2(!expression.hasError(), qPrintable(expression.error().toString()));
    }

    // --- Quick Menu ---

    static StreamMenu::StreamSettings streamSettings()
    {
        return {1280, 720, 30, Prefs::VCC_FORCE_H264, Prefs::WM_WINDOWED};
    }

    void openMenu(StreamMenu& menu)
    {
        menu.setApp("Test game", "Test PC", {});
        menu.open(window, streamSettings(), streamSettings(), false, false, 0, 50, {Prefs::WM_WINDOWED, Prefs::WM_FULLSCREEN});
        QTRY_VERIFY(settled(menu));
    }

    static bool settled(StreamMenu& menu)
    {
        menu.tick();
        return !menu.needsTick();
    }

    static void press(StreamMenu& menu, SDL_Keycode code)
    {
        SDL_Event event{};
        event.type = SDL_KEYDOWN;
        event.key.keysym.sym = code;
        StreamMenu::Action action;
        menu.handleEvent(event, action);
    }

    static void click(StreamMenu& menu, QPoint pos, Uint32 downAt, Uint32 upAt)
    {
        StreamMenu::Action action;
        SDL_Event event{};
        event.button.button = SDL_BUTTON_LEFT;
        event.button.x = pos.x();
        event.button.y = pos.y();
        event.type = SDL_MOUSEBUTTONDOWN;
        event.button.timestamp = downAt;
        menu.handleEvent(event, action);
        event.type = SDL_MOUSEBUTTONUP;
        event.button.timestamp = upAt;
        menu.handleEvent(event, action);
    }

    // --- Video ---

    static AVFrame* videoFrame(int number)
    {
        AVFrame* frame = av_frame_alloc();
        frame->pts = number;
        frame->pkt_dts = LiGetMicroseconds();
        return frame;
    }

    // Pacer finds the overlays through the session, which only a stream sets otherwise
    struct SessionScope
    {
        NvApp app;
        Session session{QSharedPointer<NvComputer>::create(), app};
        SessionScope() { *get(ActiveSession()) = &session; }
        ~SessionScope() { *get(ActiveSession()) = nullptr; }
    };

private slots:
    void initTestCase()
    {
        // Everything below may change settings, so never go on with the real ones
        const QString settings = QFileInfo(QSettings().fileName()).canonicalFilePath();
        QVERIFY2(settings.startsWith(QFileInfo(QDir::currentPath()).canonicalFilePath() + '/'), qPrintable(settings));

        // Software rendering waits for this pool, and requests to a silent PC fill it up on
        // machines with few cores. The GPU renderer that people use doesn't need it.
        QThreadPool::globalInstance()->setMaxThreadCount(16);

        QVERIFY(ui);
        QVERIFY2(SDL_InitSubSystem(SDL_INIT_VIDEO) == 0, SDL_GetError());
        window = SDL_CreateWindow("Test", 0, 0, 1280, 720, SDL_WINDOW_HIDDEN);
        QVERIFY2(window, SDL_GetError());

        QImage art(64, 64, QImage::Format_RGB32);
        art.fill(QColor(220, 40, 40));
        cover = QUrl::fromLocalFile(QDir::current().absoluteFilePath("cover.png")).toString();
        QVERIFY(art.save("cover.png"));
        QVERIFY(QDir().mkpath("boxart/ca-saved-pc"));
        for (int id = 1; id <= 3; id++)
            QVERIFY(art.save(QString("boxart/ca-saved-pc/%1.png").arg(id)));

        // Without a desktop, such as on Linux in CI, the window is fullscreen
        ui->showNormal();
        resize(1280, 720);

        // Only a normal start reads the saved PCs, but that would also search the network
        QTRY_VERIFY(onPage("reopenUuid"));
        QVERIFY(QMetaObject::invokeMethod(byId("pcRegistry"), "initialize"));
    }

    void cleanup()
    {
        goHome();
        resize(1280, 720);
    }

    void cleanupTestCase()
    {
        SDL_DestroyWindow(window);
        SDL_QuitSubSystem(SDL_INIT_VIDEO);
    }

    // A merge from upstream stopped storing certificates of PCs with a CA-trusted identity,
    // and paired PCs looked new until they answered
    void savedPcIsKnown()
    {
        QCOMPARE(byId("pcRegistry")->property("knownCount").toInt(), 1);
        QVERIFY(openShelf());
        QTRY_COMPARE(withProperty(page(), "appId").size(), 3);
    }

    // The new page was drawn for two frames before it started to fade in
    void pagesFadeInFromNothing()
    {
        QList<qreal> shown;
        QQuickItem* home = page();
        QObject watch; // Disconnects when the test ends, however it ends
        connect(ui, &QQuickWindow::afterAnimating, &watch, [&] {
            if (page() && page() != home)
                shown.append(page()->opacity());
        });

        // Look before any time passes. Whether a frame is drawn before the transition starts
        // depends on the renderer, and on a slow machine the first one can be the last.
        QKeyEvent key(QEvent::KeyPress, Qt::Key_S, Qt::NoModifier, "s");
        QCoreApplication::sendEvent(ui, &key);
        QVERIFY(page() != home);
        QCOMPARE(page()->opacity(), 0.0);
        QTRY_VERIFY(onPage("shownCategory"));
        QTRY_COMPARE(page()->opacity(), 1.0);

        for (int i = 1; i < shown.size(); i++) {
            // The Bezier curves are off by less than a millionth, which nobody sees
            QVERIFY2(shown[i] > shown[i - 1] - 0.01, qPrintable(QString("Frame %1 of %2: %3 -> %4").arg(i).arg(shown.size())
                                                                .arg(shown[i - 1]).arg(shown[i])));
        }
    }

    // A game started right after the selection changed left its cover behind the progress
    void connectingPageHasNoCover_data()
    {
        QTest::addColumn<bool>("settled");
        QTest::newRow("while the colors change") << false;
        QTest::newRow("after a pause") << true;
    }

    void connectingPageHasNoCover()
    {
        QFETCH(bool, settled);
        auto backdrop = ui->findChild<BackdropGradient*>();
        QVERIFY(backdrop);
        QVERIFY(openShelf());
        const auto art = [=] { return backdrop->property("art").toString(); };
        QTRY_VERIFY(!art().isEmpty());
        QTRY_VERIFY(backdrop->opacity() > 0.05);
        if (settled) {
            for (int i = 0; i < 200; i++)
                backdrop->advance(50);
            QCOMPARE(backdrop->opacity(), 1.0);
        }

        // Without a session, the page stops before it connects
        QTest::ignoreMessage(QtWarningMsg, QRegularExpression(".*StreamSegue.qml.*null.*"));
        evaluate(QString("stackView.push('qrc:/gui/StreamSegue.qml',"
                         "{opacity: 0, appName: 'Test game', art: '%1', session: null})").arg(cover));
        QTRY_VERIFY(page()->property("stageText").isValid());

        // The shelf below still gets updates, such as covers that finish loading
        evaluate("stackView.get(1).updateBackdrop()");
        QTRY_VERIFY(onPage("stageText"));
        evaluate("stackView.get(1).updateBackdrop()");
        QCOMPARE(art(), QString());
        QTRY_COMPARE(backdrop->opacity(), 0.0);
    }

    // The stages of a quick connection flashed by before anyone could read them
    void statusTextSkipsShortStages()
    {
        // Without a session, the page stops before it connects
        QTest::ignoreMessage(QtWarningMsg, QRegularExpression(".*StreamSegue.qml.*null.*"));
        evaluate("stackView.push('qrc:/gui/StreamSegue.qml', {opacity: 0, appName: 'Test game', session: null})");
        QTRY_VERIFY(onPage("stageText"));
        const auto views = withProperty(page(), "glow");
        QCOMPARE(views.size(), 1);
        const auto shown = [&] {
            for (QQuickItem* item : withProperty(views.first(), "text")) {
                const QString text = item->property("text").toString();
                if (item != views.first() && text != "Test game" && !text.isEmpty() && item->opacity() > 0.01)
                    return text;
            }
            return QString();
        };
        const auto setStage = [this](const QString& text) { page()->setProperty("stageText", text); };

        QElapsedTimer timer;
        timer.start();
        views.first()->setProperty("running", true);
        for (int i = 1; timer.elapsed() < 1500; i++) {
            setStage(QString("Stage %1").arg(i));
            QTest::qWait(100);
            // A machine that stopped for a moment may be past the wait
            if (timer.elapsed() < 1900)
                QCOMPARE(shown(), QString());
        }
        setStage("Slow stage");
        QTRY_COMPARE(shown(), QString("Slow stage"));
        QVERIFY(timer.elapsed() > 1900);

        // Only a stage that lasts replaces it
        for (int i = 1; i <= 5; i++) {
            timer.restart();
            setStage(QString("Short stage %1").arg(i));
            QTest::qWait(100);
            if (timer.elapsed() < 900)
                QCOMPARE(shown(), QString("Slow stage"));
        }
        setStage("Last stage");
        QTRY_COMPARE(shown(), QString("Last stage"));

        // There is no loading bar while quitting, so the text can't wait
        timer.restart();
        setStage("Quitting");
        page()->setProperty("leaving", true);
        QTRY_COMPARE(shown(), QString("Quitting"));
        QVERIFY2(timer.elapsed() < 900, "Waited to say that it quits");
    }

    // Changing the selection quickly restarted the fade, so the background popped
    void backdropKeepsGoing()
    {
        // With only two covers, a jump back to the first one would look like no change
        QStringList covers{cover};
        for (const QColor& color : {QColor(40, 60, 220), QColor(40, 200, 60)}) {
            QImage art(64, 64, QImage::Format_RGB32);
            art.fill(color);
            const QString name = QString("cover%1.png").arg(covers.size());
            QVERIFY(art.save(name));
            covers.append(QUrl::fromLocalFile(QDir::current().absoluteFilePath(name)).toString());
        }

        BackdropGradient backdrop(ui->contentItem());
        backdrop.setSize(ui->contentItem()->size());
        backdrop.setArt(cover);
        for (int i = 0; i < 400 && backdrop.opacity() < 1; i++) {
            QTest::qWait(1);
            backdrop.advance(50);
        }
        QCOMPARE(backdrop.opacity(), 1.0);

        // So slow that the colors can't get anywhere, even if this machine is busy
        backdrop.setProperty("followTime", 60000);
        const QColor start = ui->grabWindow().pixelColor(100, 10);
        QVERIFY(start.red() > start.blue() + 50);
        for (int i = 0; i < 20; i++) {
            backdrop.setArt(covers[(i + 1) % 3]);
            QTest::qWait(10);
            backdrop.advance(1); // The animation may not have had a frame yet
            QCOMPARE(backdrop.opacity(), 1.0);
            const QColor now = ui->grabWindow().pixelColor(100, 10);
            QVERIFY2(qAbs(now.red() - start.red()) < 30 && qAbs(now.blue() - start.blue()) < 30, "The colors jumped");
        }
    }

    // Resizing the window moved the tiles away from their ring and name
    void tilesStayInPlaceWhenResized()
    {
        const auto allInPlace = [this] {
            const auto apps = withProperty(page(), "appId");
            return std::all_of(apps.cbegin(), apps.cend(), [](QQuickItem* app) {
                const auto covers = ofType(app, "QQuickImage");
                return covers.size() == 1 && inPlace(covers.first(), app);
            });
        };
        QVERIFY(openShelf());
        QTRY_COMPARE(withProperty(page(), "appId").size(), 3);
        QTRY_VERIFY(allInPlace());
        const qreal width = withProperty(page(), "appId").first()->width();
        resize(1920, 1080);
        QTest::qWait(200);
        QVERIFY2(allInPlace(), "Moved by the new size");
        QVERIFY2(qAbs(withProperty(page(), "appId").first()->width() - 1.5 * width) < 2, "Kept the old size");
    }

    // The cards on the start screen had the same mistake
    void cardsStayInPlaceWhenResized()
    {
        const auto allInPlace = [this] {
            const auto cards = withProperty(page(), "asleep");
            return std::all_of(cards.cbegin(), cards.cend(), [](QQuickItem* card) {
                const QRectF drawn = card->mapRectToItem(card->parentItem(), card->boundingRect());
                return QLineF(drawn.topLeft(), card->position()).length() < 1 && qAbs(drawn.width() - card->width()) < 1;
            });
        };
        QTRY_COMPARE(withProperty(page(), "asleep").size(), 2);
        QTRY_VERIFY2(allInPlace(), "Moved by an earlier size");
        const qreal width = withProperty(page(), "asleep").first()->width();
        resize(1920, 1080);
        QTest::qWait(200);
        QVERIFY2(allInPlace(), "Moved by the new size");
        QVERIFY2(qAbs(withProperty(page(), "asleep").first()->width() - 1.5 * width) < 2, "Kept the old size");
    }

    // Animations of places and sizes in pixels also ran when the window was resized, so parts of
    // the page trailed behind the rest. The first frame with a new size has to be right already.
    void nothingTrailsWhenResized_data()
    {
        QTest::addColumn<QString>("where");
        for (const char* where : {"home", "shelf", "settings", "panel", "add"})
            QTest::newRow(where) << where;
    }

    void nothingTrailsWhenResized()
    {
        QFETCH(QString, where);
        if (where == "home") {
            page()->setProperty("selectedIndex", 1);
        }
        else if (where == "shelf") {
            QVERIFY(openShelf());
            QTRY_COMPARE(withProperty(page(), "appId").size(), 3);
            QTest::keyClick(ui, Qt::Key_Right);
            QTest::qWait(400); // The ring only moves with the tiles after a while
        }
        else if (where == "settings") {
            QTest::keyClick(ui, Qt::Key_S);
            QTRY_VERIFY(onPage("shownCategory"));
            evaluate("stackView.currentItem.selectCategory(1)");
            QTRY_COMPARE(page()->property("shownCategory").toInt(), 1);
            QQuickItem* row = openRow();
            QVERIFY(row);
            row->setProperty("cursor", 1);
        }
        else {
            QVERIFY(QMetaObject::invokeMethod(byId("pcPanel"), where == "add" ? "openAdd" : "open"));
        }

        for (const QSize& size : {QSize(1710, 1007), QSize(1280, 720)}) {
            QVERIFY(comesToRest());
            resize(size.width(), size.height());
            ui->grabWindow(); // Draws a frame
            const auto first = places();
            QVERIFY(comesToRest());
            const auto last = places();
            QStringList moved;
            for (auto it = first.cbegin(); it != first.cend(); ++it) {
                const QRectF a = it.value(), b = last.value(it.key(), a);
                if (qMax(qMax(qAbs(a.left() - b.left()), qAbs(a.right() - b.right())),
                         qMax(qAbs(a.top() - b.top()), qAbs(a.bottom() - b.bottom()))) > 1.5)
                    moved.append(it.key()->metaObject()->className());
            }
            QVERIFY2(moved.isEmpty(), qPrintable("Trailed behind: " + moved.join(", ")));
        }
    }

    // Settings that were scrolled down ended up higher after the window was resized
    void settingsKeepTheirPlaceWhenResized()
    {
        QTest::keyClick(ui, Qt::Key_S);
        QTRY_VERIFY(onPage("shownCategory"));
        const auto lists = ofType(page(), "QQuickFlickable");
        QVERIFY(!lists.isEmpty());
        QQuickItem* list = lists.first();
        const auto limit = [=] { return list->property("contentHeight").toReal() - list->height(); };
        QTRY_VERIFY(limit() > 100);
        const qreal place = qRound(limit());
        list->setProperty("contentY", place);
        for (const QSize& size : {QSize(1710, 1007), QSize(1280, 720)}) {
            resize(size.width(), size.height());
            QVERIFY(comesToRest());
            const qreal scale = qMin(size.width() / 1280.0, size.height() / 720.0);
            const qreal wanted = qMin(place * scale, limit()), is = list->property("contentY").toReal();
            QVERIFY2(qAbs(is - wanted) < 2, qPrintable(QString("Lost its place: %1 instead of %2").arg(is).arg(wanted)));
        }
    }

    // What the user changes still has to move there, instead of being there at once
    void changesAreAnimated()
    {
        const auto animated = [](QObject* item, const char* property, const std::function<void()>& change) {
            const qreal before = item->property(property).toReal();
            change();
            const qreal first = item->property(property).toReal();
            return qAbs(first - before) < 1 &&
                   QTest::qWaitFor([=] { return qAbs(item->property(property).toReal() - before) > 2; });
        };

        page()->setProperty("selectedIndex", 0);
        QVERIFY(comesToRest());
        QQuickItem* ring = nullptr;
        for (QQuickItem* item : withProperty(page(), "position")) {
            if (!item->property("order").isValid())
                ring = item;
        }
        QVERIFY(ring);
        QVERIFY2(animated(ring, "x", [=] { page()->setProperty("selectedIndex", 1); }), "Ring");

        QTest::keyClick(ui, Qt::Key_S);
        QTRY_VERIFY(onPage("shownCategory"));
        const auto marks = withProperty(page(), "position");
        QVERIFY(!marks.isEmpty());
        QVERIFY2(animated(marks.first(), "y", [=] { evaluate("stackView.currentItem.selectCategory(1)"); }), "Category");
        QTRY_COMPARE(page()->property("shownCategory").toInt(), 1);
        QVERIFY(comesToRest());

        QQuickItem* row = nullptr;
        for (QQuickItem* item : withProperty(page(), "valueText")) {
            if (item->isVisible() && item->isEnabled())
                row = item;
        }
        QVERIFY(row);
        QVERIFY2(animated(row, "height", [=] { openRow(); }), "Row");
        row->setProperty("cursor", 0);
        QVERIFY(comesToRest());
        const auto thumbs = withProperty(row, "nextCell");
        QVERIFY(!thumbs.isEmpty());
        QVERIFY2(animated(thumbs.first(), "x", [=] { row->setProperty("cursor", 2); }), "Option");

        const auto knobs = withProperty(page(), "stretch");
        QVERIFY(!knobs.isEmpty());
        QQuickItem* toggle = knobs.first()->parentItem();
        QVERIFY2(animated(knobs.first(), "x", [=] { toggle->setProperty("checked", !toggle->property("checked").toBool()); }), "Switch");

        goHome();
        QObject* panel = byId("pcPanel");
        QVERIFY(QMetaObject::invokeMethod(panel, "open"));
        QTRY_VERIFY(panel->property("opened").toBool());
        QVERIFY2(animated(panel, "width", [=] { QMetaObject::invokeMethod(panel, "openAdd"); }), "PC menu");
    }

    // A new display mode did nothing until a restart. Now it waits until the choice is made.
    void displayModeWaitsForTheLastChoice()
    {
        const auto pick = [this](const char* mode) {
            evaluate(QString("StreamingPreferences.uiDisplayMode = StreamingPreferences.%1").arg(mode));
        };
        QCOMPARE(ui->visibility(), QWindow::Windowed);

        // Without a desktop, such as on Linux in CI, every mode is fullscreen
        QElapsedTimer sinceChoice;
        QList<qint64> changes;
        QObject watch;
        connect(ui, &QWindow::visibilityChanged, &watch, [&] { changes.append(sinceChoice.elapsed()); });
        sinceChoice.start();
        pick("UI_MAXIMIZED");
        QTest::qWait(300);
        sinceChoice.start();
        pick("UI_FULLSCREEN");
        const bool applied = QTest::qWaitFor([&] { return ui->visibility() == QWindow::FullScreen; }, 5000);

        // The other tests need a window, also if this one fails
        disconnect(ui, nullptr, &watch, nullptr);
        ui->showNormal();

        QVERIFY2(applied, "Not applied");
        // Qt lets timers fire up to 5% early
        QVERIFY2(changes.first() >= 900, qPrintable(QString("Applied after %1 ms").arg(changes.first())));
        QCOMPARE(changes.size(), 1);
    }

    // Two resolutions looked the same because their labels were cut off
    void optionsAreReadable()
    {
        QTest::keyClick(ui, Qt::Key_S);
        QTRY_VERIFY(onPage("shownCategory"));

        // The display of a MacBook, with and without its notch
        evaluate("stackView.currentItem.displaySizes = [{width: 3024, height: 1964, safe: false},"
                 "{width: 3024, height: 1890, safe: true}]");
        int checked = 0;
        for (QQuickItem* row : withProperty(page(), "valueText")) {
            if (!row->isVisible())
                continue;
            row->setProperty("open", true);
            for (QQuickItem* control : withProperty(row, "cells")) {
                const auto labels = ofType(control, "QQuickText");
                QStringList texts;
                for (QQuickItem* label : labels) {
                    const QString text = label->property("text").toString();
                    QTRY_VERIFY2(!label->property("truncated").toBool(), qPrintable("Cut off: " + text));
                    QVERIFY2(!texts.contains(text), qPrintable("Twice: " + text));
                    texts.append(text);
                    checked++;
                }
            }
            row->setProperty("open", false);
        }
        QVERIFY2(checked > 5, qPrintable(QString::number(checked)));
    }

    // Menus kept the paddings and switches of a small window at 4K
    void menusScaleWithTheWindow()
    {
        // Left padding, height and drawn width of the switch of the first item with one
        const auto measure = [this]() -> QVector<qreal> {
            QMetaObject::invokeMethod(page(), "options");
            QVector<qreal> sizes;
            const auto found = [&] {
                for (QQuickItem* item : withProperty(ui->contentItem(), "indicator")) {
                    auto indicator = item->property("indicator").value<QQuickItem*>();
                    if (item->property("checkable").toBool() && item->isVisible() && indicator && indicator->isVisible()) {
                        sizes = {item->property("leftPadding").toReal(), item->height(),
                                 indicator->mapRectToItem(ui->contentItem(), indicator->boundingRect()).width()};
                        return true;
                    }
                }
                return false;
            };
            (void)QTest::qWaitFor(found, 2000);
            QTest::keyClick(ui, Qt::Key_Escape);
            QTest::qWait(300);
            return sizes;
        };

        QVERIFY(openShelf());
        const auto small = measure();
        QCOMPARE(small.size(), 3);
        resize(3840, 2160);
        const auto large = measure();
        QCOMPARE(large.size(), 3);
        for (int i = 0; i < small.size(); i++)
            QVERIFY2(qAbs(large[i] / small[i] - 3) < 0.15, qPrintable(QString("%1: %2 -> %3").arg(i).arg(small[i]).arg(large[i])));
    }

    // Typing did nothing, because the page still counted as invisible when it asked for the focus
    void addressCanBeTypedRightAway()
    {
        QVERIFY(QMetaObject::invokeMethod(byId("pcPanel"), "openAdd"));
        for (char c : QByteArray("test"))
            QTest::keyClick(ui, c);
        QVERIFY(ui->activeFocusItem());
        QCOMPARE(ui->activeFocusItem()->property("text").toString(), QString("test"));
    }

    // A PC that was just added was refused as "already in your list". Then the error of a
    // failed pairing stayed half faded.
    void addedPcContinuesToPairing()
    {
        // Accepts connections but never answers, so only the test decides what happens
        QTcpServer host;
        QVERIFY(host.listen(QHostAddress::LocalHost));
        const auto type = qmlTypeId("ComputerManager", 1, 0, "ComputerManager");
        auto manager = qmlEngine(ui)->singletonInstance<ComputerManager*>(type);
        QVERIFY(manager);

        QObject* panel = byId("pcPanel");
        QVERIFY(QMetaObject::invokeMethod(panel, "openAdd"));
        const QString address = QString("127.0.0.1:%1").arg(host.serverPort());
        for (char c : address.toLatin1())
            QTest::keyClick(ui, c);
        QTest::keyClick(ui, Qt::Key_Return);
        QTRY_VERIFY(panel->property("connecting").toBool());

        auto pc = QSharedPointer<NvComputer>::create();
        pc->name = "New PC";
        pc->uuid = "new-pc";
        pc->state = NvComputer::CS_ONLINE;
        pc->pairState = NvComputer::PS_NOT_PAIRED;
        pc->isSupportedServerVersion = true;
        pc->activeAddress = pc->manualAddress = NvAddress("127.0.0.1", host.serverPort());

        // The list may hear about the PC a while after the panel does
        emit manager->computerAddCompleted(true, false);
        QTest::qWait(700);
        {
            QWriteLocker locker(&(manager->*get(HostsLock())));
            (manager->*get(KnownHosts()))[pc->uuid] = pc;
        }
        emit manager->computerStateChanged(pc);
        QTRY_COMPARE(panel->property("page").toString(), QString("pin"));
        QCOMPARE(panel->property("addressError").toString(), QString());

        // Fail while the status is fading in and out
        QQuickItem* status = nullptr;
        const auto findStatus = [&](const QString& text) {
            for (QQuickItem* label : ofType(ui->contentItem(), "QQuickText")) {
                if (label->property("text").toString() == text)
                    status = label;
            }
            return status != nullptr;
        };
        QTRY_VERIFY(findStatus("Waiting for New PC"));
        QTRY_VERIFY(status->opacity() < 0.8);
        emit manager->pairingCompleted(pc, "Test error");
        QTRY_COMPARE(status->property("text").toString(), QString("Test error"));
        QTRY_COMPARE_WITH_TIMEOUT(status->opacity(), 1.0, 1000);
    }

    // The highlight covered most of its way in the first step after a pause
    void highlightStartsSlowlyAfterPause()
    {
        Overlay::OverlayManager overlays;
        StreamMenu menu(overlays);
        openMenu(menu);
        const auto distance = [](const QImage& a, const QImage& b) {
            qint64 sum = 0;
            for (int y = 0; y < a.height(); y += 4)
                for (int x = 0; x < a.width(); x += 4)
                    sum += qAbs(qGray(a.pixel(x, y)) - qGray(b.pixel(x, y)));
            return sum;
        };

        const QImage before = menu.getVisiblePanel();
        QTest::qWait(120);
        press(menu, SDLK_RIGHT);
        QVERIFY(menu.needsTick());

        // A late first step has to be as small as one that is on time. Waiting makes it late
        // on any machine. This is not a QTRY, because that would take more than one step.
        QTest::qSleep(70);
        menu.tick();
        const QImage first = menu.getVisiblePanel();
        QVERIFY(first != before);
        QTRY_VERIFY(settled(menu));
        const qint64 total = distance(before, menu.getVisiblePanel());
        QVERIFY(total > 0);
        const double covered = double(distance(before, first)) / total;
        QVERIFY2(covered < 0.45, qPrintable(QString::number(covered)));
    }

    // X11 reported short clicks twice, so values jumped two steps
    void shortClickCountsOnce()
    {
        Overlay::OverlayManager overlays;
        StreamMenu menu(overlays);
        openMenu(menu);
        press(menu, SDLK_RIGHT);
        press(menu, SDLK_RETURN);
        QTRY_VERIFY(settled(menu));

        const QPoint frameRate(300, 720 - 380 + 250);
        click(menu, frameRate, 1000, 1002);
        QCOMPARE(menu.getSelectedSettings().fps, 60);
        click(menu, frameRate, 1004, 1006);
        QCOMPARE(menu.getSelectedSettings().fps, 60);

        // Also after the button was held for as long as people do
        click(menu, frameRate, 1200, 1280);
        QCOMPARE(menu.getSelectedSettings().fps, 90);
        click(menu, frameRate, 1282, 1284);
        QCOMPARE(menu.getSelectedSettings().fps, 90);
    }

    // Each step of the slide uploaded a new 8 MB picture, which made it stutter
    void slideUploadsOnce()
    {
        Overlay::OverlayManager overlays;
        FakeRenderer renderer;
        std::atomic<int> redraws{0};
        overlays.setOverlayRenderer(&renderer, [&] { redraws++; });
        StreamMenu menu(overlays);
        openMenu(menu);
        QVERIFY2(renderer.uploads <= 3, qPrintable(QString::number(renderer.uploads)));
        QVERIFY2(redraws > 5, qPrintable(QString::number(redraws)));

        renderer.uploads = 0;
        menu.close();
        QTRY_VERIFY(settled(menu));
        QVERIFY2(renderer.uploads <= 2, qPrintable(QString::number(renderer.uploads)));
        overlays.setOverlayRenderer(nullptr);
    }

    // Sunshine sends few frames of a still desktop, and the menu only moved with them
    void menuMovesWithoutNewFrames()
    {
        SessionScope scope;
        VIDEO_STATS stats{};
        FakeRenderer renderer;
        Pacer pacer(&renderer, &stats);
        QVERIFY(pacer.initialize(window, 60, false));
        pacer.submitFrame(videoFrame(1));
        QTRY_COMPARE(renderer.drawn(), QList<qint64>{1});

        auto& overlays = scope.session.getOverlayManager();
        const auto redraws = [&] { return renderer.drawn().count(1) - 1; };
        overlays.setOverlayState(Overlay::OverlayStreamMenu, true);

        // It moved
        QTest::qWait(50);
        auto before = redraws();
        overlays.redrawOverlay(Overlay::OverlayStreamMenu);
        QTRY_VERIFY(redraws() > before);

        // It looks different, without moving
        QTest::qWait(50);
        before = redraws();
        overlays.updateOverlaySurface(Overlay::OverlayStreamMenu,
                                      SDL_CreateRGBSurfaceWithFormat(0, 4, 4, 32, SDL_PIXELFORMAT_ARGB8888));
        QTRY_VERIFY(redraws() > before);
        QCOMPARE(int(stats.renderedFrames), 1);
    }

#ifndef Q_OS_DARWIN
    // Other platforms turn V-sync off instead
    void fastStreamShowsLatestFrame() {}

    // They cover the display before the window is shown instead
    void noTitleBarBeforeFullscreenStream() {}
#else
    // A stream faster than the display showed old frames, or none, after a wait for V-sync
    void fastStreamShowsLatestFrame()
    {
        SessionScope scope;
        VIDEO_STATS stats{};
        FakeRenderer renderer;
        Pacer pacer(&renderer, &stats);
        QVERIFY(pacer.initialize(window, 480, false));
        renderer.blocking = true;
        pacer.submitFrame(videoFrame(1));
        QVERIFY(renderer.started.tryAcquire(1, 5000));
        for (int number = 2; number <= 4; number++)
            pacer.submitFrame(videoFrame(number));
        renderer.blocking = false;
        renderer.finish.release();
        QTRY_COMPARE(renderer.drawn(), (QList<qint64>{1, 4}));
        QCOMPARE(int(stats.refreshRateDroppedFrames), 2);
    }

    // The window of a fullscreen stream flashed up with its title bar. The window is never shown
    // here, but it's a real one, because SDL makes it opaque when macOS enters fullscreen.
    void noTitleBarBeforeFullscreenStream()
    {
        SDL_SetHint(SDL_HINT_MAC_BACKGROUND_APP, "1");
        QVERIFY2(SDL_VideoInit("cocoa") == 0, SDL_GetError());
        const auto quit = qScopeGuard([] { SDL_VideoQuit(); });
        SDL_Window* stream = SDL_CreateWindow("Stream", 0, 0, 640, 400, SDL_WINDOW_HIDDEN);
        QVERIFY2(stream != nullptr, SDL_GetError());
        const auto destroy = qScopeGuard([stream] { SDL_DestroyWindow(stream); });

        QCOMPARE(nativeOpacity(stream), 1.0);
        hideUntilFirstFrame(stream);
        const auto show = qScopeGuard([] { showFirstFrame(); });
        QVERIFY2(nativeOpacity(stream) < 0.05, "Seen before it is fullscreen");
        for (const bool entered : {false, true}) {
            sendFullScreenNotification(stream, entered);
            QVERIFY2(nativeOpacity(stream) < 0.05, "Seen while it becomes fullscreen");
        }

        showFirstFrame();
        QCOMPARE(nativeOpacity(stream), 1.0);
        sendFullScreenNotification(stream, true);
        QCOMPARE(nativeOpacity(stream), 1.0);
    }
#endif
};

int runRegressionTests(QQuickWindow* window, const QStringList& arguments)
{
    RegressionTests tests(window);
    return QTest::qExec(&tests, arguments);
}

#include "regressions.moc"
