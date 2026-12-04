// Copyright 2017 The Chromium Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// Dart imports:
import 'dart:async';

import 'package:better_player/better_player.dart';
import 'package:better_player/src/logging/player_logger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

BetterPlayerPlatform get _betterPlayerPlatform => BetterPlayerPlatform.instance;

/// Controls a platform video player, and provides updates when the state is
/// changing.
///
/// Instances must be initialized with initialize.
///
/// The video is displayed in a Flutter app by creating a `PlayerEngineView` widget.
///
/// To reclaim the resources used by the player call [dispose].
///
/// After [dispose] all further calls are ignored.
class PlayerEngineController extends ValueNotifier<VideoPlayerValue> {
  /// Constructs a [PlayerEngineController] and creates video controller on platform side.
  PlayerEngineController({
    this.bufferingConfiguration = const BufferingConfiguration(),
    bool autoCreate = true,
  }) : super(VideoPlayerValue(duration: null)) {
    if (autoCreate) {
      _create();
    }
  }
  final BufferingConfiguration bufferingConfiguration;

  final StreamController<VideoEvent> videoEventStreamController =
      StreamController.broadcast();
  final Completer<void> _creatingCompleter = Completer<void>();
  int? _textureId;

  Timer? _timer;
  bool _isDisposed = false;
  bool _createStarted = false;
  StreamSubscription<dynamic>? _eventSubscription;

  bool get _created => _creatingCompleter.isCompleted;
  Duration? _seekPosition;

  /// The id of a texture that hasn't been initialized is null.
  int? get textureId => _textureId;

  /// Attempts to initialize the platform player and create the texture and load metadata about the video.
  Future<void> _create() async {
    _createStarted = true;
    try {
      _textureId = await _betterPlayerPlatform.create(
        bufferingConfiguration: bufferingConfiguration,
      );
      if (!_creatingCompleter.isCompleted) {
        _creatingCompleter.complete();
      }
    } on Object catch (error, stackTrace) {
      if (!_creatingCompleter.isCompleted) {
        _creatingCompleter.completeError(error, stackTrace);
      }
      _creatingCompleter.future.ignore();
      return;
    }
    if (_isDisposed) {
      return;
    }

    unawaited(_applyLooping());
    unawaited(_applyVolume());

    void eventListener(VideoEvent event) {
      if (_isDisposed) {
        return;
      }
      PlayerLogger.debug(
        message: 'PlayerEngineController: Event received: ${event.eventType}',
      );
      videoEventStreamController.add(event);
      switch (event.eventType) {
        case VideoEventType.initialized:
          value = value.copyWith(duration: event.duration, size: event.size);
          _applyPlayPause();
        case VideoEventType.completed:
          value = value.copyWith(isPlaying: false, position: value.duration);
          _timer?.cancel();
        case VideoEventType.bufferingUpdate:
          value = value.copyWith(buffered: event.buffered);
        case VideoEventType.bufferingStart:
          value = value.copyWith(isBuffering: true);
        case VideoEventType.bufferingEnd:
          if (value.isBuffering) {
            value = value.copyWith(isBuffering: false);
          }

        case VideoEventType.play:
          if (!value.isPlaying) {
            value = value.copyWith(isPlaying: true);
            _startTimer();
          }
        case VideoEventType.pause:
          if (value.isPlaying) {
            value = value.copyWith(isPlaying: false);
            _timer?.cancel();
          }
        case VideoEventType.seek:
          _seekPosition = null;
          if (event.position != null) {
            _updatePosition(event.position);
          }
        case VideoEventType.pipStart:
          value = value.copyWith(isPip: true);
        case VideoEventType.pipStop:
          value = value.copyWith(isPip: false);
        case VideoEventType.changedSize:
          if (event.size != null &&
              event.size!.width > 0 &&
              event.size!.height > 0) {
            value = value.copyWith(size: event.size);
          }
        case VideoEventType.captionUpdate:
        case VideoEventType.unknown:
          break;
      }
    }

    void errorListener(Object object) {
      if (_isDisposed) {
        return;
      }
      if (object is PlatformException) {
        final e = object;
        value = value.copyWith(errorDescription: e.message);
      } else {
        value = value.copyWith(errorDescription: object.toString());
      }
      _timer?.cancel();
      videoEventStreamController.addError(object);
    }

    _eventSubscription = _betterPlayerPlatform
        .videoEventsFor(_textureId)
        .listen(eventListener, onError: errorListener);
  }

