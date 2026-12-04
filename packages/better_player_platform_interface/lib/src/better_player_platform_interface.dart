import 'dart:async';

import 'package:better_player_platform_interface/src/better_player_download_callback.dart';
import 'package:better_player_platform_interface/src/models/buffering_configuration.dart';
import 'package:better_player_platform_interface/src/models/data_source.dart';
import 'package:better_player_platform_interface/src/models/download_progress.dart';
import 'package:better_player_platform_interface/src/models/pre_cache_progress.dart';
import 'package:better_player_platform_interface/src/models/video_event.dart';
import 'package:flutter/widgets.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// The interface that implementations of better_player must implement.
///
/// Platform implementations should extend this class rather than implement it as `better_player`
/// does not consider newly added methods to be breaking changes. Extending this class
/// (using `extends`) ensures that the subclass will get the default implementation, while
/// platform implementations that `implements` this interface will be broken by newly added
/// [BetterPlayerPlatform] methods.
abstract class BetterPlayerPlatform extends PlatformInterface {
  /// Constructs a BetterPlayerPlatform.
  BetterPlayerPlatform() : super(token: _token);

  static final Object _token = Object();

  static BetterPlayerPlatform _instance = _PlaceholderBetterPlayerPlatform();

  /// The default instance of [BetterPlayerPlatform] to use.
  ///
  /// Platform-specific plugins should override this with their own
  /// platform-specific class that extends [BetterPlayerPlatform] when they
  /// register themselves.
  static BetterPlayerPlatform get instance => _instance;

  /// Platform-specific plugins should set this with their own platform-specific
  /// class that extends [BetterPlayerPlatform] when they register themselves.
  static set instance(BetterPlayerPlatform instance) {
    PlatformInterface.verify(instance, _token);
    _instance = instance;
  }

  final StreamController<PreCacheProgress> _preCacheProgressController =
      StreamController<PreCacheProgress>.broadcast();

  /// Stream of pre-cache progress updates across active downloads.
  Stream<PreCacheProgress> get preCacheProgressStream =>
      _preCacheProgressController.stream;

  /// Emits a pre-cache progress event on [preCacheProgressStream].
  @protected
  @visibleForTesting
  void emitPreCacheProgress(PreCacheProgress progress) {
    if (!_preCacheProgressController.isClosed) {
      _preCacheProgressController.add(progress);
    }
  }

  final StreamController<DownloadProgress> _downloadProgressController =
      StreamController<DownloadProgress>.broadcast();

  /// Stream of state changes of the media downloads.
  Stream<DownloadProgress> get downloadProgressStream =>
      _downloadProgressController.stream;

  /// Emits a download state event on [downloadProgressStream].
  @protected
  @visibleForTesting
  void emitDownloadProgress(DownloadProgress progress) {
    if (!_downloadProgressController.isClosed) {
      _downloadProgressController.add(progress);
    }
    _downloadCallback?.onDownloadState(
      progress.url,
      progress.state,
      progress.error,
    );
  }

  BetterPlayerDownloadCallback? _downloadCallback;

  /// Sets the receiver of the download state changes.
  ///
  /// Pass `null` to stop the calls. [downloadProgressStream] keeps its
  /// subscribers.
  // The method name is part of the documented API, and a setter would hide
  // the fact that `null` disables the callback.
  // ignore: use_setters_to_change_properties
  void setDownloadCallback(BetterPlayerDownloadCallback? callback) {
    _downloadCallback = callback;
  }

  /// Starts an offline download of [dataSource].
  ///
  /// [maxVideoHeight] limits the video resolution. The highest resolution that
  /// the device supports is the default.
  Future<void> startDownload(DataSource dataSource, {int? maxVideoHeight}) {
    throw UnimplementedError('startDownload() has not been implemented.');
  }

  /// Stops the download of [url] and keeps the downloaded data.
  Future<void> stopDownload(String url) {
    throw UnimplementedError('stopDownload() has not been implemented.');
  }

  /// Deletes the download of [url] and its stored data.
  Future<void> deleteDownload(String url) {
    throw UnimplementedError('deleteDownload() has not been implemented.');
  }

  /// Clears one video.
  Future<void> dispose(int? textureId) {
    throw UnimplementedError('dispose() has not been implemented.');
  }

  /// Creates an instance of a video player and returns its textureId.
  Future<int?> create({BufferingConfiguration? bufferingConfiguration}) {
    throw UnimplementedError('create() has not been implemented.');
  }

  /// Pre-caches a video.
  Future<void> preCache(
    DataSource dataSource,
    int preCacheSize, {
    void Function(PreCacheProgress progress)? onProgress,
  }) {
    throw UnimplementedError('preCache() has not been implemented.');
  }

  /// Pre-caches a video.
  Future<void> stopPreCache(String url, String? cacheKey) {
    throw UnimplementedError('stopPreCache() has not been implemented.');
  }

  /// Set data source of video.
  Future<void> setDataSource(int? textureId, DataSource dataSource) {
    throw UnimplementedError('setDataSource() has not been implemented.');
  }

  /// Sets the Android specific match frame rate setting
  Future<void> setAndroidMatchFrameRate(
    int? textureId,
    bool matchFrameRate,
  ) async {
    // No-op by default.
  }

