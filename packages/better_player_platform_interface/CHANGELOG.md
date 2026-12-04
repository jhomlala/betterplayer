## 1.8.1
- Updated: Relaxed `meta` dependency constraint to `^1.18.0` for Flutter SDK compatibility.

## 1.8.0
- Added: `getAudioTracks` method to `BetterPlayerPlatform` to retrieve audio tracks from the native player.
- Updated: Updated doc comment for `setSpeed` to reflect the new 10.0 limit.

## 1.7.1
- Updated: Aligned analysis options with root `analysis_options.yaml` and resolved linter warnings across models and tests.
- Added: `DownloadState`, `DownloadProgress`, `downloadProgressStream`, `BetterPlayerDownloadCallback`, and the `startDownload`, `stopDownload`, and `deleteDownload` methods on `BetterPlayerPlatform` for offline stream downloads.

## 1.7.0
- Added: `showExternalPlaybackPicker` and `externalPlaybackStream` to `BetterPlayerPlatform` for native AirPlay, Cast, and Remote Playback routing.

## 1.6.0
- Added: `setScreenCaptureProtection` method to `BetterPlayerPlatform` to toggle native window/screen capture prevention.

## 1.5.0
- Added: `PreCacheProgress` model, `preCacheProgressStream` broadcast stream, and `onProgress` callback on `BetterPlayerPlatform.preCache`.

## 1.4.0
- Added: `captionUpdate` event type and `captions` payload on `VideoEvent` for decoded subtitle and caption cues.
- Added: `setTextTrack` method to `BetterPlayerPlatform` to select or disable native text and caption tracks.

## 1.3.4
- Added: Better Player logo screenshot and branding metadata for pub.dev package listing.

## 1.3.3
- Fixed: Guarded `DurationRange.startFraction` and `DurationRange.endFraction` against zero or negative durations to prevent `NaN`/`Infinity` exceptions.

## 1.3.2
- Updated: Updated doc comment for setSpeed to reflect the new 4.0 limit.

## 1.3.1
- Updated: package metadata

## 1.3.0
- Added: `drmSecurityLevel` to `DrmConfiguration` to support Widevine L1 on Android and video robustness on Web.

## 1.2.0
- Added: `setupLogCallback` to the platform interface to support native-to-Dart log streaming.
- Updated: Enhanced package description in `pubspec.yaml` for better discoverability.

## 1.1.0
- Added: Removed legacy `MethodChannelVideoPlayer` and replaced it with a modern JNI/Swiftgen implementation.
- Added: Renamed `VideoPlayerPlatform` to `BetterPlayerPlatform` for better project branding.
- Refactor: Rename `VideoPlayerPlatform` to `BetterPlayerPlatform` for consistency.
- Refactor: Remove legacy `MethodChannelVideoPlayer` implementation in favor of FFI/JNI.

## 1.0.2

* Docs: Updated model name references in example.md.

## 1.0.1
* Add thin examples to platform packages and decoupled example app.


## 1.0.0
* Added: Established as the central platform interface package for the federated plugin architecture.
* Updated: Consolidated core models (`DataSource`, `VideoEvent`, etc.) and `MethodChannelVideoPlayer` into this package.
* Updated: Renamed `isPictureInPictureEnabled` to `isPictureInPictureSupported` for API consistency.
* Added: `dataSourceToMap` serialization in `MethodChannelVideoPlayer` to allow platform-specific extensions.




