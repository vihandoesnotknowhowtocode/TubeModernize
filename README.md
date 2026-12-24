<div align="center">
<img src="https://github.com/newfuckingplayer/TubeReplacerPlus/blob/main/preferences/Resources/icon@full.png" width=20% height=20%>
<h1>TubeModernize</h1>

</div>

###### a fork of [TubeReplacer](https://github.com/Preloading/TubeReplacer) (building on [TubeReplacer+](https://github.com/memeguyonyt/TubeReplacerPlus) v2.0.731) focused on YouTube 13.42.6 on iOS 9.3.6 / iPad 3 (`armv7`)

## Is this vibecoded?
Yes.

## What is this?
This is a mod of TubeReplacer by Preloading, with YouTube v2.1.0 to v19.xx.x support and classic YouTube support, all with signin.

## Versions
Should work on iOS 5-iOS 14., it should work on 1.0.0-v19.xx.x, though some features in certain versions may not work. If anything is wrong or broken, leave a github issue or contact me.

## What doesn't work
- Purchases (bruh)
- Age Restricted Content*
- Add Channel button. This is a list of channels, and I have no idea what to put there.
- Viewing whether or not you actually liked a video. I don't know if this was in this version or not.

## Contact/Support
There are a few ways you can contact me
- Send in a github issue.
- Make a post on reddit or smth. I read it sometimes.
- DM memeguyonyt123 on Discord, or join the discord server: https://discord.gg/MQz8YT8xr6

## iOS 9.3.6 / iPad 3 (YouTube 13.42.6) Fork Changes
This fork builds on `TubeReplacerPlus` v2.0.731 with fixes and performance work specifically tested on YouTube `13.42.6` (`armv7`, iOS `9.3.6`, iPad 3):

- **Home topic chips bar (`TRV13HomeChipsBar`)**: Native horizontal capsule pill bar with automatic light/dark mode matching, tab-aware visibility, and full feed replacement via `[YTSectionListViewController loadWithModel:]` with proper `contentInset.top` handling.
- **Personalized Home pull-to-refresh**: Session-based duplicate filtering with automatic page-2 continuation fetch when fewer than 12 fresh videos remain.
- **Card layout & clipping fixes (`v13fixes.x`)**: Computes `YTVideoSubtitleView`'s true height from its visible subviews so channel avatars and names never overlap views on initial launch; removes expensive offscreen `cornerRadius`/`masksToBounds` passes on multi-subview thumbnails for smoother swipe-down scrolling.
- **Watch-page performance**:
  - Pre-strips unused heavy top-level keys (`engagementPanels`, `topbar`, `pageVisualEffects`, `cards`, `onResponseReceivedEndpoints`) before `TRNormalizeResponse`.
  - Skips redundant `13.x` JSON round-trip thumbnail copies and heavy debug dump decoding (`TRRendererSummary` / `TRDecodeMessage`).
  - Makes Return YouTube Dislike (`TRRYDDislikeText`) non-blocking async on `13.x` iPad and skips synchronous `TRBackfillRelatedViews`.
- **Instant title & channel switching**: Caches card `title`, `views`, and `channel` during normalization and applies them immediately to `YTSlimVideoMetadataCell` / `YTSlimOwnerCell` while `bridge next` loads.
- **Lazy comments**: Sends `sectionIdentifier: "comment-item-section"` with a `createRenderer` placeholder header and `nextContinuationData` so `13.42.6` loads comments lazily without blocking the watch UI or overlapping the comment box.
- **Cookie-signed-in Like / Dislike (`TRV13LikeHandler`)**: Intercepts Like and Dislike taps on `YTSlimVideoDetailsActionView` (disabling the native gesture recognizer/button so it doesn't open `SSOSignInViewController` when signed in via cookies) and posts `like/like`, `like/dislike`, or `like/removelike` directly.
- **Vertical Shorts player & logo**: Personalized Shorts caching, fast `720p` startup, Shorts tab vector logo, and scrollable comments sheet with posting support (`cp=yes`).
- **Playback & memory stability**: Session bot-check fast-path (`visionOS` client `101` first with raw response caching), fatal-error fast-fail for members-only/invalid IDs, `1080p/60fps` preservation, `idleTimerDisabled = YES`, and FIFO eviction keeping the 2 most recent HLS sets (`12 MB` cache each) in `TRMuxer.m`.
- **Optional local UI test helper (`googleapp/tr_remote.x`)**: File-triggered (`/var/mobile/Documents/tr_cmd`) debug harness with no network ports for taking screenshots, dumping view hierarchies, tapping controls, and scrolling during on-device testing.

### Building (Theos, `armv7`)
```bash
cd googleapp
make ARCHS=armv7 FINALPACKAGE=0
```
