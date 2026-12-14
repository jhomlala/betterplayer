## Unreleased
- Fixed: Applied video rotation metadata (`video-dec-params/rotate`) via `RotatedBox` and swapped reported display dimensions for 90/270-degree videos, while observing `dwidth`/`dheight` only to prevent size races.

## 1.1.1
- Updated: Bumped `better_player_platform_interface` constraint to `^1.8.0` for consistency across platform packages.

## 1.1.0
- Added: `getAudioTracks` implementation to query container and stream audio tracks from mpv `track-list`.
- Updated: Increased playback speed ceiling from `4.0` to `10.0` in `setSpeed`.

## 1.0.2
- Updated: Modernized `analysis_options.yaml` to inherit root options and resolved static analysis lints.

## 1.0.1
- Fixed: Restricted `MpvEventId.endFile` completion events to `MpvEndFileReason.eof`, restarted playback from `0.0` when `play()` is called after EOF, and preserved position on `time-pos` property query errors.
- Fixed: Normalized local file URLs with `toFilePath()` to prevent invalid file paths on Linux.
- Fixed: Guarded zero or negative video frame dimensions in `CopyPixels` to prevent allocating temporary frame buffers before first frame presentation.
- Fixed: Awaited pending native player cleanup during startup in `create()` to prevent race conditions with newly initialized players.

## 1.0.0
- Added: Initial Linux implementation powered by libmpv and Flutter's FlPixelBufferTexture.