  /// Set data source for playing a video from an asset.
  ///
  /// The name of the asset is given by the [dataSource] argument and must not be
  /// null. The [package] argument must be non-null when the asset comes from a
  /// package and null otherwise.
  Future<void> setAssetDataSource(
    String dataSource, {
    String? package,
    bool? showNotification,
    String? title,
    String? author,
    String? imageUrl,
    String? notificationChannelName,
    Duration? overriddenDuration,
    String? activityName,
  }) {
    return _setDataSource(
      DataSource(
        sourceType: DataSourceType.asset,
        asset: dataSource,
        package: package,
        notificationConfiguration: NotificationConfiguration(
          showNotification: showNotification,
          title: title,
          author: author,
          imageUrl: imageUrl,
          notificationChannelName: notificationChannelName,
          activityName: activityName,
        ),
        overriddenDuration: overriddenDuration,
      ),
    );
  }

  /// Set data source for playing a video from obtained from
  /// the network.
  ///
  /// The URI for the video is given by the [dataSource] argument and must not be
  /// null.
  /// **Android only**: The [formatHint] option allows the caller to override
  /// the video format detection code.
  /// ClearKey DRM only supported on Android.
  Future<void> setNetworkDataSource(
    String dataSource, {
    VideoFormat? formatHint,
    Map<String, String?>? headers,
    bool useCache = false,
    int? maxCacheSize,
    int? maxCacheFileSize,
    String? cacheKey,
    bool? showNotification,
    String? title,
    String? author,
    String? imageUrl,
    String? notificationChannelName,
    Duration? overriddenDuration,
    DrmType? drmType,
    String? token,
    String? licenseUrl,
    String? certificateUrl,
    Map<String, String>? drmHeaders,
    String? activityName,
    String? clearKey,
    DrmSecurityLevel? drmSecurityLevel,
    String? videoExtension,
  }) {
    return _setDataSource(
      DataSource(
        sourceType: DataSourceType.network,
        uri: dataSource,
        formatHint: formatHint,
        headers: headers,
        cacheConfiguration: CacheConfiguration(
          useCache: useCache,
          maxCacheSize: maxCacheSize ?? 0,
          maxCacheFileSize: maxCacheFileSize ?? 0,
          key: cacheKey,
        ),
        notificationConfiguration: NotificationConfiguration(
          showNotification: showNotification,
          title: title,
          author: author,
          imageUrl: imageUrl,
          notificationChannelName: notificationChannelName,
          activityName: activityName,
        ),
        overriddenDuration: overriddenDuration,
        drmConfiguration: DrmConfiguration(
          drmType: drmType,
          token: token,
          licenseUrl: licenseUrl,
          certificateUrl: certificateUrl,
          headers: drmHeaders,
          clearKey: clearKey,
          drmSecurityLevel: drmSecurityLevel,
        ),
        videoExtension: videoExtension,
      ),
    );
  }

  /// Set data source for playing a video from a file.
  ///
  /// This will load the file from the file-URI given by:
  /// `'file://$filePath'`.
  Future<void> setFileDataSource(
    String filePath, {
    String? videoExtension,
    bool? showNotification,
    String? title,
    String? author,
    String? imageUrl,
    String? notificationChannelName,
    Duration? overriddenDuration,
    String? activityName,
    DrmType? drmType,
    String? token,
    String? clearKey,
  }) {
    return _setDataSource(
      DataSource(
        sourceType: DataSourceType.file,
        uri: 'file://$filePath',
        videoExtension: videoExtension,
        notificationConfiguration: NotificationConfiguration(
          showNotification: showNotification,
          title: title,
          author: author,
          imageUrl: imageUrl,
          notificationChannelName: notificationChannelName,
          activityName: activityName,
        ),
        overriddenDuration: overriddenDuration,
        drmConfiguration: DrmConfiguration(
          drmType: drmType,
          token: token,
          clearKey: clearKey,
        ),
      ),
    );
  }

