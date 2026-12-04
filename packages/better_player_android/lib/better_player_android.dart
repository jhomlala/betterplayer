import 'dart:async';
import 'dart:convert';

// Internal setters bind to JNI companion properties without requiring getters.
// ignore_for_file: avoid_setters_without_getters

import 'package:better_player_android/src/better_player_android_jni.g.dart';
import 'package:better_player_platform_interface/better_player_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:jni/jni.dart';
import 'package:jni_flutter/jni_flutter.dart';

class BetterPlayerAndroid extends BetterPlayerPlatform {
  /// Registers this class as the default instance of [BetterPlayerPlatform].
  static void registerWith() {
    BetterPlayerPlatform.instance = BetterPlayerAndroid();
  }

  @override
  Future<void> setupLogCallback(
    void Function({required int levelIndex, required String message})? callback,
  ) async {
    if (callback == null) {
      BetterPlayerApi.Companion.logCallback = null;
      return;
    }
    final jniCallback = BetterPlayerLogCallback.implement(
      $BetterPlayerLogCallback(
        onLog: (level, message) {
          callback(levelIndex: level, message: message.toDartString());
        },
        onLog$async: true,
      ),
    );
    BetterPlayerApi.Companion.logCallback = jniCallback;
  }

  @visibleForTesting
  String? Function(JString? str) jStringConverter = (str) =>
      str?.toDartString();

  final Map<int, BetterPlayerWrapper> _players = {};
  final Map<int, StreamController<VideoEvent>> _eventControllers = {};
  final Map<int, dynamic> _callbacks = {};

  @override
  Future<void> dispose(int? textureId) async {
    if (textureId == null) return;
    final player = _players[textureId];
    if (player is NativeBetterPlayerWrapper) {
      player.internalPlayer.disposeRemoteNotifications();
    }
    _players[textureId]?.dispose();
    _players[textureId]?.release();
    _players.remove(textureId);

    try {
      final callback = _callbacks[textureId];
      if (callback is JObject) {
        callback.release();
      }
    } on Object {
      // Ignored.
    }
    _callbacks.remove(textureId);

    unawaited(_eventControllers[textureId]?.close());
    _eventControllers.remove(textureId);
  }

  @override
  Future<int?> create({BufferingConfiguration? bufferingConfiguration}) async {
    final tempController = StreamController<VideoEvent>.broadcast();

    void addEvent(VideoEvent event) {
      if (!tempController.isClosed) {
        tempController.add(event);
      }
    }

    final callback = buildCallback(
      $BetterPlayerCallback(
        onInitialized: (durationMs, width, height, key) {
          if (tempController.isClosed) return;
          addEvent(
            VideoEvent(
              eventType: VideoEventType.initialized,
              key: key?.toDartString(),
              duration: Duration(milliseconds: durationMs),
              size: Size(width.toDouble(), height.toDouble()),
            ),
          );
        },
        onInitialized$async: true,
        onCompleted: (key) {
          if (tempController.isClosed) return;
          addEvent(
            VideoEvent(
              eventType: VideoEventType.completed,
              key: key?.toDartString(),
            ),
          );
        },
        onCompleted$async: true,
        onPlay: () {
          addEvent(const VideoEvent(eventType: VideoEventType.play, key: null));
        },
        onPlay$async: true,
        onPause: () {
          addEvent(
            const VideoEvent(eventType: VideoEventType.pause, key: null),
          );
        },
        onPause$async: true,
        onSeek: (positionMs) {
          addEvent(
            VideoEvent(
              eventType: VideoEventType.seek,
              key: null,
              position: Duration(milliseconds: positionMs),
            ),
          );
        },
        onSeek$async: true,
        onBufferingStart: () {
          addEvent(
            const VideoEvent(
              eventType: VideoEventType.bufferingStart,
              key: null,
            ),
          );
        },
        onBufferingStart$async: true,
        onBufferingEnd: () {
          addEvent(
            const VideoEvent(eventType: VideoEventType.bufferingEnd, key: null),
          );
        },
        onBufferingEnd$async: true,
        onBufferingUpdate: (bufferedMs) {
          addEvent(
            VideoEvent(
              eventType: VideoEventType.bufferingUpdate,
              key: null,
              buffered: [
                DurationRange(
                  Duration.zero,
                  Duration(milliseconds: bufferedMs),
                ),
              ],
            ),
          );
        },
        onBufferingUpdate$async: true,
        onPipStart: () {
          addEvent(
            const VideoEvent(eventType: VideoEventType.pipStart, key: null),
          );
        },
        onPipStart$async: true,
        onPipStop: () {
          addEvent(
            const VideoEvent(eventType: VideoEventType.pipStop, key: null),
          );
        },
        onPipStop$async: true,
        onChangedSize: (width, height, key) {
          if (tempController.isClosed) return;
          addEvent(
            VideoEvent(
              eventType: VideoEventType.changedSize,
              key: key?.toDartString(),
              size: Size(width.toDouble(), height.toDouble()),
            ),
          );
        },
        onChangedSize$async: true,
        onError: (errorCode, errorMessage, errorDetails) {
          if (tempController.isClosed) return;
          tempController.addError(
            PlatformException(
              code: errorCode.toDartString(),
              message: errorMessage.toDartString(),
              details: errorDetails.toDartString(),
            ),
          );
        },
        onError$async: true,
        onCues: (list) {},
        onCues$async: true,
        onCuesJson: (cuesJson) {
          if (tempController.isClosed) return;
          final jsonStr = jStringConverter(cuesJson);
          if (jsonStr == null) return;
          try {
            final dynamic decoded = jsonDecode(jsonStr);
            if (decoded is List) {
              final cues = decoded.map((e) => e.toString()).toList();
              addEvent(
                VideoEvent(
                  eventType: VideoEventType.captionUpdate,
                  key: null,
                  captions: cues,
                ),
              );
            }
          } on Object {
            // Ignored.
          }
        },
        onCuesJson$async: true,
      ),
    );

    final player = createJniPlayer(callback);
    if (player == null) {
      await tempController.close();
      return null;
    }

    final textureId = getTextureIdFromPlayer(player);
    _players[textureId] = createWrapper(player);
    _callbacks[textureId] = callback;
    _eventControllers[textureId] = tempController;

    return textureId;
  }

