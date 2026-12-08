package com.purpleume.flutter

import android.content.Context
import com.purpleume.rtc.AudioOptions
import com.purpleume.rtc.CameraFacing
import com.purpleume.rtc.CameraOptions
import com.purpleume.rtc.ConnectOptions
import com.purpleume.rtc.EdgeMode
import com.purpleume.rtc.LocalTrackPublication
import com.purpleume.rtc.LogLevel
import com.purpleume.rtc.MicrophoneOptions
import com.purpleume.rtc.ModerationOptions
import com.purpleume.rtc.PurpleumeErrorCode
import com.purpleume.rtc.PurpleumeException
import com.purpleume.rtc.ReconnectPolicy
import com.purpleume.rtc.RemoteTrackPublication
import com.purpleume.rtc.Room
import com.purpleume.rtc.RoomEvent
import com.purpleume.rtc.Track
import com.purpleume.rtc.TrackSource
import com.purpleume.rtc.VideoQuality
import io.flutter.embedding.engine.plugins.FlutterPlugin
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * The Flutter plugin: [PurpleumeHostApi] on top of `com.purpleume:rtc`. Every
 * call arrives on the main thread (the generated code launches it on
 * `Dispatchers.Main`), so the room table needs no lock.
 */
class PurpleumePlugin : FlutterPlugin, PurpleumeHostApi {
    private lateinit var context: Context
    private var flutterApi: PurpleumeFlutterApi? = null
    private var sink: PigeonEventSink<RoomEventMsg>? = null
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    internal class Entry(val room: Room) {
        var events: Job? = null

        /** The camera facing in use, for the default mirroring of the self-view. */
        var facing = CameraFacing.FRONT
    }