  Future<void> _setDataSource(DataSource dataSourceDescription) async {
    if (_isDisposed) {
      return;
    }

    value = VideoPlayerValue(
      duration: null,
      isLooping: value.isLooping,
      volume: value.volume,
    );

    if (_createStarted && !_creatingCompleter.isCompleted) {
      await _creatingCompleter.future;
    }
    if (_isDisposed) {
      return;
    }

    final completer = Completer<void>();
    final subscription = videoEventStreamController.stream.listen(
      (event) {
        if (event.eventType == VideoEventType.initialized &&
            !completer.isCompleted) {
          completer.complete();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      },
      onDone: () {
        if (!completer.isCompleted) {
          completer.completeError(StateError('Stream closed'));
        }
      },
      cancelOnError: true,
    );

    try {
      PlayerLogger.debug(
        message: 'PlayerEngineController: setDataSource platform call starting',
      );
      await BetterPlayerPlatform.instance.setDataSource(
        _textureId,
        dataSourceDescription,
      );
      PlayerLogger.debug(
        message:
            'PlayerEngineController: setDataSource platform call finished, waiting for init event',
      );
      await completer.future;
      PlayerLogger.debug(
        message: 'PlayerEngineController: setDataSource init event received',
      );
    } finally {
      await subscription.cancel();
    }
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    _timer?.cancel();
    if (_createStarted) {
      try {
        await _creatingCompleter.future;
      } on Object catch (_) {
        // Platform create failed; proceed with cleanup.
      }
    }
    value = VideoPlayerValue.uninitialized();
    await _eventSubscription?.cancel();
    if (_textureId != null) {
      await _betterPlayerPlatform.dispose(_textureId);
    }
    await videoEventStreamController.close();
    super.dispose();
  }

  /// Starts playing the video.
  ///
  /// This method returns a future that completes as soon as the "play" command
  /// has been sent to the platform, not when playback itself is totally
  /// finished.
  Future<void> play() async {
    if (_isDisposed) {
      return;
    }
    value = value.copyWith(isPlaying: true);
    await _applyPlayPause();
  }

  /// Sets whether or not the video should loop after playing once. See also
  /// [VideoPlayerValue.isLooping].
  Future<void> setLooping(bool looping) async {
    if (_isDisposed) {
      return;
    }
    value = value.copyWith(isLooping: looping);
    await _applyLooping();
  }

  /// Pauses the video.
  Future<void> pause() async {
    if (_isDisposed) {
      return;
    }
    value = value.copyWith(isPlaying: false);
    await _applyPlayPause();
  }

  Future<void> _applyLooping() async {
    if (!_created || _isDisposed) {
      return;
    }
    await _betterPlayerPlatform.setLooping(_textureId, value.isLooping);
  }

  Future<void> _applyPlayPause() async {
    if (!_created || _isDisposed) {
      return;
    }
    _timer?.cancel();
    if (value.isPlaying) {
      await _betterPlayerPlatform.play(_textureId);
      _startTimer();
    } else {
      await _betterPlayerPlatform.pause(_textureId);
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 300), (timer) async {
      if (_isDisposed) {
        return;
      }
      final newPosition = await position;
      final newAbsolutePosition = await absolutePosition;
      if (_isDisposed) {
        return;
      }
      if (_seekPosition != null && newPosition != null) {
        final difference =
            newPosition.inMilliseconds - _seekPosition!.inMilliseconds;
        if (difference >= 0) {
          _seekPosition = null;
        }
      }
      _updatePosition(newPosition, absolutePosition: newAbsolutePosition);
    });
  }

  Future<void> _applyVolume() async {
    if (!_created || _isDisposed) {
      return;
    }
    await _betterPlayerPlatform.setVolume(_textureId, value.volume);
  }

  Future<void> _applySpeed() async {
    if (!_created || _isDisposed) {
      return;
    }
    await _betterPlayerPlatform.setSpeed(_textureId, value.speed);
  }

  /// The position in the current video.
  Future<Duration?> get position async {
    if (!value.initialized || _isDisposed) {
      return null;
    }
    return _betterPlayerPlatform.getPosition(_textureId);
  }

  /// The absolute position in the current video stream
  /// (i.e. EXT-X-PROGRAM-DATE-TIME in HLS).
  Future<DateTime?> get absolutePosition async {
    if (!value.initialized || _isDisposed) {
      return null;
    }
    return _betterPlayerPlatform.getAbsolutePosition(_textureId);
  }

  /// Sets the video's current timestamp to be at [position]. The next
  /// time the video is played it will resume from the given [position].
  ///
  /// If [position] is outside of the video's full range it will be automatically
  /// and silently clamped.
  Future<void> seekTo(Duration? position) async {
    _timer?.cancel();
    if (_isDisposed) {
      return;
    }

    var positionToSeek = position;
    if (value.duration != null && position != null) {
      if (position > value.duration!) {
        positionToSeek = value.duration;
      }
    }
    if (position != null && position < Duration.zero) {
      positionToSeek = Duration.zero;
    }
    _seekPosition = positionToSeek;

    await _betterPlayerPlatform.seekTo(_textureId, positionToSeek);
    _updatePosition(positionToSeek);

    // Restart position polling if already playing. Native iOS seekTo resumes
    // playback via its own completion handler, so we only restart the Dart
    // polling timer here rather than calling platform play().
    if (value.isPlaying && !_isDisposed) {
      _startTimer();
    }
  }