  @override
  Future<void> setDataSource(int? textureId, DataSource dataSource) async {
    final player = _players[textureId];
    if (player == null) return;

    final drmSecurityLevel = _mapDrmSecurityLevel(
      dataSource.drmConfiguration?.drmSecurityLevel,
    );

    player.setDataSource(
      dataSource.key,
      dataSource.uri ?? dataSource.asset ?? '',
      dataSource.rawFormalHint,
      dataSource.headers?.map((k, v) => MapEntry(k, v?.toString() ?? '')),
      dataSource.cacheConfiguration?.useCache ?? false,
      dataSource.cacheConfiguration?.maxCacheSize ?? 0,
      dataSource.cacheConfiguration?.maxCacheFileSize ?? 0,
      dataSource.overriddenDuration?.inMilliseconds ?? 0,
      dataSource.drmConfiguration?.licenseUrl,
      dataSource.drmConfiguration?.headers,
      dataSource.cacheConfiguration?.key,
      dataSource.drmConfiguration?.clearKey,
      drmSecurityLevel,
    );

    final notificationConfig = dataSource.notificationConfiguration;
    if (notificationConfig?.showNotification == true) {
      final playerWrapper = player as NativeBetterPlayerWrapper;
      playerWrapper.internalPlayer.setupPlayerNotification(
        androidApplicationContext as Context,
        (notificationConfig?.title ?? '').toJString(),
        notificationConfig?.author?.toJString(),
        notificationConfig?.imageUrl?.toJString(),
        notificationConfig?.notificationChannelName?.toJString(),
        (notificationConfig?.activityName ?? 'MainActivity').toJString(),
      );
    }
  }

  @override
  Future<void> setAndroidMatchFrameRate(
    int? textureId,
    bool matchFrameRate,
  ) async {
    _players[textureId]?.setMatchFrameRate(matchFrameRate);
  }

  @override
  Future<void> setLooping(int? textureId, bool looping) async {
    _players[textureId]?.looping = looping;
  }

  @override
  Future<void> play(int? textureId) async {
    _players[textureId]?.play();
  }

  @override
  Future<void> pause(int? textureId) async {
    _players[textureId]?.pause();
  }

  @override
  Future<void> setVolume(int? textureId, double volume) async {
    _players[textureId]?.volume = volume;
  }

  @override
  Future<void> setSpeed(int? textureId, double speed) async {
    _players[textureId]?.speed = speed;
  }

  @override
  Future<void> seekTo(int? textureId, Duration? position) async {
    _players[textureId]?.seekTo(position?.inMilliseconds ?? 0);
  }

  @override
  Future<Duration> getPosition(int? textureId) async {
    final player = _players[textureId];
    if (player == null) {
      return Duration.zero;
    }
    player.sendBufferingUpdate(isFromBufferingStart: false);
    final pos = player.position;
    return Duration(milliseconds: pos);
  }

