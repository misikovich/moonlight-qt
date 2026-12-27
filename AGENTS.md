# Agent notes

A fork of [Moonlight PC](https://github.com/moonlight-stream/moonlight-qt) (Qt/QML and C++, SDL2, FFmpeg) that adds an in-stream Quick Menu. `master` is the main branch and regularly merges upstream.

If `.dev/AGENTS.local.md` exists, read it too. It holds notes for the local machine and is never committed.

## Rules

- Keep changes to upstream files small. Put new code in its own files where possible, because every changed upstream line can conflict later.
- Merge upstream, never rebase or force-push `master`. Do large work on short-lived branches and merge `master` into them often.
- When a merge conflicts, keep both upstream's fix and our feature. Never drop one to make the conflict go away.
- Keep release packaging manual with `workflow_dispatch` as the only trigger in `.github/workflows/build.yml`. Pull requests run client tests and the commit message check.
- Never commit secrets, IP addresses, host names, or local paths. Check screenshots for private content before committing them.
- `README.md` is for users: plain language, what it does first. Build details go in `docs/BUILDING.md`. When upstream changes the build section of its README, port the change there.

## Commits

Commit messages and pull request titles follow [Conventional Commits](https://www.conventionalcommits.org): `<type>[(scope)][!]: <description>`, for example `fix(menu): stop the stutter when it opens`.

- Types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`. The scope is optional and names the area, such as `menu`, `ui`, `video`, `input`, or `macos`.
- Start the description with a lowercase verb in the imperative, without a period at the end. Put the reason in the body, after an empty line. Mark breaking changes with `!`.
- Turn the check on once per clone: `git config core.hooksPath .githooks`. `.github/workflows/commit-messages.yml` checks pull requests with the same script, `scripts/check-commit-messages.sh`.
- Merge commits and commits that come from upstream are not checked. Title a pull request that merges upstream `chore: merge upstream ...`, and never squash it.

## Build and check

Dependencies are listed in [docs/BUILDING.md](docs/BUILDING.md). On Linux:

```sh
git submodule update --init --recursive
mkdir -p build/dev && cd build/dev
qmake6 -r ../../moonlight-qt.pro && make -j8 debug     # -> build/dev/app/moonlight
QT_QPA_PLATFORM=offscreen ./app/moonlight --version
QT_QUICK_BACKEND=software timeout 10s xvfb-run -a ./app/moonlight   # exit 124 = stayed up
```

- QML and icons are compiled into the binary (`app/qml.qrc`, `app/resources.qrc`), so rebuild after changing them.
- Run `python3 tests/run.py` for the same offscreen Qt and SDL checks as pull requests. See [Testing](docs/TESTING.md).
- When you fix a bug, add a test and a patch that brings the bug back. `python3 tests/eval/run.py <id>` must report it as caught.
- For anything else, use a portable profile (`portable.dat` in the working directory) and block the network. Changing `HOME` doesn't protect the real settings on macOS.
- Test streaming changes against a real Sunshine host, and say what you could not test: usually Windows, macOS, GPU decoding, HDR, and controllers.
- The tools for tuning animations are only in dev builds: debug builds, and release builds configured with `qmake6 -r ... CONFIG+=motion-tools`. Other builds ignore what was changed with them.
- To build every platform in CI: `gh workflow run build.yml --ref <branch>`.

## Code map

- `app/gui/`: QML screens (`PcView`, `AppView`, `SettingsView`, `StreamSegue`) and their C++ models
- `app/gui/console/`: our QML components. `Theme.qml` holds the colors and sizes; `Theme.u` is the scale unit, so multiply every size by it.
- `app/backend/`: host discovery, pairing, HTTP
- `app/settings/`: preferences and controller mappings
- `app/streaming/`: session, input, audio, and video renderers
- `app/cli/`: command line; `app/main.cpp`: startup
- `moonlight-common-c/` (protocol) and `qmdnsengine/` (mDNS): submodules

## Interface

- The QML must work on Qt 5.12 and Qt 6: no inline components, no `Shapes`, no shader effects.
- `consoleimageprovider.*` makes the rounded covers and the glows, and picks the colors of the cover art.
- `backdropgradient.*` draws the background gradient. It animates the two colors, not pictures, so it never restarts when the selection moves fast.
- `frameanimationdriver.*` keeps animations in step with the display on the basic render loop.
- `NavigableToolButton`, `NavigableItemDelegate`, `CenteredGridView`, and `AutoResizingComboBox` are unused. They stay so upstream changes to them still merge.
- `Motion.qml` holds the duration and curve of every animation, and the style of the larger ones. Don't write durations or easings anywhere else. In dev builds, `Ctrl+Shift+M` opens a panel (`MotionPanel.qml`) that changes them live. `motionstore.*` saves the changes and passes them to the C++ animations.
- Animate which option is chosen or how far something is open, never a position or size in pixels. Those also change when the window is resized, and the animation would then trail behind.
- Curves are Bezier splines from `easings.js`. Keep them at 10 segments or fewer: Qt overflows a buffer above that.
- New texts are English until they are translated. Translations of our own texts go in `app/languages/console_<language>.ts`, not in upstream's `qml_*.ts`. Run `lrelease` on the file and commit the `.qm` too.

## Quick Menu

- `app/streaming/streammenu.*`: menu state, input handling, layout, and drawing. It paints one image that is shown as `OverlayStreamMenu`.
- `app/streaming/streamfade.*`: fades the stream in and out through black. It uses the same overlay as the menu.
- `app/streaming/streamtuner.*`: box above the menu that changes the animations of the stream. In dev builds, `Ctrl+Shift+M` shows it while the menu is open. The motion panel can't be used there, because Qt is suspended during a stream.
- `app/streaming/session.cpp`: opens the menu and carries out its actions, including reconnecting and switching display mode.
- `app/streaming/input/`: shortcuts. Opening the menu releases everything held down on the host, and input then goes to the menu.
- `app/gui/StreamSegue.qml`: starts the new session after a reconnect.
- `app/streaming/video/ffmpeg-renderers/`: each renderer draws the menu centered at the bottom of the window. A renderer that can't must report it as unsupported, as `mmal.h` does. Check this whenever upstream adds or changes a renderer.
- The menu animates faster than the video: `Pacer::redraw()` shows the last frame again when the overlay changes. Only renderers that return true from `isFrameRedrawSupported()` do this (Vulkan and Metal so far).
- `app/streaming/video/overlayslide.*`: position of the menu while it slides in and out. Renderers that return true from `supportsOverlaySlide()` (Vulkan and Metal) read it each time they draw, so the panel is uploaded once and a late main thread can't make the slide stutter. For the others, the menu uploads a cropped panel for each step.
- With `CAMetalDisplayLink`, the callback in `vt_metal.mm` draws the last frame again by itself instead of `Pacer::redraw()`. It runs on its own thread (`runloopthread.*`), so that waiting for a frame never delays the input that the main thread sends to the host. The callback must never wait for the main thread or the render thread, because both wait for it when the display link stops.
- On macOS, the windows of the UI and of a windowed stream fade into each other. See `setCrossfade()` in `session.cpp`.
- On macOS, the window of a fullscreen stream stays invisible until its first frame, because macOS shows its title bar on the way to fullscreen. Screen recordings don't show that flash. See `hideUntilFirstFrame()` in `macspaces.mm`.
- On macOS, a fullscreen UI has its own space. `macspaces.mm` waits for the switch back to it before the window of the stream is destroyed, or macOS may show the desktop.
- Apply affects only the current stream. Save also stores the values as defaults.