    internal val rooms = HashMap<Long, Entry>()
    internal val views = HashMap<Long, VideoPlatformView>()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        PurpleumeHostApi.setUp(binding.binaryMessenger, this)
        flutterApi = PurpleumeFlutterApi(binding.binaryMessenger)
        RoomEventsStreamHandler.register(
            binding.binaryMessenger,
            object : RoomEventsStreamHandler() {
                override fun onListen(p0: Any?, sink: PigeonEventSink<RoomEventMsg>) {
                    this@PurpleumePlugin.sink = sink
                }

                override fun onCancel(p0: Any?) {
                    this@PurpleumePlugin.sink = null
                }
            },
        )
        binding.platformViewRegistry.registerViewFactory(VIDEO_VIEW_TYPE, VideoViewFactory(this))
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        PurpleumeHostApi.setUp(binding.binaryMessenger, null)
        flutterApi = null
        sink = null
        // The Dart side is gone: leave every room.
        val left = rooms.values.map { it.room }
        rooms.clear()
        scope.launch {
            for (room in left) runCatching { room.disconnect() }
            scope.cancel()
        }
    }

    // --- Lookups ----------------------------------------------------------------

    private fun entry(roomId: Long): Entry =
        rooms[roomId] ?: throw FlutterError(
            PurpleumeErrorCode.NOT_CONNECTED.value,
            "the room is not connected",
            errorMsg(PurpleumeErrorCode.NOT_CONNECTED.value, "the room is not connected", false),
        )

    private fun localPub(roomId: Long, trackSid: String): LocalTrackPublication? =
        entry(roomId).room.localParticipant.publications[trackSid]

    private fun remotePub(roomId: Long, trackSid: String): RemoteTrackPublication {
        for (p in entry(roomId).room.remoteParticipants.values) {
            p.publications[trackSid]?.let { return it }
        }
        throw FlutterError(
            PurpleumeErrorCode.NOT_CONNECTED.value,
            "the publication is gone",
            errorMsg(PurpleumeErrorCode.NOT_CONNECTED.value, "the publication is gone", false),
        )
    }

    /** The track of a publication in the room, local or remote, if it has one now. */
    internal fun track(roomId: Long, trackSid: String?): Pair<Track, Boolean>? {
        if (trackSid == null) return null
        val room = rooms[roomId]?.room ?: return null
        room.localParticipant.publications[trackSid]?.let { return it.track to true }
        for (p in room.remoteParticipants.values) {
            p.publications[trackSid]?.track?.let { return it to false }
        }
        return null
    }

    internal fun facing(roomId: Long): CameraFacing = rooms[roomId]?.facing ?: CameraFacing.FRONT

    /** Runs [block], turning SDK errors into errors the Dart side understands. */
    private suspend fun <T> sdk(block: suspend () -> T): T =
        try {
            block()
        } catch (e: PurpleumeException) {
            throw FlutterError(e.code.value, e.message, e.toMsg())
        } catch (e: CancellationException) {
            throw FlutterError(PurpleumeErrorCode.ABORTED.value, "cancelled", errorMsg(PurpleumeErrorCode.ABORTED.value, "cancelled", false))
        }

    // --- PurpleumeHostApi -------------------------------------------------------

    /**
     * A room the Dart side lost track of under the same id (a hot restart starts its ids again at
     * 1): nobody could leave it any more, so leave it now.
     */
    private fun replace(roomId: Long) {
        val old = rooms.remove(roomId) ?: return
        old.events?.cancel()
        scope.launch { runCatching { old.room.disconnect() } }
    }

    override suspend fun connect(roomId: Long, token: String, options: ConnectOptionsMsg): RoomSnapshotMsg = sdk {
        replace(roomId)
        val api = flutterApi
        val getToken: (suspend () -> String)? =
            if (options.hasTokenProvider && api != null) {
                { withContext(Dispatchers.Main) { api.getToken(roomId) } }
            } else {
                null
            }
        val room = Room.connect(
            context,
            token,
            ConnectOptions(
                rtcUrl = options.rtcUrl,
                autoSubscribe = options.autoSubscribe,
                getToken = getToken,
                reconnect = options.reconnect?.let {
                    ReconnectPolicy(it.maxAttempts.toInt(), it.initialDelayMs, it.maxDelayMs)
                },
                moderation = ModerationOptions(autoBlur = options.autoBlur),
                logLevel = when (options.logLevel) {
                    "debug" -> LogLevel.DEBUG
                    "info" -> LogLevel.INFO
                    "error" -> LogLevel.ERROR
                    "silent" -> LogLevel.SILENT
                    else -> LogLevel.WARN
                },
                audio = AudioOptions(manageAudio = options.manageAudio),
                edge = if (options.edge == "off") EdgeMode.OFF else EdgeMode.AUTO,
                apiUrl = options.apiUrl,
            ),
        )
        val e = Entry(room)
        rooms[roomId] = e
        // Collected from the next turn of the main loop, after the reply to
        // connect: the Dart side has the room before its first event.
        e.events = scope.launch { room.events.collect { forward(roomId, e, it) } }
        snapshotOf(room)
    }

    private fun forward(roomId: Long, e: Entry, event: RoomEvent) {
        // A room replaced under its id (see replace) says nothing more to the Dart side, and its
        // end must not take the new room's entry with it.
        if (rooms[roomId] !== e) return
        val msg = eventMsg(roomId, e.room, event)
        sink?.success(msg)
        for (v in views.values) if (v.roomId == roomId) v.refresh()
        if (event is RoomEvent.Disconnected) {
            rooms.remove(roomId)
            for (v in views.values) if (v.roomId == roomId) v.refresh()
            e.events?.cancel()
        }
    }

    override suspend fun disconnect(roomId: Long) {
        val e = rooms[roomId] ?: return
        runCatching { e.room.disconnect() }
    }

    override fun snapshot(roomId: Long): RoomSnapshotMsg = snapshotOf(entry(roomId).room)

    override suspend fun publishCamera(roomId: Long, options: CameraOptionsMsg): PublicationMsg = sdk {
        val e = entry(roomId)
        val facing = if (options.facing == "back") CameraFacing.BACK else CameraFacing.FRONT
        val pub = e.room.localParticipant.publishCamera(
            CameraOptions(
                facing = facing,
                width = options.width.toInt(),
                height = options.height.toInt(),
                frameRate = options.frameRate.toInt(),
                maxBitrate = options.maxBitrate?.toInt(),
                simulcast = options.simulcast,
            ),
        )
        e.facing = facing
        refreshViews(roomId)
        publicationMsg(pub)
    }

    override suspend fun publishMicrophone(roomId: Long, options: MicrophoneOptionsMsg): PublicationMsg = sdk {
        val pub = entry(roomId).room.localParticipant.publishMicrophone(
            MicrophoneOptions(options.echoCancellation, options.noiseSuppression, options.autoGainControl),
        )
        publicationMsg(pub)
    }

    override suspend fun unpublish(roomId: Long, trackSid: String) = sdk {
        val pub = localPub(roomId, trackSid) ?: return@sdk
        entry(roomId).room.localParticipant.unpublish(pub)
        refreshViews(roomId)
    }

    override suspend fun setMuted(roomId: Long, trackSid: String, muted: Boolean) = sdk {
        val pub = localPub(roomId, trackSid) ?: return@sdk
        entry(roomId).room.localParticipant.setMuted(pub, muted)
    }

    override suspend fun switchCamera(roomId: Long): String = sdk {
        val e = entry(roomId)
        e.facing = e.room.localParticipant.switchCamera()
        refreshViews(roomId)
        if (e.facing == CameraFacing.BACK) "back" else "front"
    }

    override suspend fun subscribe(roomId: Long, trackSid: String) = sdk {
        remotePub(roomId, trackSid).subscribe()
        refreshViews(roomId)
    }

    override suspend fun unsubscribe(roomId: Long, trackSid: String) = sdk {
        remotePub(roomId, trackSid).unsubscribe()
        refreshViews(roomId)
    }

    override suspend fun setQuality(roomId: Long, trackSid: String, quality: String) = sdk {
        val q = VideoQuality.entries.firstOrNull { it.value == quality } ?: VideoQuality.AUTO
        remotePub(roomId, trackSid).setQuality(q)
    }

    override suspend fun setPriority(roomId: Long, trackSid: String, priority: Long) = sdk {
        remotePub(roomId, trackSid).setPriority(priority.toInt())
    }

    override suspend fun getStats(roomId: Long): StatsMsg = sdk {
        val s = entry(roomId).room.getStats()
        StatsMsg(s.rttMs, s.packetLoss, s.bitrateUp, s.bitrateDown, s.connectionType?.value, s.timestamp)
    }

    override fun updateVideoView(viewId: Long, roomId: Long, trackSid: String?, fit: String, mirror: Boolean?) {
        views[viewId]?.update(roomId, trackSid, fit, mirror)
    }

    private fun refreshViews(roomId: Long) {
        for (v in views.values) if (v.roomId == roomId) v.refresh()
    }

    internal companion object {
        const val VIDEO_VIEW_TYPE = "purpleume/video"

        /** Sources whose self-view is mirrored by default. */
        val MIRRORED = setOf(TrackSource.CAMERA)
    }
}