  static const int _maxMillisecondsSinceEpoch = 8640000000000000;

  @override
  Future<DateTime?> getAbsolutePosition(int? textureId) async {
    final pos = _players[textureId]?.absolutePosition ?? 0;
    if (pos <= 0 || pos > _maxMillisecondsSinceEpoch) return null;
    return DateTime.fromMillisecondsSinceEpoch(pos);
  }

  BetterPlayerPreCacheCallback? _preCacheCallback;
  bool _preCacheCallbackConfigured = false;

  @visibleForTesting
  void ensurePreCacheCallbackConfigured() {
    if (_preCacheCallbackConfigured) {
      return;
    }
    _preCacheCallbackConfigured = true;
    _preCacheCallback = BetterPlayerPreCacheCallback.implement(
      $BetterPlayerPreCacheCallback(
        onProgress: (url, cacheKey, progress, bytesDownloaded, totalBytes) {
          emitPreCacheProgress(
            PreCacheProgress(
              url: url.toDartString(),
              progress: progress,
              bytesDownloaded: bytesDownloaded,
              totalBytes: totalBytes,
              cacheKey: cacheKey?.toDartString(),
            ),
          );
        },
        onProgress$async: true,
      ),
    );
    BetterPlayerApi.Companion.preCacheCallback = _preCacheCallback;
  }

  static const int _defaultMaxCacheSize = 100 * 1024 * 1024;
  static const int _defaultMaxCacheFileSize = 10 * 1024 * 1024;

  @override
  Future<void> preCache(
    DataSource dataSource,
    int preCacheSize, {
    void Function(PreCacheProgress progress)? onProgress,
  }) async {
    ensurePreCacheCallbackConfigured();
    final rawMaxCacheSize = dataSource.cacheConfiguration?.maxCacheSize ?? 0;
    final rawMaxCacheFileSize =
        dataSource.cacheConfiguration?.maxCacheFileSize ?? 0;
    final maxCacheSize = rawMaxCacheSize > 0
        ? rawMaxCacheSize
        : _defaultMaxCacheSize;
    final maxCacheFileSize = rawMaxCacheFileSize > 0
        ? rawMaxCacheFileSize
        : _defaultMaxCacheFileSize;
    jniPreCache(
      dataSource.uri ?? dataSource.asset ?? '',
      preCacheSize,
      maxCacheSize,
      maxCacheFileSize,
      dataSource.headers?.map((k, v) => MapEntry(k, v?.toString())),
      dataSource.cacheConfiguration?.key,
    );
  }

  @override
  Future<void> stopPreCache(String url, String? cacheKey) async {
    jniStopPreCache(url);
  }

  @override
  Future<void> clearCache() async {
    jniClearCache();
  }

  static const MethodChannel _channel = MethodChannel('better_player_android');

  bool _downloadHandlerConfigured = false;

  @visibleForTesting
  void ensureDownloadHandlerConfigured() {
    if (_downloadHandlerConfigured) {
      return;
    }
    _downloadHandlerConfigured = true;
    _channel.setMethodCallHandler(_handleDownloadCall);
  }

  Future<void> _handleDownloadCall(MethodCall call) async {
    if (call.method != 'downloadProgress') {
      return;
    }
    final arguments = call.arguments as Map<Object?, Object?>;
    emitDownloadProgress(
      DownloadProgress(
        url: arguments['url'] as String? ?? '',
        state: _downloadStateOf(arguments['state'] as int? ?? 0),
        bytesDownloaded: arguments['bytesDownloaded'] as int? ?? 0,
        totalBytes: _knownLength(arguments['totalBytes'] as int?),
        error: arguments['error'] as String?,
      ),
    );
  }

  static int _knownLength(int? value) {
    if (value == null || value < 0) {
      return 0;
    }
    return value;
  }

  /// Maps a Media3 `Download.STATE_*` value to [DownloadState].
  static DownloadState _downloadStateOf(int state) {
    switch (state) {
      case 1:
        return DownloadState.paused;
      case 2:
        return DownloadState.downloading;
      case 3:
        return DownloadState.completed;
      case 4:
        return DownloadState.failed;
      default:
        return DownloadState.queued;
    }
  }

  @override
  Future<void> startDownload(
    DataSource dataSource, {
    int? maxVideoHeight,
  }) async {
    ensureDownloadHandlerConfigured();
    await _channel.invokeMethod<bool>('startDownload', <String, Object?>{
      'url': dataSource.uri ?? '',
      'headers': dataSource.headers,
      'maxVideoHeight': maxVideoHeight,
    });
  }