  /// Sets the audio volume of this player.
  ///
  /// [volume] indicates a value between 0.0 (silent) and 1.0 (full volume) on a
  /// linear scale.
  Future<void> setVolume(double volume) async {
    if (_isDisposed) {
      return;
    }
    value = value.copyWith(volume: volume.clamp(0.0, 1.0));
    await _applyVolume();
  }

  /// Sets the speed of this player.
  ///
  /// [speed] indicates a value between 0.0 and 2.0 on a linear scale.
  Future<void> setSpeed(double speed) async {
    if (_isDisposed) {
      return;
    }
    final previousSpeed = value.speed;
    try {
      value = value.copyWith(speed: speed);
      await _applySpeed();
    } catch (exception) {
      if (!_isDisposed) {
        value = value.copyWith(speed: previousSpeed);
      }
      rethrow;
    }
  }

  /// Sets the video track parameters of this player.
  ///
  /// [width] specifies width of the selected track
  /// [height] specifies height of the selected track
  /// [bitrate] specifies bitrate of the selected track
  Future<void> setTrackParameters({
    int? width,
    int? height,
    int? bitrate,
  }) async {
    await _betterPlayerPlatform.setTrackParameters(
      _textureId,
      width,
      height,
      bitrate,
    );
  }

  Future<void> enablePictureInPicture({
    double? top,
    double? left,
    double? width,
    double? height,
  }) async {
    await _betterPlayerPlatform.enablePictureInPicture(
      textureId,
      top,
      left,
      width,
      height,
    );
    if (!_isDisposed && defaultTargetPlatform == TargetPlatform.android) {
      value = value.copyWith(isPip: true);
    }
  }

  Future<void> disablePictureInPicture() async {
    await _betterPlayerPlatform.disablePictureInPicture(textureId);
    if (!_isDisposed && defaultTargetPlatform == TargetPlatform.android) {
      value = value.copyWith(isPip: false);
    }
  }

  void _updatePosition(Duration? position, {DateTime? absolutePosition}) {
    if (_isDisposed) {
      return;
    }
    value = value.copyWith(position: _seekPosition ?? position);
    if (_seekPosition == null) {
      value = value.copyWith(absolutePosition: absolutePosition);
    }
  }

  Future<bool?> isPictureInPictureSupported() async {
    if (_textureId == null) {
      return false;
    }
    return _betterPlayerPlatform.isPictureInPictureSupported(_textureId);
  }

  void refresh() {
    if (_isDisposed) {
      return;
    }
    value = value.copyWith();
  }

  Future<List<Map<String, dynamic>>> getAudioTracks() {
    return _betterPlayerPlatform.getAudioTracks(_textureId);
  }

  void setAudioTrack(String? name, int? index) {
    _betterPlayerPlatform.setAudioTrack(_textureId, name, index);
  }

  void setTextTrack(String? name, int? index) {
    _betterPlayerPlatform.setTextTrack(_textureId, name, index);
  }

  void setMixWithOthers(bool mixWithOthers) {
    _betterPlayerPlatform.setMixWithOthers(_textureId, mixWithOthers);
  }

  static Future<void> clearCache() async {
    return _betterPlayerPlatform.clearCache();
  }

  static Stream<PreCacheProgress> get preCacheProgressStream =>
      _betterPlayerPlatform.preCacheProgressStream;

  static Future<void> preCache(DataSource dataSource, int preCacheSize) async {
    return _betterPlayerPlatform.preCache(dataSource, preCacheSize);
  }

  static Future<void> stopPreCache(String url, String? cacheKey) async {
    return _betterPlayerPlatform.stopPreCache(url, cacheKey);
  }

  static Stream<DownloadProgress> get downloadProgressStream =>
      _betterPlayerPlatform.downloadProgressStream;

  /// Sets the receiver of the download state changes.
  ///
  /// Pass `null` to stop the calls. [downloadProgressStream] keeps its
  /// subscribers.
  static void setDownloadCallback(BetterPlayerDownloadCallback? callback) {
    _betterPlayerPlatform.setDownloadCallback(callback);
  }

  static Future<void> startDownload(
    DataSource dataSource, {
    int? maxVideoHeight,
  }) {
    return _betterPlayerPlatform.startDownload(
      dataSource,
      maxVideoHeight: maxVideoHeight,
    );
  }

  static Future<void> stopDownload(String url) {
    return _betterPlayerPlatform.stopDownload(url);
  }

  static Future<void> deleteDownload(String url) {
    return _betterPlayerPlatform.deleteDownload(url);
  }
}
