package pl.hasoft.better_player

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Surface
import androidx.annotation.OptIn
import androidx.lifecycle.Observer
import androidx.media3.common.*
import androidx.media3.common.text.CueGroup
import androidx.media3.common.util.UnstableApi
import androidx.media3.common.util.Util
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.LoadControl
import androidx.media3.exoplayer.dash.DashMediaSource
import androidx.media3.exoplayer.dash.DefaultDashChunkSource
import androidx.media3.exoplayer.drm.*
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.exoplayer.source.ClippingMediaSource
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.smoothstreaming.DefaultSsChunkSource
import androidx.media3.exoplayer.smoothstreaming.SsMediaSource
import androidx.media3.exoplayer.rtsp.RtspMediaSource
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.session.MediaSession
import androidx.media3.session.SessionToken
import androidx.media3.ui.PlayerNotificationManager
import androidx.media3.ui.PlayerNotificationManager.BitmapCallback
import androidx.media3.ui.PlayerNotificationManager.MediaDescriptionAdapter
import androidx.work.Data
import androidx.work.OneTimeWorkRequest
import androidx.work.WorkInfo
import androidx.work.WorkManager
import pl.hasoft.better_player.DataSourceUtils.getDataSourceFactory
import pl.hasoft.better_player.DataSourceUtils.getUserAgent
import pl.hasoft.better_player.DataSourceUtils.isHTTP
import pl.hasoft.better_player.download.PlayerDownloadPlayback
import io.flutter.view.TextureRegistry.SurfaceTextureEntry
import java.io.File
import java.util.*
import kotlin.math.max
import kotlin.math.min

import androidx.annotation.Keep
import org.json.JSONArray
import org.json.JSONObject

