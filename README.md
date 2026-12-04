<p align="center">
  <img src="https://raw.githubusercontent.com/jhomlala/betterplayer/master/assets/media/logo.png" width="220px" alt="Better Player Logo">
</p>

# Better Player

<p align="center">
  <b>The complete, production-grade video player for Flutter.</b><br>
  One unified controller. Native performance. Zero bloated binaries.
</p>

<p align="center">
  <a href="https://pub.dev/packages/better_player"><img src="https://img.shields.io/pub/v/better_player.svg" alt="Pub Version"></a>
  <a href="https://pub.dev/packages/better_player/score"><img src="https://img.shields.io/pub/points/better_player" alt="Pub Points"></a>
  <a href="https://pub.dev/packages/better_player/score"><img src="https://img.shields.io/pub/likes/better_player" alt="Pub Likes"></a>
  <a href="https://github.com/jhomlala/betterplayer"><img src="https://img.shields.io/github/stars/jhomlala/betterplayer?style=flat" alt="GitHub Stars"></a>
  <a href="https://github.com/jhomlala/betterplayer/blob/master/LICENSE"><img src="https://img.shields.io/github/license/jhomlala/betterplayer.svg" alt="License"></a>
</p>

<p align="center">
  <a href="https://jhomlala.github.io/betterplayer/"><b>Documentation</b></a> &bull;
  <a href="https://jhomlala.github.io/betterplayer/demo/"><b>Live Demo</b></a> &bull;
  <a href="https://jhomlala.github.io/betterplayer/migration_to_1.x.x"><b>Migrating to 1.x (from 0.0.x / better_player_plus)</b></a> &bull;
  <a href="https://jhomlala.github.io/betterplayer/migration_from_video_player"><b>Migrating from video_player</b></a> &bull;
  <a href="https://jhomlala.github.io/betterplayer/migration_from_chewie"><b>Migrating from chewie</b></a> &bull;
  <a href="https://jhomlala.github.io/betterplayer/migration_from_media_kit"><b>Migrating from media_kit</b></a> &bull;
  <a href="https://github.com/jhomlala/betterplayer/tree/master/packages/better_player_example"><b>Example App</b></a>
</p>

---

## Why Better Player?

Stop stitching `video_player`, separate UI packages, abandoned caching plugins, and custom DRM code together. Better Player packs the full video stack into a single, cohesive engine.

| Feature | Better Player | video_player + chewie | media_kit |
|---|:---:|:---:|:---:|
| **App Size Overhead** | **~1-2 MB** (Native OS engines) | ~1-2 MB | **+30MB to 50MB** (Bundled mpv binaries) |
| **Out-of-the-box UI** | Built-in & customizable | Chewie required | Built-in |
| **HLS / DASH** | Full native support | Basic | Native |
| **DRM (Widevine / FairPlay)** | Native support | None | None |
| **Smart Caching** | Built-in offline cache | None (3rd party needed) | None |
| **Subtitles & Closed Captions** | SRT, WebVTT, TTML, CEA-608 / CEA-708 | SRT only | Advanced |
| **Picture in Picture (PiP)** | Built-in | None | Platform-dependent |
| **Playlists** | Built-in | None | Built-in |
| **VAST / VMAP Ads** | Client-side ad engine (VAST 2.0-4.x, VMAP) | None | None |
| **Telemetry & QoE** | Real-time video metrics, offline retention & cloud export | None | None |
| **Watermarking & Screen Shield** | Dynamic forensic overlays & native OS screen capture protection | None | None |
| **Video Feeds & Pooling** | Built-in (`BetterPlayerFeed`, `BetterPlayerPool`) | None | None |
| **AirPlay & Remote Playback** | Native AirPlay (iOS/macOS) & Remote Playback (Web) | None (3rd party needed) | None |

---

## 📱 Visual Showcase

<table align="center">
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/screenshots/android_01_overview.png" alt="Better Player Android Mobile Showcase" /><br>
      <b>Mobile Overview</b>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/screenshots/android_05_pip.png" alt="Picture in Picture" /><br>
      <b>Native Picture-in-Picture (PiP)</b>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/screenshots/web_01_overview_dark.png" alt="Better Player Web and Desktop Showcase" /><br>
      <b>Web & Desktop Overview</b>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/screenshots/android_04_fullscreen.png" alt="Touch & Fullscreen Controls" /><br>
      <b>Touch & Fullscreen Controls</b>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/screenshots/web_05_hls_tracks.png" alt="Adaptive HLS Quality Switching" /><br>
      <b>Adaptive HLS Quality & Track Switching</b>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/screenshots/web_04_subtitles.png" alt="Advanced Subtitles" /><br>
      <b>Styled Subtitles (WebVTT, TTML, SRT)</b>
    </td>
  </tr>
</table>

---

## 📦 Quick Start

### 1. Install
```bash
flutter pub add better_player
```

