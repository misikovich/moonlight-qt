# Moonlight, redesigned

Stream your PC games to another computer, in an app that is nice to look at and quick to control.

This is a community fork of [Moonlight PC](https://github.com/moonlight-stream/moonlight-qt), the open source client for streaming games from a PC that runs [Sunshine](https://github.com/LizardByte/Sunshine). We redesigned the whole app and added the features we were missing. The streaming itself is still Moonlight. It's free and open source, for anyone who wants it.

![Picking an app, starting a stream, using the Quick Menu, and returning to the home screen](docs/images/demo.webp)

## What this fork adds

- **A new design:** a console-style home screen that works from the couch and at the desk, with a controller, keyboard, or mouse.
- **Colors from your games:** the background glides between the colors of each game's cover.
- **A Quick Menu in the stream:** change the resolution, volume, or display mode without leaving the game.
- **Smooth transitions:** the home screen and the stream fade into each other.
- **New settings pages:** sorted by topic, with every option visible when you open a row.

## The home screen

![Three apps on the home screen with one selected](docs/images/home.webp)

- With one PC, Moonlight opens straight on its games. With more than one, you pick a PC first.
- To switch PCs, add another one, or exit, open the menu with the PC's name in the top left corner.
- Press **O** (X on a controller) for a game's options and **S** (Y) for settings.
- If your PC can't be reached, you can wake it from here.

![The video settings](docs/images/settings.webp)

## The Quick Menu

![The Quick Menu open over a stream](docs/images/quick-menu.webp)

| | Shortcut |
|---|---|
| Keyboard | **Ctrl + Alt + Shift + O** |
| Controller | **Select + L1 + R1 + Y** |

Move left and right with the arrow keys or D-pad, select with Enter or A, and go back with Esc or B. The mouse works too.

- **Quit stream:** disconnect and leave the game running on the host.
- **Stream settings:** change the resolution, frame rate, or video codec, and show or hide the performance stats.
- **Volume:** set the playback volume on this device. Press up or down to change it.
- **Display mode:** switch between fullscreen, borderless, and windowed. Press up or down to change it.
- **Force quit app:** close the game on the host. Press it twice to confirm.

![Stream settings with resolution, frame rate, video codec, and stats](docs/images/stream-settings.webp)

In the stream settings, **Apply** changes only the current stream and **Save** also makes it your default. Moonlight reconnects by itself when it needs to. The display mode changes right away, without reconnecting.

## Download

Get the latest build for Windows, macOS, or Linux from the [Releases page](https://github.com/misikovich/moonlight-qt/releases).

- The current release is a test build. It has the Quick Menu, but not the new design or the display mode setting yet. For those, [build it yourself](docs/BUILDING.md).
- The builds are not signed, so Windows and macOS show a warning the first time you open them. The release notes explain how to continue.

## Get started

1. Install [Sunshine](https://github.com/LizardByte/Sunshine) on the PC that runs your games.
2. Open Moonlight on the device you want to play on. PCs on the same network show up by themselves.
3. Select your PC and enter the PIN from Moonlight in Sunshine.
4. Pick a game and play.

Something not working? Try the [Moonlight setup guide](https://github.com/moonlight-stream/moonlight-docs/wiki/Setup-Guide) and [troubleshooting guide](https://github.com/moonlight-stream/moonlight-docs/wiki/Troubleshooting).

## Everything from Moonlight

- Hardware accelerated video decoding on Windows, macOS, and Linux
- H.264, HEVC, and AV1 (AV1 needs Sunshine and a supported host GPU)
- HDR, YUV 4:4:4 (Sunshine only), and 7.1 surround sound
- Up to 16 controllers, with force feedback and motion controls
- 10-point multitouch (Sunshine only)
- Mouse modes for games and for remote desktop
- System shortcuts like Alt+Tab can be sent to the host

This fork regularly merges the latest changes from Moonlight.

## Known limits

The Quick Menu isn't available on Steam Link, on Raspberry Pi with the MMAL renderer, or with the AVSampleLayer renderer on macOS. With the DRM renderer on Linux, it needs a spare overlay plane. The shortcut does nothing in those cases.

The menu animates at the full speed of your display with the Vulkan and Metal renderers. With the others, it moves at the frame rate of the stream.

The new texts are in English and Norwegian so far. Other languages show a mix of English and the translations from Moonlight.

## For developers

- [Build instructions](docs/BUILDING.md)
- [Notes for coding agents and contributors](AGENTS.md)

Report problems with this fork [here](https://github.com/misikovich/moonlight-qt/issues), not to the Moonlight project.

## Credits

Moonlight is made by the [Moonlight team](https://github.com/moonlight-stream) and its contributors. This fork is not an official Moonlight release. Licensed under the [GPL v3](LICENSE).