@Keep
@UnstableApi
class BetterPlayer(
    context: Context,
    val textureEntry: SurfaceTextureEntry,
    val callback: BetterPlayerCallback,
    customDefaultLoadControl: CustomDefaultLoadControl? = null,
) {
    
    private val mainHandler = Handler(Looper.getMainLooper())
    private fun runOnMainThread(action: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            action()
        } else {
            mainHandler.post(action)
        }
    }

    private val exoPlayer: ExoPlayer?
    private val trackSelector: DefaultTrackSelector = DefaultTrackSelector(context)
    private val loadControl: LoadControl
    private var isInitialized = false
    private var isInitializedSent = false
    private var surface: Surface? = null
    private var key: String? = null
    private var playerNotificationManager: PlayerNotificationManager? = null
    private var bitmap: Bitmap? = null
    private var mediaSession: MediaSession? = null
    private var drmSessionManager: DrmSessionManager? = null
    private val workManager: WorkManager
    private val workerObserverMap: HashMap<UUID, Observer<WorkInfo?>>
    private val playerLoadControl: CustomDefaultLoadControl =
        customDefaultLoadControl ?: CustomDefaultLoadControl()
    private var lastSendBufferedPosition = 0L

    init {
        val loadBuilder = DefaultLoadControl.Builder()
        loadBuilder.setBufferDurationsMs(
            playerLoadControl.minBufferMs,
            playerLoadControl.maxBufferMs,
            playerLoadControl.bufferForPlaybackMs,
            playerLoadControl.bufferForPlaybackAfterRebufferMs
        )
        loadControl = loadBuilder.build()
        exoPlayer = ExoPlayer.Builder(context)
            .setTrackSelector(trackSelector)
            .setLoadControl(loadControl)
            .build()
        workManager = WorkManager.getInstance(context)
        workerObserverMap = HashMap()
        setupVideoPlayer(textureEntry)
    }

    @Keep
    fun getTextureId(): Long {
        return textureEntry.id()
    }

    @Keep
    fun setMatchFrameRate(match: Boolean) {
        if (match) {
            exoPlayer?.setVideoChangeFrameRateStrategy(C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_ONLY_IF_SEAMLESS)
        } else {
            exoPlayer?.setVideoChangeFrameRateStrategy(C.VIDEO_CHANGE_FRAME_RATE_STRATEGY_OFF)
        }
    }

    @Keep
    fun setDataSource(
        context: Context,
        key: String?,
        dataSource: String?,
        formatHint: String?,
        headers: Map<String, String>?,
        useCache: Boolean,
        maxCacheSize: Long,
        maxCacheFileSize: Long,
        overriddenDuration: Long,
        licenseUrl: String?,
        drmHeaders: Map<String, String>?,
        cacheKey: String?,
        clearKey: String?,
        drmSecurityLevel: String?
    ) {
        BetterPlayerApi.log(1, "setDataSource: $dataSource")
        disposeRemoteNotifications()
        this.key = key
        isInitialized = false
        isInitializedSent = false
        val uri = Uri.parse(dataSource)
        var dataSourceFactory: DataSource.Factory?
        val userAgent = getUserAgent(headers)
        if (licenseUrl != null && licenseUrl.isNotEmpty()) {
            val drmDataSourceFactory = DefaultHttpDataSource.Factory()
                .setAllowCrossProtocolRedirects(true)
                .apply {
                    if (userAgent != null) {
                        setUserAgent(userAgent)
                    }
                }
            val httpMediaDrmCallback =
                HttpMediaDrmCallback(licenseUrl, drmDataSourceFactory)
            if (drmHeaders != null) {
                for ((drmKey, drmValue) in drmHeaders) {
                    httpMediaDrmCallback.setKeyRequestProperty(drmKey, drmValue)
                }
            }
            if (Util.SDK_INT < 18) {
                drmSessionManager = null
            } else {
                val drmSchemeUuid = Util.getDrmUuid("widevine")
                if (drmSchemeUuid != null) {
                    drmSessionManager = DefaultDrmSessionManager.Builder()
                        .setUuidAndExoMediaDrmProvider(
                            drmSchemeUuid
                        ) { uuid: UUID? ->
                            try {
                                val mediaDrm = FrameworkMediaDrm.newInstance(uuid!!)
                                if (!drmSecurityLevel.isNullOrEmpty()) {
                                    try {
                                        BetterPlayerApi.log(1, "DRM Security level: $drmSecurityLevel")
                                        mediaDrm.setPropertyString("securityLevel", drmSecurityLevel)
                                    } catch (e: Exception) {
                                        BetterPlayerApi.log(
                                            2,
                                            "Failed to set DRM securityLevel to $drmSecurityLevel: ${e.message}"
                                        )
                                    }
                                }
                                return@setUuidAndExoMediaDrmProvider mediaDrm
                            } catch (e: Exception) {
                                return@setUuidAndExoMediaDrmProvider DummyExoMediaDrm()
                            }
                        }
                        .setMultiSession(true)
                        .build(httpMediaDrmCallback)
                }
            }
        } else if (clearKey != null && clearKey.isNotEmpty()) {
            drmSessionManager = if (Util.SDK_INT < 18) {
                null
            } else {
                DefaultDrmSessionManager.Builder()
                    .setUuidAndExoMediaDrmProvider(
                        C.CLEARKEY_UUID,
                        FrameworkMediaDrm.DEFAULT_PROVIDER
                    ).build(LocalMediaDrmCallback(clearKey.toByteArray()))
            }
        } else {
            drmSessionManager = null
        }
        if (isHTTP(uri)) {
            dataSourceFactory = getDataSourceFactory(userAgent, headers)
            if (PlayerDownloadPlayback.isDownloaded(context, uri.toString())) {
                dataSourceFactory = PlayerDownloadPlayback.wrap(context, dataSourceFactory)
            } else if (useCache && maxCacheSize > 0 && maxCacheFileSize > 0) {
                dataSourceFactory = CacheDataSourceFactory(
                    context,
                    maxCacheSize,
                    maxCacheFileSize,
                    dataSourceFactory
                )
            }
        } else {
            dataSourceFactory = DefaultDataSource.Factory(context)
        }
        val mediaSource = buildMediaSource(uri, dataSourceFactory, formatHint, cacheKey, context)
        if (overriddenDuration != 0L) {
            val clippingMediaSource = ClippingMediaSource(mediaSource, 0, overriddenDuration * 1000)
            exoPlayer?.setMediaSource(clippingMediaSource)
        } else {
            exoPlayer?.setMediaSource(mediaSource)
        }
        exoPlayer?.prepare()
        BetterPlayerApi.log(1, "setDataSource: prepare() called")
    }

    @Keep
    fun setupPlayerNotification(
        context: Context, title: String, author: String?,
        imageUrl: String?, notificationChannelName: String?,
        activityName: String
    ) {
        BetterPlayerApi.log(1, "setupPlayerNotification: title=$title, author=$author")
        val mediaDescriptionAdapter: MediaDescriptionAdapter = object : MediaDescriptionAdapter {
            override fun getCurrentContentTitle(player: Player): String {
                return title
            }

            @SuppressLint("UnspecifiedImmutableFlag")
            override fun createCurrentContentIntent(player: Player): PendingIntent? {
                val packageName = context.applicationContext.packageName
                val notificationIntent = if (activityName.isNotBlank() && activityName != "MainActivity") {
                    Intent().apply {
                        val className = if (activityName.contains(".")) {
                            activityName
                        } else {
                            "$packageName.$activityName"
                        }
                        setClassName(packageName, className)
                    }
                } else {
                    context.packageManager.getLaunchIntentForPackage(packageName) ?: Intent().apply {
                        setClassName(packageName, "$packageName.MainActivity")
                    }
                }
                notificationIntent.flags = (Intent.FLAG_ACTIVITY_CLEAR_TOP
                        or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                return PendingIntent.getActivity(
                    context, 0,
                    notificationIntent,
                    PendingIntent.FLAG_IMMUTABLE
                )
            }

            override fun getCurrentContentText(player: Player): String? {
                return author
            }

            override fun getCurrentLargeIcon(
                player: Player,
                callback: BitmapCallback
            ): Bitmap? {
                if (imageUrl.isNullOrEmpty()) {
                    return null
                }
                if (bitmap != null) {
                    return bitmap
                }
                val imageWorkRequest = OneTimeWorkRequest.Builder(ImageWorker::class.java)
                    .addTag(imageUrl)
                    .setInputData(
                        Data.Builder()
                            .putString(BetterPlayerPlugin.URL_PARAMETER, imageUrl)
                            .build()
                    )
                    .build()
                workManager.enqueue(imageWorkRequest)
                val workInfoObserver = Observer { workInfo: WorkInfo? ->
                    try {
                        if (workInfo != null) {
                            val state = workInfo.state
                            if (state == WorkInfo.State.SUCCEEDED) {
                                val outputData = workInfo.outputData
                                val filePath =
                                    outputData.getString(BetterPlayerPlugin.FILE_PATH_PARAMETER)
                                bitmap = BitmapFactory.decodeFile(filePath)
                                bitmap?.let { bitmap ->
                                    callback.onBitmap(bitmap)
                                }
                            }
                            if (state == WorkInfo.State.SUCCEEDED || state == WorkInfo.State.CANCELLED || state == WorkInfo.State.FAILED) {
                                val uuid = imageWorkRequest.id
                                val observer = workerObserverMap.remove(uuid)
                                if (observer != null) {
                                    workManager.getWorkInfoByIdLiveData(uuid)
                                        .removeObserver(observer)
                                }
                            }
                        }
                    } catch (exception: Exception) {
                    }
                }
                val workerUuid = imageWorkRequest.id
                runOnMainThread {
                    workManager.getWorkInfoByIdLiveData(workerUuid)
                        .observeForever(workInfoObserver)
                }
                workerObserverMap[workerUuid] = workInfoObserver
                return null
            }
        }
        disposeRemoteNotifications()
        val playerNotificationChannelName = if (notificationChannelName.isNullOrBlank()) {
            DEFAULT_NOTIFICATION_CHANNEL
        } else {
            notificationChannelName
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notificationManager = context.getSystemService(
                NotificationManager::class.java
            )
            if (notificationManager != null &&
                notificationManager.getNotificationChannel(playerNotificationChannelName) == null
            ) {
                val channel = NotificationChannel(
                    playerNotificationChannelName,
                    playerNotificationChannelName,
                    NotificationManager.IMPORTANCE_LOW
                )
                channel.description = playerNotificationChannelName
                notificationManager.createNotificationChannel(channel)
            }
        }

        playerNotificationManager = PlayerNotificationManager.Builder(
            context, NOTIFICATION_ID,
            playerNotificationChannelName
        ).setMediaDescriptionAdapter(mediaDescriptionAdapter).build()

        playerNotificationManager?.apply {
            exoPlayer?.let {
                setPlayer(it)
                setUseNextAction(false)
                setUsePreviousAction(false)
                setUseStopAction(false)
            }

            setupMediaSession(context)?.let {
                setMediaSessionToken(it.platformToken)
            }
        }
    }

    @Keep
    fun disposeRemoteNotifications() {
        BetterPlayerApi.log(1, "disposeRemoteNotifications()")
        playerNotificationManager?.setPlayer(null)
        playerNotificationManager = null
        bitmap = null
    }

    private fun buildMediaSource(
        uri: Uri,
        mediaDataSourceFactory: DataSource.Factory,
        formatHint: String?,
        cacheKey: String?,
        context: Context
    ): MediaSource {
        val type: Int = if (formatHint == null) {
            Util.inferContentType(uri)
        } else {
            when (formatHint) {
                FORMAT_SS -> C.CONTENT_TYPE_SS
                FORMAT_DASH -> C.CONTENT_TYPE_DASH
                FORMAT_HLS -> C.CONTENT_TYPE_HLS
                FORMAT_RTSP -> C.CONTENT_TYPE_RTSP
                FORMAT_OTHER -> C.CONTENT_TYPE_OTHER
                else -> -1
            }
        }
        val mediaItemBuilder = MediaItem.Builder()
        mediaItemBuilder.setUri(uri)
        if (cacheKey != null && cacheKey.isNotEmpty()) {
            mediaItemBuilder.setCustomCacheKey(cacheKey)
        }
        mediaItemBuilder.setLiveConfiguration(
            MediaItem.LiveConfiguration.Builder()
                .setTargetOffsetMs(30000)
                .build()
        )
        val mediaItem = mediaItemBuilder.build()
        var drmSessionManagerProvider: DrmSessionManagerProvider = DefaultDrmSessionManagerProvider()
        drmSessionManager?.let { drmSessionManager ->
            drmSessionManagerProvider = DrmSessionManagerProvider { drmSessionManager }
        }
        return when (type) {
            C.CONTENT_TYPE_SS -> SsMediaSource.Factory(
                DefaultSsChunkSource.Factory(mediaDataSourceFactory),
                DefaultDataSource.Factory(context, mediaDataSourceFactory)
            )
                .setDrmSessionManagerProvider(drmSessionManagerProvider)
                .createMediaSource(mediaItem)
            C.CONTENT_TYPE_DASH -> DashMediaSource.Factory(
                DefaultDashChunkSource.Factory(mediaDataSourceFactory),
                DefaultDataSource.Factory(context, mediaDataSourceFactory)
            )
                .setDrmSessionManagerProvider(drmSessionManagerProvider)
                .createMediaSource(mediaItem)
            C.CONTENT_TYPE_HLS -> HlsMediaSource.Factory(mediaDataSourceFactory)
                .setDrmSessionManagerProvider(drmSessionManagerProvider)
                .createMediaSource(mediaItem)
            C.CONTENT_TYPE_OTHER -> ProgressiveMediaSource.Factory(
                mediaDataSourceFactory,
                DefaultExtractorsFactory()
            )
                .setDrmSessionManagerProvider(drmSessionManagerProvider)
                .createMediaSource(mediaItem)
            C.CONTENT_TYPE_RTSP -> RtspMediaSource.Factory()
                .createMediaSource(mediaItem)
            else -> {
                throw IllegalStateException("Unsupported type: $type")
            }
        }
    }

    private fun setupVideoPlayer(textureEntry: SurfaceTextureEntry) {
        surface = Surface(textureEntry.surfaceTexture())
        exoPlayer?.setVideoSurface(surface)
        setAudioAttributes(exoPlayer, false)
        exoPlayer?.addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(playbackState: Int) {
                when (playbackState) {
                    Player.STATE_BUFFERING -> {
                        BetterPlayerApi.log(1, "PlaybackState: BUFFERING")
                        sendBufferingUpdate(true)
                        callback.onBufferingStart()
                    }
                    Player.STATE_READY -> {
                        BetterPlayerApi.log(1, "PlaybackState: READY")
                        if (!isInitializedSent) {
                            isInitialized = true
                            sendInitialized()
                        }
                        sendBufferingUpdate(false)
                        callback.onBufferingEnd()
                    }
                    Player.STATE_ENDED -> {
                        BetterPlayerApi.log(1, "PlaybackState: ENDED")
                        callback.onCompleted(key = key)
                    }
                    Player.STATE_IDLE -> {
                        BetterPlayerApi.log(1, "PlaybackState: IDLE")
                    }
                }
            }

            override fun onIsLoadingChanged(isLoading: Boolean) {
                sendBufferingUpdate(false)
            }

            override fun onPlayerError(error: PlaybackException) {
                val errorMessage = error.message ?: "Unknown error"
                BetterPlayerApi.log(3, "PlayerError: $errorMessage")
                callback.onError("VideoError", "Video player had error $errorMessage", "")
            }

            override fun onTimelineChanged(timeline: Timeline, reason: Int) {
                if (isInitialized && !isInitializedSent) {
                    sendInitialized()
                }
            }

            override fun onVideoSizeChanged(videoSize: VideoSize) {
                if (isInitialized && isInitializedSent) {
                    var width = videoSize.width
                    var height = videoSize.height
                    val rotationDegrees = videoSize.unappliedRotationDegrees
                    if (rotationDegrees == 90 || rotationDegrees == 270) {
                        width = videoSize.height
                        height = videoSize.width
                    }
                    callback.onChangedSize(width = width, height = height, key = key)
                }
            }

            override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
                if (playWhenReady) {
                    callback.onPlay()
                } else {
                    callback.onPause()
                }
            }

            override fun onPositionDiscontinuity(
                oldPosition: Player.PositionInfo,
                newPosition: Player.PositionInfo,
                reason: Int
            ) {
                if (reason == Player.DISCONTINUITY_REASON_SEEK ||
                    reason == Player.DISCONTINUITY_REASON_SEEK_ADJUSTMENT
                ) {
                    callback.onSeek(newPosition.positionMs)
                }
            }

            override fun onCues(cueGroup: CueGroup) {
                val cuesList = cueGroup.cues.mapNotNull { it.text?.toString() }
                callback.onCues(cuesList)
                val jsonArray = org.json.JSONArray()
                for (cue in cuesList) {
                    jsonArray.put(cue)
                }
                callback.onCuesJson(jsonArray.toString())
            }
        })
        
    }

    @Keep
    fun sendBufferingUpdate(isFromBufferingStart: Boolean) {
        val bufferedPosition = exoPlayer?.bufferedPosition ?: 0L
        if (isFromBufferingStart || bufferedPosition != lastSendBufferedPosition) {
            callback.onBufferingUpdate(bufferedMs = bufferedPosition)
            lastSendBufferedPosition = bufferedPosition
        }
    }

    private fun setAudioAttributes(exoPlayer: ExoPlayer?, mixWithOthers: Boolean) {
        val attributes = AudioAttributes.Builder()
            .setContentType(if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) C.AUDIO_CONTENT_TYPE_MOVIE else C.AUDIO_CONTENT_TYPE_MUSIC)
            .setUsage(C.USAGE_MEDIA)
            .build()
        exoPlayer?.setAudioAttributes(attributes, !mixWithOthers)
    }

    @Keep
    fun play() {
        BetterPlayerApi.log(1, "play()")
        exoPlayer?.playWhenReady = true
    }

    @Keep
    fun pause() {
        BetterPlayerApi.log(1, "pause()")
        exoPlayer?.playWhenReady = false
    }

    @Keep
    fun setLooping(value: Boolean) {
        BetterPlayerApi.log(1, "setLooping: $value")
        exoPlayer?.repeatMode = if (value) Player.REPEAT_MODE_ALL else Player.REPEAT_MODE_OFF
    }

    @Keep
    fun setVolume(value: Double) {
        BetterPlayerApi.log(0, "setVolume: $value")
        val bracketedValue = max(0.0, min(1.0, value))
            .toFloat()
        exoPlayer?.volume = bracketedValue
    }

    @Keep
    fun setSpeed(value: Double) {
        BetterPlayerApi.log(0, "setSpeed: $value")
        val bracketedValue = value.toFloat()
        val playbackParameters = PlaybackParameters(bracketedValue)
        exoPlayer?.playbackParameters = playbackParameters
    }

    @Keep
    fun setTrackParameters(width: Int, height: Int, bitrate: Int) {
        BetterPlayerApi.log(0, "setTrackParameters: width=$width, height=$height, bitrate=$bitrate")
        val parametersBuilder = trackSelector.buildUponParameters()
        if (width != 0 && height != 0) {
            parametersBuilder.setMaxVideoSize(width, height)
        }
        if (bitrate != 0) {
            parametersBuilder.setMaxVideoBitrate(bitrate)
        }
        if (width == 0 && height == 0 && bitrate == 0) {
            parametersBuilder.clearVideoSizeConstraints()
            parametersBuilder.setMaxVideoBitrate(Int.MAX_VALUE)
        }
        trackSelector.setParameters(parametersBuilder)
    }

    @Keep
    fun seekTo(location: Int) {
        BetterPlayerApi.log(1, "seekTo: $location")
        exoPlayer?.seekTo(location.toLong())
    }

    @get:Keep
    val position: Long
        get() {
            sendBufferingUpdate(false)
            return exoPlayer?.currentPosition ?: 0L
        }

    @get:Keep
    val absolutePosition: Long
        get() {
            val timeline = exoPlayer?.currentTimeline
            timeline?.let {
                if (!timeline.isEmpty) {
                    val windowStartTimeMs =
                        timeline.getWindow(0, Timeline.Window()).windowStartTimeMs
                    if (windowStartTimeMs != C.TIME_UNSET) {
                        val pos = exoPlayer?.currentPosition ?: 0L
                        return windowStartTimeMs + pos
                    }
                }
            }
            return exoPlayer?.currentPosition ?: 0L
        }

    private fun sendInitialized() {
        if (isInitialized) {
            val isLive = exoPlayer?.isCurrentMediaItemDynamic ?: false
            val duration = getDuration()
            if (!isLive && duration == 0L) {
                return
            }
            isInitializedSent = true
            var width = 0
            var height = 0
            val videoSize = exoPlayer?.videoSize
            if (videoSize != null && videoSize != VideoSize.UNKNOWN) {
                width = videoSize.width
                height = videoSize.height
                val rotationDegrees = videoSize.unappliedRotationDegrees
                if (rotationDegrees == 90 || rotationDegrees == 270) {
                    width = videoSize.height
                    height = videoSize.width
                }
            }
            callback.onInitialized(durationMs = duration, width = width, height = height, key = key)
        }
    }

    private fun getDuration(): Long {
        val duration = exoPlayer?.duration ?: 0L
        return if (duration == C.TIME_UNSET) 0L else duration
    }

    @Keep
    @SuppressLint("InlinedApi")
    fun setupMediaSession(context: Context?): MediaSession? {
        mediaSession?.release()
        mediaSession = null
        context?.let {
            val player = exoPlayer ?: return null
            val mediaSession = MediaSession.Builder(context, player)
                .setId("better_player_${textureEntry.id()}")
                .build()
            this.mediaSession = mediaSession
            return mediaSession
        }
        return null
    }

    @Keep
    fun onPictureInPictureStatusChanged(inPip: Boolean) {
        BetterPlayerApi.log(1, "onPictureInPictureStatusChanged: $inPip")
        if (inPip) {
            callback.onPipStart()
        } else {
            callback.onPipStop()
        }
    }

    @Keep
    fun disposeMediaSession() {
        if (mediaSession != null) {
            mediaSession?.release()
        }
        mediaSession = null
    }

    @Keep
    fun getAudioTracksJson(): String {
        try {
            val mappedTrackInfo = trackSelector.currentMappedTrackInfo ?: return "[]"
            val array = JSONArray()
            var trackIndex = 0
            for (rendererIndex in 0 until mappedTrackInfo.rendererCount) {
                if (mappedTrackInfo.getRendererType(rendererIndex) != C.TRACK_TYPE_AUDIO) {
                    continue
                }
                val trackGroupArray = mappedTrackInfo.getTrackGroups(rendererIndex)
                for (groupIndex in 0 until trackGroupArray.length) {
                    val group = trackGroupArray[groupIndex]
                    for (groupElementIndex in 0 until group.length) {
                        val format = group.getFormat(groupElementIndex)
                        val label = format.label ?: ""
                        val language = format.language ?: ""
                        val obj = JSONObject()
                        obj.put("index", trackIndex)
                        obj.put("label", label)
                        obj.put("language", language)
                        array.put(obj)
                        trackIndex++
                    }
                }
            }
            return array.toString()
        } catch (exception: Exception) {
            BetterPlayerApi.log(2, "getAudioTracksJson error: ${exception.message}")
            return "[]"
        }
    }

    @Keep
    fun setAudioTrack(name: String, index: Int) {
        BetterPlayerApi.log(0, "setAudioTrack: name=$name, index=$index")
        try {
            val mappedTrackInfo = trackSelector.currentMappedTrackInfo ?: return
            for (rendererIndex in 0 until mappedTrackInfo.rendererCount) {
                if (mappedTrackInfo.getRendererType(rendererIndex) != C.TRACK_TYPE_AUDIO) {
                    continue
                }
                val trackGroupArray = mappedTrackInfo.getTrackGroups(rendererIndex)
                var runningIndex = 0

                if (name.isNotEmpty()) {
                    runningIndex = 0
                    for (groupIndex in 0 until trackGroupArray.length) {
                        val group = trackGroupArray[groupIndex]
                        for (groupElementIndex in 0 until group.length) {
                            val format = group.getFormat(groupElementIndex)
                            val label = format.label ?: ""
                            val lang = format.language ?: ""
                            if (runningIndex == index && (name == label || name.equals(lang, ignoreCase = true))) {
                                setAudioTrack(rendererIndex, groupIndex, groupElementIndex)
                                return
                            }
                            runningIndex++
                        }
                    }
                }

                runningIndex = 0
                for (groupIndex in 0 until trackGroupArray.length) {
                    val group = trackGroupArray[groupIndex]
                    for (groupElementIndex in 0 until group.length) {
                        if (runningIndex == index || groupIndex == index) {
                            setAudioTrack(rendererIndex, groupIndex, groupElementIndex)
                            return
                        }
                        runningIndex++
                    }
                }

                if (name.isNotEmpty()) {
                    for (groupIndex in 0 until trackGroupArray.length) {
                        val group = trackGroupArray[groupIndex]
                        for (groupElementIndex in 0 until group.length) {
                            val format = group.getFormat(groupElementIndex)
                            val label = format.label ?: ""
                            val lang = format.language ?: ""
                            if (name == label || name.equals(lang, ignoreCase = true)) {
                                setAudioTrack(rendererIndex, groupIndex, groupElementIndex)
                                return
                            }
                        }
                    }
                }
            }
        } catch (exception: Exception) {
            BetterPlayerApi.log(2, "setAudioTrack error: ${exception.message}")
        }
    }

    private @Keep
 fun setAudioTrack(rendererIndex: Int, groupIndex: Int, groupElementIndex: Int) {
        val mappedTrackInfo = trackSelector.currentMappedTrackInfo
        if (mappedTrackInfo != null) {
            val builder = trackSelector.parameters.buildUpon()
                .setRendererDisabled(rendererIndex, false)
                .addOverride(
                    TrackSelectionOverride(
                        mappedTrackInfo.getTrackGroups(rendererIndex).get(groupIndex),
                        groupElementIndex
                    )
                )

            trackSelector.setParameters(builder)
        }
    }

    @Keep
    fun setTextTrack(name: String, index: Int) {
        BetterPlayerApi.log(0, "setTextTrack: name=$name, index=$index")
        try {
            if (index < 0) {
                val builder = trackSelector.parameters.buildUpon()
                    .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                    .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                val mappedTrackInfo = trackSelector.currentMappedTrackInfo
                if (mappedTrackInfo != null) {
                    for (rendererIndex in 0 until mappedTrackInfo.rendererCount) {
                        if (mappedTrackInfo.getRendererType(rendererIndex) == C.TRACK_TYPE_TEXT) {
                            builder.setRendererDisabled(rendererIndex, true)
                        }
                    }
                }
                trackSelector.setParameters(builder)
                callback.onCues(emptyList())
                callback.onCuesJson("[]")
                return
            }

            val mappedTrackInfo = trackSelector.currentMappedTrackInfo ?: return
            for (rendererIndex in 0 until mappedTrackInfo.rendererCount) {
                if (mappedTrackInfo.getRendererType(rendererIndex) != C.TRACK_TYPE_TEXT) {
                    continue
                }
                val trackGroupArray = mappedTrackInfo.getTrackGroups(rendererIndex)
                var targetOverride: TrackSelectionOverride? = null

                if (name.isNotEmpty()) {
                    outer@ for (groupIndex in 0 until trackGroupArray.length) {
                        val group = trackGroupArray[groupIndex]
                        for (groupElementIndex in 0 until group.length) {
                            val format = group.getFormat(groupElementIndex)
                            val label = format.label ?: ""
                            val lang = format.language ?: ""
                            val channel = format.accessibilityChannel
                            val ccId = if (channel != Format.NO_VALUE) "CC$channel" else ""
                            val serviceId = if (channel != Format.NO_VALUE) "SERVICE$channel" else ""
                            val matches = (label.isNotEmpty() && name == label) ||
                                (lang.isNotEmpty() && name.equals(lang, ignoreCase = true)) ||
                                (ccId.isNotEmpty() && (name.contains(ccId) || name == ccId)) ||
                                (serviceId.isNotEmpty() && (name.contains(serviceId) || name == serviceId))
                            if (matches) {
                                targetOverride = TrackSelectionOverride(group, groupElementIndex)
                                break@outer
                            }
                        }
                    }
                }

                if (targetOverride == null) {
                    var runningIndex = 0
                    outer@ for (groupIndex in 0 until trackGroupArray.length) {
                        val group = trackGroupArray[groupIndex]
                        for (groupElementIndex in 0 until group.length) {
                            if (runningIndex == index || groupIndex == index) {
                                targetOverride = TrackSelectionOverride(group, groupElementIndex)
                                break@outer
                            }
                            runningIndex++
                        }
                    }
                }

                if (targetOverride != null) {
                    val builder = trackSelector.parameters.buildUpon()
                        .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                        .setRendererDisabled(rendererIndex, false)
                        .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                        .addOverride(targetOverride)
                    trackSelector.setParameters(builder)
                    return
                }
            }
        } catch (exception: Exception) {
            BetterPlayerApi.log(2, "setTextTrack error: ${exception.message}")
        }
    }

    @Keep
    fun setMixWithOthers(mixWithOthers: Boolean) {
        BetterPlayerApi.log(1, "setMixWithOthers: $mixWithOthers")
        setAudioAttributes(exoPlayer, mixWithOthers)
    }

    private var isDisposed = false

    @Keep
    fun dispose() {
        if (isDisposed) return
        isDisposed = true
        BetterPlayerApi.log(1, "dispose()")
        BetterPlayerApi.onPlayerDisposed(this)
        disposeMediaSession()
        disposeRemoteNotifications()
        
        runOnMainThread {
            workerObserverMap.forEach { (uuid, observer) ->
                workManager.getWorkInfoByIdLiveData(uuid).removeObserver(observer)
            }
            workerObserverMap.clear()
        }

        if (isInitialized) {
            exoPlayer?.stop()
        }
        exoPlayer?.clearVideoSurface()
        exoPlayer?.release()

        surface?.release()
        surface = null
        textureEntry.release()
    }

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other == null || javaClass != other.javaClass) return false
        val that = other as BetterPlayer
        if (if (exoPlayer != null) exoPlayer != that.exoPlayer else that.exoPlayer != null) return false
        return if (surface != null) surface == that.surface else that.surface == null
    }

    override fun hashCode(): Int {
        var result = exoPlayer?.hashCode() ?: 0
        result = 31 * result + if (surface != null) surface.hashCode() else 0
        return result
    }

    @Keep
    companion object {
        
        private const val FORMAT_SS = "ss"
        private const val FORMAT_DASH = "dash"
        private const val FORMAT_HLS = "hls"
        private const val FORMAT_RTSP = "rtsp"
        private const val FORMAT_OTHER = "other"
        private const val DEFAULT_NOTIFICATION_CHANNEL = "BETTER_PLAYER_NOTIFICATION"
        private const val NOTIFICATION_ID = 20772077

        @Keep
        fun clearCache(context: Context?) {
            BetterPlayerCache.clearCache(context)
        }

        @Keep
    fun preCache(
            context: Context?, dataSource: String?, preCacheSize: Long,
            maxCacheSize: Long, maxCacheFileSize: Long, headers: Map<String, String?>,
            cacheKey: String?) {
            val dataBuilder = Data.Builder()
                .putString(BetterPlayerPlugin.URL_PARAMETER, dataSource)
                .putLong(BetterPlayerPlugin.PRE_CACHE_SIZE_PARAMETER, preCacheSize)
                .putLong(BetterPlayerPlugin.MAX_CACHE_SIZE_PARAMETER, maxCacheSize)
                .putLong(BetterPlayerPlugin.MAX_CACHE_FILE_SIZE_PARAMETER, maxCacheFileSize)
            if (cacheKey != null) {
                dataBuilder.putString(BetterPlayerPlugin.CACHE_KEY_PARAMETER, cacheKey)
            }
            for (headerKey in headers.keys) {
                dataBuilder.putString(
                    BetterPlayerPlugin.HEADER_PARAMETER + headerKey,
                    headers[headerKey]
                )
            }
            if (dataSource != null && context != null) {
                val cacheWorkRequest = OneTimeWorkRequest.Builder(CacheWorker::class.java)
                    .addTag(dataSource)
                    .setInputData(dataBuilder.build()).build()
                WorkManager.getInstance(context).enqueue(cacheWorkRequest)
            }
            
        }

        @Keep
    fun stopPreCache(context: Context?, url: String?) {
            if (url != null && context != null) {
                WorkManager.getInstance(context).cancelAllWorkByTag(url)
            }
        }

        @Keep
        fun enablePictureInPicture(context: Context?) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val activity = BetterPlayerApi.activity
                if (activity != null) {
                    try {
                        val params = android.app.PictureInPictureParams.Builder().build()
                        activity.enterPictureInPictureMode(params)
                    } catch (e: Exception) {
                        e.printStackTrace()
                    }
                }
            }
        }

        @Keep
        fun disablePictureInPicture(context: Context?) {
            val activity = BetterPlayerApi.activity
            if (activity != null) {
                val intent = android.content.Intent(activity, activity.javaClass)
                intent.flags = android.content.Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
                activity.startActivity(intent)
            }
        }

        @Keep
        fun isPictureInPictureSupported(context: Context?): Boolean {
            val useContext = context ?: BetterPlayerApi.activity
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                useContext?.packageManager?.hasSystemFeature(android.content.pm.PackageManager.FEATURE_PICTURE_IN_PICTURE) ?: false
            } else {
                false
            }
        }
    }
}
