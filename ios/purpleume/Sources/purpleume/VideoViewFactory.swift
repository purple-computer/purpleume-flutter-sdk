import Flutter
import PurpleumeRTC
import UIKit

/// Creates the platform views of the Dart `VideoView`.
final class VideoViewFactory: NSObject, FlutterPlatformViewFactory {
    private let core: PluginCore

    init(core: PluginCore) {
        self.core = core
    }

    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
        MainActor.assumeIsolated {
            let p = args as? [String: Any?] ?? [:]
            let view = VideoPlatformView(core: core, viewId: viewId, frame: frame)
            core.views[viewId] = WeakView(view: view)
            view.update(
                roomId: (p["roomId"] as? NSNumber)?.int64Value ?? 0,
                trackSid: p["trackSid"] as? String,
                fit: p["fit"] as? String ?? "cover",
                mirror: p["mirror"] as? Bool
            )
            return view
        }
    }

    func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
        FlutterStandardMessageCodec.sharedInstance()
    }
}

/// One Dart `VideoView`: the SDK's own `VideoView`, which draws the
/// moderation cover itself.
@MainActor
final class VideoPlatformView: NSObject, FlutterPlatformView {
    private weak var core: PluginCore?
    private let viewId: Int64
    private let video: VideoView
    private(set) var roomId: Int64 = 0
    private var trackSid: String?

    init(core: PluginCore, viewId: Int64, frame: CGRect) {
        self.core = core
        self.viewId = viewId
        video = VideoView(frame: frame)
        video.backgroundColor = .black
        video.clipsToBounds = true
        super.init()
    }

    nonisolated func view() -> UIView {
        MainActor.assumeIsolated { video }
    }

    func update(roomId: Int64, trackSid: String?, fit: String, mirror: Bool?) {
        self.roomId = roomId
        self.trackSid = trackSid
        video.fit = fit == "contain" ? .fit : .fill
        video.mirrored = mirror
        refresh()
    }

    /// Show the track the view names, if it has one now; called after every event of the room.
    func refresh() {
        let next = core?.track(roomId, trackSid)
        if video.track !== next {
            video.track = next
        }
    }

    deinit {
        let id = viewId
        let core = core
        let video = video
        Task { @MainActor in
            video.track = nil
            core?.views[id] = nil
        }
    }
}
