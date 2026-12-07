package com.purpleume.flutter

import android.content.Context
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.FrameLayout
import com.purpleume.rtc.CameraFacing
import com.purpleume.rtc.TextureViewRenderer
import com.purpleume.rtc.Track
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.webrtc.VideoFrame
import org.webrtc.VideoSink
import org.webrtc.VideoTrack
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

internal class VideoViewFactory(private val plugin: PurpleumePlugin) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val p = args as? Map<*, *> ?: emptyMap<Any, Any>()
        val view = VideoPlatformView(context, plugin, viewId.toLong())
        plugin.views[viewId.toLong()] = view
        view.update(
            (p["roomId"] as? Number)?.toLong() ?: 0,
            p["trackSid"] as? String,
            p["fit"] as? String ?: "cover",
            p["mirror"] as? Boolean,
        )
        return view
    }
}

/**
 * One `VideoView` of the Dart side: the SDK's [TextureViewRenderer] in a box
 * that sizes it to the picture, so `cover` crops and `contain` letterboxes.
 * The SDK draws the moderation cover on the renderer itself.
 */
internal class VideoPlatformView(context: Context, private val plugin: PurpleumePlugin, private val viewId: Long) : PlatformView {
    var roomId = 0L
        private set
    private var trackSid: String? = null
    private var mirror: Boolean? = null
    private var track: Track? = null
    private var sinkTrack: VideoTrack? = null
    private val box = FitLayout(context)
    private val main = Handler(Looper.getMainLooper())

    /** Reads the picture's size; draws nothing. */
    private val sizeSink = VideoSink { frame: VideoFrame ->
        val w = frame.rotatedWidth
        val h = frame.rotatedHeight
        if (w != box.frameW || h != box.frameH) main.post { box.setFrameSize(w, h) }
    }

    override fun getView(): View = box

    fun update(roomId: Long, trackSid: String?, fit: String, mirror: Boolean?) {
        this.roomId = roomId
        this.trackSid = trackSid
        this.mirror = mirror
        box.fit = fit
        box.requestLayout()
        refresh()
    }

    /** Attach the track the view names, if it has one now; called after every event of the room. */
    fun refresh() {
        val found = plugin.track(roomId, trackSid)
        val next = found?.first
        if (next !== track) {
            track?.detach(box.renderer)
            runCatching { sinkTrack?.removeSink(sizeSink) }
            sinkTrack = null
            box.setFrameSize(0, 0)
            box.renderer.clearImage()
            track = next
            if (next != null) {
                next.attach(box.renderer)
                sinkTrack = (next.mediaStreamTrack as? VideoTrack)?.takeIf { runCatching { it.addSink(sizeSink) }.isSuccess }
            }
        }
        val isLocal = found?.second ?: false
        val defaultMirror = isLocal && next?.source in PurpleumePlugin.MIRRORED && plugin.facing(roomId) == CameraFacing.FRONT
        box.renderer.setMirror(mirror ?: defaultMirror)
    }

    override fun dispose() {
        plugin.views.remove(viewId)
        track?.detach(box.renderer)
        runCatching { sinkTrack?.removeSink(sizeSink) }
        track = null
        sinkTrack = null
        box.renderer.release()
    }
}

/** Lays the renderer out at the picture's aspect ratio, centred, cropped by the box for `cover`. */
internal class FitLayout(context: Context) : FrameLayout(context) {
    val renderer = TextureViewRenderer(context)
    var fit = "cover"
    var frameW = 0
        private set
    var frameH = 0
        private set

    init {
        setBackgroundColor(Color.BLACK)
        clipChildren = true
        addView(renderer)
    }

    fun setFrameSize(w: Int, h: Int) {
        if (w == frameW && h == frameH) return
        frameW = w
        frameH = h
        requestLayout()
    }

    private fun childSize(w: Int, h: Int): Pair<Int, Int> {
        if (frameW <= 0 || frameH <= 0 || w <= 0 || h <= 0) return w to h
        val sx = w.toFloat() / frameW
        val sy = h.toFloat() / frameH
        val s = if (fit == "contain") min(sx, sy) else max(sx, sy)
        return (frameW * s).roundToInt() to (frameH * s).roundToInt()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val w = MeasureSpec.getSize(widthMeasureSpec)
        val h = MeasureSpec.getSize(heightMeasureSpec)
        setMeasuredDimension(w, h)
        val (cw, ch) = childSize(w, h)
        renderer.measure(MeasureSpec.makeMeasureSpec(cw, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(ch, MeasureSpec.EXACTLY))
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        val w = right - left
        val h = bottom - top
        val (cw, ch) = childSize(w, h)
        val x = (w - cw) / 2
        val y = (h - ch) / 2
        renderer.layout(x, y, x + cw, y + ch)
    }
}