  @override
  Future<void> stopDownload(String url) async {
    await _channel.invokeMethod<bool>('stopDownload', <String, Object?>{
      'url': url,
    });
  }

  @override
  Future<void> deleteDownload(String url) async {
    await _channel.invokeMethod<bool>('deleteDownload', <String, Object?>{
      'url': url,
    });
  }

  @override
  Future<void> setScreenCaptureProtection({required bool enabled}) async {
    try {
      await _channel.invokeMethod<void>('setScreenCaptureProtection', {
        'enabled': enabled,
      });
    } on PlatformException catch (_) {}
  }

  @override
  Future<void> setTrackParameters(
    int? textureId,
    int? width,
    int? height,
    int? bitrate,
  ) async {
    _players[textureId]?.setTrackParameters(
      width ?? 0,
      height ?? 0,
      bitrate ?? 0,
    );
  }

  @override
  Future<List<Map<String, dynamic>>> getAudioTracks(int? textureId) async {
    if (textureId == null) return const <Map<String, dynamic>>[];
    final player = _players[textureId];
    if (player == null) return const <Map<String, dynamic>>[];
    final jsonStr = player.getAudioTracksJson();
    try {
      final decoded = jsonDecode(jsonStr) as List<dynamic>;
      return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on Object catch (_) {
      return const <Map<String, dynamic>>[];
    }
  }

  @override
  Future<void> setAudioTrack(int? textureId, String? name, int? index) async {
    _players[textureId]?.setAudioTrack(name ?? '', index ?? 0);
  }

  @override
  Future<void> setTextTrack(int? textureId, String? name, int? index) async {
    _players[textureId]?.setTextTrack(name ?? '', index ?? 0);
  }

  @override
  Future<void> setMixWithOthers(int? textureId, bool mixWithOthers) async {
    _players[textureId]?.mixWithOthers = mixWithOthers;
  }

  @override
  Future<bool?> isPictureInPictureSupported(int? textureId) async {
    try {
      return BetterPlayer.Companion.isPictureInPictureSupported(
        androidApplicationContext as Context,
      );
    } on Object {
      return false;
    }
  }

  @override
  Future<void> enablePictureInPicture(
    int? textureId,
    double? top,
    double? left,
    double? width,
    double? height,
  ) async {
    BetterPlayer.Companion.enablePictureInPicture(
      androidApplicationContext as Context,
    );
  }

  @override
  Future<void> disablePictureInPicture(int? textureId) async {
    BetterPlayer.Companion.disablePictureInPicture(
      androidApplicationContext as Context,
    );
  }

  @override
  Stream<VideoEvent> videoEventsFor(int? textureId) {
    return _eventControllers[textureId]?.stream ?? const Stream.empty();
  }

  @override
  Widget buildView(int? textureId) {
    return Texture(textureId: textureId!);
  }

  @visibleForTesting
  dynamic buildCallback(dynamic impl) {
    return BetterPlayerCallback.implement(impl as $BetterPlayerCallback);
  }

  @visibleForTesting
  dynamic createJniPlayer(dynamic callback) {
    return BetterPlayerApi.Companion.createPlayer(
      androidApplicationContext as Context,
      callback as BetterPlayerCallback,
    );
  }

  @visibleForTesting
  BetterPlayerWrapper createWrapper(dynamic player) {
    return NativeBetterPlayerWrapper(player as BetterPlayer);
  }

  @visibleForTesting
  int getTextureIdFromPlayer(dynamic player) {
    return (player as BetterPlayer).textureId;
  }

  @visibleForTesting
  void jniPreCache(
    String dataSource,
    int preCacheSize,
    int maxCacheSize,
    int maxCacheFileSize,
    Map<String, String?>? headers,
    String? cacheKey,
  ) {
    final headersMap = (JHashMap() as JObject) as JMap<JString, JString?>;
    headers?.forEach((k, v) {
      headersMap.put(k.toJString(), v?.toJString());
    });

    BetterPlayer.Companion.preCache(
      androidApplicationContext as Context,
      dataSource.toJString(),
      preCacheSize,
      maxCacheSize,
      maxCacheFileSize,
      headersMap,
      cacheKey?.toJString(),
    );
  }

  @visibleForTesting
  void jniStopPreCache(String url) {
    BetterPlayer.Companion.stopPreCache(
      androidApplicationContext as Context,
      url.toJString(),
    );
  }

  @visibleForTesting
  void jniClearCache() {
    BetterPlayer.Companion.clearCache(androidApplicationContext as Context);
  }

  String? _mapDrmSecurityLevel(DrmSecurityLevel? level) {
    if (level == null) return null;
    switch (level) {
      case DrmSecurityLevel.l1:
        return 'L1';
      case DrmSecurityLevel.l3:
        return 'L3';
      case DrmSecurityLevel.swSecureCrypto:
      case DrmSecurityLevel.swSecureDecode:
      case DrmSecurityLevel.hwSecureCrypto:
      case DrmSecurityLevel.hwSecureDecode:
      case DrmSecurityLevel.hwSecureAll:
        throw UnsupportedError(
          'BetterPlayer: DrmSecurityLevel.${level.name} is only supported on Web platform.',
        );
    }
  }
}

abstract class BetterPlayerWrapper {
  void dispose();
  void release();
  void setDataSource(
    String key,
    String dataSource,
    String? formatHint,
    Map<String, String>? headers,
    bool useCache,
    int maxCacheSize,
    int maxCacheFileSize,
    int overriddenDuration,
    String? licenseUrl,
    Map<String, String>? drmHeaders,
    String? cacheKey,
    String? clearKey,
    String? drmSecurityLevel,
  );
  void setTrackParameters(int width, int height, int bitrate);
  void setAudioTrack(String name, int index);
  String getAudioTracksJson();
  void setTextTrack(String name, int index);
  set mixWithOthers(bool mixWithOthers);
  void play();
  void pause();
  set looping(bool looping);
  set volume(double volume);
  set speed(double speed);
  void seekTo(int positionMs);
  int get position;
  int get absolutePosition;
  void sendBufferingUpdate({required bool isFromBufferingStart});
  void setMatchFrameRate(bool matchFrameRate);
}

class NativeBetterPlayerWrapper implements BetterPlayerWrapper {
  NativeBetterPlayerWrapper(this._player);