  /// Returns a Stream of [VideoEvent]s.
  Stream<VideoEvent> videoEventsFor(int? textureId) {
    throw UnimplementedError('videoEventsFor() has not been implemented.');
  }

  /// Sets the looping attribute of the video.
  Future<void> setLooping(int? textureId, bool looping) {
    throw UnimplementedError('setLooping() has not been implemented.');
  }

  /// Starts the video playback.
  Future<void> play(int? textureId) {
    throw UnimplementedError('play() has not been implemented.');
  }

  /// Stops the video playback.
  Future<void> pause(int? textureId) {
    throw UnimplementedError('pause() has not been implemented.');
  }

  /// Sets the volume to a range between 0.0 and 1.0.
  Future<void> setVolume(int? textureId, double volume) {
    throw UnimplementedError('setVolume() has not been implemented.');
  }

  /// Sets the video speed to a range between 0.0 and 10.0
  Future<void> setSpeed(int? textureId, double speed) {
    throw UnimplementedError('setSpeed() has not been implemented.');
  }

  /// Returns a list of audio track descriptions from the native player.
  ///
  /// Each track map contains keys:
  /// * `index` (int): Track index.
  /// * `label` (String?): Human-readable name or track title.
  /// * `language` (String?): Language code (e.g. "en", "ja").
  /// * `mimeType` (String?): Audio MIME type or codec name.
  /// * `bitrate` (int?): Audio bitrate in bits per second, if available.
  /// * `channelCount` (int?): Number of audio channels, if available.
  Future<List<Map<String, dynamic>>> getAudioTracks(int? textureId) async {
    return const <Map<String, dynamic>>[];
  }

  /// Sets the video track parameters (used to select quality of the video)
  Future<void> setTrackParameters(
    int? textureId,
    int? width,
    int? height,
    int? bitrate,
  ) {
    throw UnimplementedError('setTrackParameters() has not been implemented.');
  }

  /// Sets the video position to a [Duration] from the start.
  Future<void> seekTo(int? textureId, Duration? position) {
    throw UnimplementedError('seekTo() has not been implemented.');
  }

  /// Gets the video position as [Duration] from the start.
  Future<Duration> getPosition(int? textureId) {
    throw UnimplementedError('getPosition() has not been implemented.');
  }

  /// Gets the video position as [DateTime].
  Future<DateTime?> getAbsolutePosition(int? textureId) {
    throw UnimplementedError('getAbsolutePosition() has not been implemented.');
  }

  ///Enables PiP mode.
  Future<void> enablePictureInPicture(
    int? textureId,
    double? top,
    double? left,
    double? width,
    double? height,
  ) {
    throw UnimplementedError(
      'enablePictureInPicture() has not been implemented.',
    );
  }

  ///Disables PiP mode.
  Future<void> disablePictureInPicture(int? textureId) {
    throw UnimplementedError(
      'disablePictureInPicture() has not been implemented.',
    );
  }

  Future<bool?> isPictureInPictureSupported(int? textureId) {
    throw UnimplementedError(
      'isPictureInPictureSupported() has not been implemented.',
    );
  }

  Future<void> setAudioTrack(int? textureId, String? name, int? index) {
    throw UnimplementedError('setAudio() has not been implemented.');
  }

  /// Sets the text/subtitle track (used to select embedded closed captions or subtitles).
  Future<void> setTextTrack(int? textureId, String? name, int? index) {
    throw UnimplementedError('setTextTrack() has not been implemented.');
  }

  Future<void> setMixWithOthers(int? textureId, bool mixWithOthers) {
    throw UnimplementedError('setMixWithOthers() has not been implemented.');
  }

  Future<void> clearCache() {
    throw UnimplementedError('clearCache() has not been implemented.');
  }

  /// Register a callback to receive log records from the native layer.
  /// Only called when logLevel != none. When not called, native logCallback
  /// stays null — zero JNI/FFI overhead.
  Future<void> setupLogCallback(
    void Function({required int levelIndex, required String message})? callback,
  ) {
    throw UnimplementedError('setupLogCallback() has not been implemented.');
  }

  /// Sets operating system screen capture and recording protection.
  ///
  /// When enabled:
  /// * Android applies `FLAG_SECURE` to the window.
  /// * macOS sets window sharing type to `.none`.
  /// * Windows sets window display affinity to `WDA_MONITOR`.
  /// * iOS detects active recordings and reports state via [screenCaptureStream].
  Future<void> setScreenCaptureProtection({required bool enabled}) async {
    // Platform implementations override this method.
  }

  /// Stream emitting boolean values indicating if OS screen recording or capture is active.
  Stream<bool> get screenCaptureStream {
    return const Stream<bool>.empty();
  }

  /// Displays the native external playback (AirPlay / Cast) route picker.
  ///
  /// Supported on iOS, macOS, and Web.
  Future<void> showExternalPlaybackPicker({required int? textureId}) async {
    // Platform implementations override this method.
  }

  /// Stream emitting boolean values indicating if external playback (AirPlay / Cast) is active.
  Stream<bool> get externalPlaybackStream {
    return const Stream<bool>.empty();
  }

  /// Returns a widget displaying the video with a given textureID.
  Widget buildView(int? textureId) {
    throw UnimplementedError('buildView() has not been implemented.');
  }
}

class _PlaceholderBetterPlayerPlatform extends BetterPlayerPlatform {}