### 2. Basic Playback
Play a network video with full controls in three lines:

```dart
import 'package:better_player/better_player.dart';

AspectRatio(
  aspectRatio: 16 / 9,
  child: BetterPlayer.network(
    "https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4",
  ),
)
```

### 3. Production Playback (Caching, DRM & HLS)
Configure caching, custom headers, or DRM with a single controller:

```dart
final controller = BetterPlayerController(
  const PlayerConfiguration(
    aspectRatio: 16 / 9,
    autoPlay: true,
  ),
  betterPlayerDataSource: PlayerDataSource(
    DataSourceType.network,
    "https://example.com/stream.m3u8",
    // Cache video locally for instant playback:
    cacheConfiguration: const CacheConfiguration(useCache: true),
    // Or protect content with DRM:
    drmConfiguration: DrmConfiguration(
      drmType: DrmType.widevine,
      licenseUrl: "https://license.example.com",
    ),
  ),
);

BetterPlayer(controller: controller);
```

### 4. Offline Downloads (DASH & HLS)

Store a DASH or HLS stream on the device. The same URL plays without a
network when the download completes:

```dart
final dataSource = PlayerDataSource(
  DataSourceType.network,
  "https://example.com/stream.mpd",
);

await controller.startDownload(dataSource, maxVideoHeight: 720);
controller.downloadProgressStream.listen((progress) {
  print('${progress.state} ${progress.bytesDownloaded}');
});
```

`stopDownload(url)` pauses a download, and `deleteDownload(url)` removes it.
See the [downloads guide](https://jhomlala.github.io/betterplayer/docs/downloads).

---

## 🌐 Platform Packages

Better Player uses a federated architecture. Each platform runs on its native, hardware-accelerated media engine:

| Platform | Package | Engine | Status |
|---|---|---|:---:|
| **Android** | `better_player_android` | Google Media3 / ExoPlayer | [![pub](https://img.shields.io/pub/v/better_player_android.svg)](https://pub.dev/packages/better_player_android) |
| **iOS** | `better_player_ios` | Apple AVPlayer | [![pub](https://img.shields.io/pub/v/better_player_ios.svg)](https://pub.dev/packages/better_player_ios) |
| **macOS** | `better_player_macos` | Apple AVPlayer | [![pub](https://img.shields.io/pub/v/better_player_macos.svg)](https://pub.dev/packages/better_player_macos) |
| **Web** | `better_player_web` | Shaka Player / HTML5 | [![pub](https://img.shields.io/pub/v/better_player_web.svg)](https://pub.dev/packages/better_player_web) |
| **Windows** | `better_player_windows` | libmpv | [![pub](https://img.shields.io/pub/v/better_player_windows.svg)](https://pub.dev/packages/better_player_windows) |
| **Linux** | `better_player_linux` | libmpv | [![pub](https://img.shields.io/pub/v/better_player_linux.svg)](https://pub.dev/packages/better_player_linux) |
| **Tizen (Experimental)** | `better_player_tizen` | Tizen `<player.h>` | Experimental |

---

## 🔄 Migration Guides

Switching from another package? Follow the step-by-step migration guides:

- [Migrating to 1.x.x (from 0.0.84 and better_player_plus)](https://jhomlala.github.io/betterplayer/migration_to_1.x.x): Upgrade from legacy 0.0.84 or community forks (`better_player_plus`, `better_player_enhanced`) using automated `dart fix`.
- [Migrating from video_player](https://jhomlala.github.io/betterplayer/migration_from_video_player): Replace `VideoPlayerController` and remove separate UI packages.
- [Migrating from chewie](https://jhomlala.github.io/betterplayer/migration_from_chewie): Consolidate your player and controls into a single controller.
- [Migrating from media_kit](https://jhomlala.github.io/betterplayer/migration_from_media_kit): Reclaim 30-50 MB of mobile app size and switch to native OS media engines.

---

## 🤖 AI Coding Agents

Better Player supports [Dart package skills](https://dart.dev/ai/package-skills) so tools like Cursor, Claude Code, Gemini, and Copilot understand the API out of the box:

```bash
dart run skills@ get -p better_player
```

---

## 📖 Resources & Docs

- [Official Documentation](https://jhomlala.github.io/betterplayer/): Full guides for caching, DRM, subtitles, VAST ads, and playlists.
- [Example Application](https://github.com/jhomlala/betterplayer/tree/master/packages/better_player_example): Complete working samples covering every feature.
- [API Reference](https://pub.dev/documentation/better_player/latest/): Generated Dart doc reference.

---

## 🤝 Contributing

Found a bug or missing a feature? Open an issue or submit a pull request.

## 💼 Enterprise Support

Need a custom video source adapter, bespoke DRM implementation, or tailored UI controls? I am available for consulting.

[Contact on LinkedIn →](https://pl.linkedin.com/in/jhomlala)
