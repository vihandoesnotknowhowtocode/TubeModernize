# TubeModernize

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
![Platform](https://img.shields.io/badge/platform-iOS%209.3.6-black)
![Architecture](https://img.shields.io/badge/architecture-armv7-lightgrey)

A modernized YouTube experience for legacy iOS devices.

TubeModernize is a fork of [TubeReplacer](https://github.com/Preloading/TubeReplacer), built on [TubeReplacer+](https://github.com/memeguyonyt/TubeReplacerPlus) v2.0.731. It focuses on keeping YouTube 13.42.6 usable on iOS 9.3.6, including older hardware such as the iPad 3 (`armv7`).

## Compatibility

The primary tested configuration is:

- **Device:** iPad 3 (`armv7`)
- **iOS:** 9.3.6
- **YouTube:** 13.42.6
- **Base project:** TubeReplacer+ 2.0.731

Other devices and YouTube versions may work, but they are not the target of this fork's testing.

## What TubeModernize improves

- **Modern home feed:** Native topic chips, tab-aware visibility, and personalized pull-to-refresh.
- **Faster cards:** Subtitle layout and thumbnail clipping fixes reduce overlap and improve scrolling.
- **Smoother watch pages:** Unneeded response data is removed before translation and expensive 13.x debug work is skipped.
- **Lazy comments:** Comments load asynchronously instead of blocking the watch interface.
- **Instant metadata:** Titles, view counts, and channel names are cached for faster transitions.
- **Cookie-signed-in actions:** Like and dislike actions work directly for sessions authenticated with cookies.
- **Shorts support:** Vertical playback, faster startup, comments, posting, and the Shorts tab logo.
- **Playback stability:** 1080p/60 fps preservation, improved error handling, idle-timer handling, and bounded HLS cache usage.
- **On-device test tools:** An optional file-triggered UI helper can capture screenshots, inspect views, and automate taps or scrolling.

## Installation

This is a jailbreak tweak. Installation support is available through the:

- [Preloading package repository](https://cydia.preloading.dev)
- [TubeReplacer repository information](https://cydia.preloading.dev/depictions/tubereplacer/1.0/)

Install TubeModernize together with its required jailbreak dependencies. Back up the device and YouTube app data before upgrading or switching versions.

## Known limitations

These areas have known issues or need additional testing:

- The top bar may not respond correctly.
- The title bar can disappear and reappears if you let it load.
- Profile pictures may not appear in playlists.
- TV casting DOES NOT WORK.
- Closing a video with a swipe-down gesture can lag on older hardware.

Features may also break as YouTube changes server responses or app internals. Check open issues and the latest commits before reporting a new problem.

## Build

The main Google YouTube app target builds for `armv7` with [Theos](https://theos.dev/).

### Requirements

- Theos
- an iOS SDK compatible with the project
- `xxd`
- `protoc`

### Compile

```bash
cd googleapp
make ARCHS=armv7 FINALPACKAGE=0
```

Generated packages can be tested on a compatible jailbroken device.

## Contributing

Issue reports are most useful when they include:

- Device model
- iOS version
- YouTube version
- TubeModernize/TubeReplacer+ version
- Reproduction steps
- Logs or screenshots when available

Before opening an issue, search existing reports and check the known limitations above.

## Project status

TubeModernize is an experimental community fork targeting a very specific legacy YouTube configuration. It is being developed but prolly this is a personal project i guess, compatibility is not guaranteed outside the tested iPad 3 setup.

## Acknowledgements

- [TubeReplacer](https://github.com/Preloading/TubeReplacer) - original project
- [TubeReplacer+](https://github.com/memeguyonyt/TubeReplacerPlus) - upstream fork and base build
- The jailbreaking, iOS, and YouTube reverse-engineering communities

## License

TubeModernize is distributed under the [GNU General Public License v3.0](LICENSE).
