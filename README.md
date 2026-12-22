# Moonlight with a Quick Menu

Play your PC games on another computer, and change the stream without leaving the game.

This is a fork of [Moonlight PC](https://github.com/moonlight-stream/moonlight-qt), the open source client for streaming games from a PC that runs [Sunshine](https://github.com/LizardByte/Sunshine). It does everything Moonlight does and adds a menu that opens on top of your stream.

![The Quick Menu open over a streamed game library](docs/images/quick-menu.jpg)

## Open the menu

| | Shortcut |
|---|---|
| Keyboard | **Ctrl + Alt + Shift + O** |
| Controller | **Select + L1 + R1 + Y** |

Move with the arrow keys or D-pad, select with Enter or A, and go back with Esc or B. The mouse works too.

## What you can do

- **Quit stream:** disconnect and leave the game running on the host.
- **Stream settings:** change the resolution, frame rate, video codec, or display mode.
- **Volume:** set the playback volume on this device.
- **Stats:** show or hide the performance overlay.
- **Force quit app:** close the game on the host. Press it twice to confirm.

![Stream settings with resolution, frame rate, video codec, and display mode](docs/images/stream-settings.jpg)

In the stream settings, **Apply** changes only the current stream and **Save** also makes it your default. Moonlight reconnects by itself when it needs to. Switching between fullscreen, borderless, and windowed usually needs no reconnect.

## Download

Get the latest build for Windows, macOS, or Linux from the [Releases page](https://github.com/misikovich/moonlight-qt/releases).

- The current release is a test build. It has the Quick Menu, but not the display mode setting yet. For that, [build it yourself](docs/BUILDING.md).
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

## For developers

- [Build instructions](docs/BUILDING.md)
- [Notes for coding agents and contributors](AGENTS.md)

Report problems with this fork [here](https://github.com/misikovich/moonlight-qt/issues), not to the Moonlight project.

## Credits

Moonlight is made by the [Moonlight team](https://github.com/moonlight-stream) and its contributors. This fork is not an official Moonlight release. Licensed under the [GPL v3](LICENSE).