  final BetterPlayer _player;

  BetterPlayer get internalPlayer => _player;

  @override
  void dispose() => _player.dispose();

  @override
  void release() => _player.release();

  @override
  void setDataSource(
    String key,
    String dataSource,
    String? formatHint,
    Map<String, String>? headers,
    bool useCache,
    int maxCacheSize,
    int maxCacheFileSize,
    int overriddenDuration,
    String? licenseUrl,
    Map<String, String>? drmHeaders,
    String? cacheKey,
    String? clearKey,
    String? drmSecurityLevel,
  ) {
    // Convert headers to JMap
    JMap<JString, JString>? headersMap;
    if (headers != null) {
      headersMap = (JHashMap() as JObject) as JMap<JString, JString>;
      headers.forEach((k, v) {
        headersMap!.put(k.toJString(), v.toJString());
      });
    }

    JMap<JString, JString>? drmHeadersMap;
    if (drmHeaders != null) {
      drmHeadersMap = (JHashMap() as JObject) as JMap<JString, JString>;
      drmHeaders.forEach((k, v) {
        drmHeadersMap!.put(k.toJString(), v.toJString());
      });
    }

    _player.setDataSource(
      androidApplicationContext as Context,
      key.toJString(),
      dataSource.toJString(),
      formatHint?.toJString(),
      headersMap,
      useCache,
      maxCacheSize,
      maxCacheFileSize,
      overriddenDuration,
      licenseUrl?.toJString(),
      drmHeadersMap,
      cacheKey?.toJString(),
      clearKey?.toJString(),
      drmSecurityLevel?.toJString(),
    );
  }

  @override
  void setTrackParameters(int width, int height, int bitrate) =>
      _player.setTrackParameters(width, height, bitrate);

  @override
  void setAudioTrack(String name, int index) =>
      _player.setAudioTrack(name.toJString(), index);

  @override
  String getAudioTracksJson() => _player.audioTracksJson.toDartString();

  @override
  void setTextTrack(String name, int index) {
    _player.setTextTrack(name.toJString(), index);
  }

  @override
  set mixWithOthers(bool mixWithOthers) =>
      _player.mixWithOthers = mixWithOthers;

  @override
  void play() => _player.play();

  @override
  void pause() => _player.pause();

  @override
  set looping(bool looping) => _player.looping = looping;

  @override
  set volume(double volume) => _player.volume = volume;

  @override
  set speed(double speed) => _player.speed = speed;

  @override
  void seekTo(int positionMs) => _player.seekTo(positionMs);

  @override
  int get position => _player.position;

  @override
  int get absolutePosition => _player.absolutePosition;

  @override
  void sendBufferingUpdate({required bool isFromBufferingStart}) =>
      _player.sendBufferingUpdate(isFromBufferingStart);

  @override
  void setMatchFrameRate(bool matchFrameRate) {
    _player.matchFrameRate = matchFrameRate;
  }
}
