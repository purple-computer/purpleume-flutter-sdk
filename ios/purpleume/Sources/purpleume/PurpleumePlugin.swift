import Flutter
import PurpleumeRTC
import UIKit

/// The Flutter plugin: `PurpleumeHostApi` on top of `PurpleumeRTC`. Flutter
/// calls everything on the main thread; the rooms live on the main actor.
public final class PurpleumePlugin: NSObject, FlutterPlugin {
    /// The cores of the engines this plugin is registered with, until each engine goes.
    private static var cores: [PluginCore] = []

    private let core: PluginCore

    private init(core: PluginCore) {
        self.core = core
    }

    public static func register(with registrar: FlutterPluginRegistrar) {
        MainActor.assumeIsolated {
            let messenger = registrar.messenger()
            let core = PluginCore(messenger: messenger)
            PurpleumeHostApiSetup.setUp(binaryMessenger: messenger, api: HostApi(core: core))
            RoomEventsStreamHandler.register(with: messenger, streamHandler: core.events)
            registrar.register(VideoViewFactory(core: core), withId: "purpleume/video")
            cores.append(core)
            // Published so that the engine calls detachFromEngine(for:) when it goes.
            registrar.publish(PurpleumePlugin(core: core))
        }
    }

    /// The engine is going (an add-to-app engine destroyed, for example): the Dart side that
    /// owned the rooms is gone with it, so leave every room, as the Android plugin does in
    /// onDetachedFromEngine. Otherwise the camera, the microphone, the connection and
    /// the minutes would go on until the process ends.
    public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
        let core = self.core
        let detach = { @MainActor in
            PurpleumePlugin.cores.removeAll { $0 === core }
            core.detach()
        }
        if Thread.isMainThread {
            MainActor.assumeIsolated { detach() }
        } else {
            Task { @MainActor in detach() }
        }
    }
}

struct WeakView {
    weak var view: VideoPlatformView?
}

/// Keeps the event channel's sink for the core.
final class EventHandler: RoomEventsStreamHandler {
    var sink: PigeonEventSink<RoomEventMsg>?

    override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<RoomEventMsg>) {
        self.sink = sink
    }

    override func onCancel(withArguments arguments: Any?) {
        sink = nil
    }
}

func flutterError(_ code: PurpleumeErrorCode, _ message: String) -> PigeonError {
    PigeonError(code: code.rawValue, message: message, details: ErrorMsg(code: code.rawValue, message: message, retryable: false))
}

/// Runs a call into the SDK, turning its errors into errors the Dart side understands.
@MainActor
func sdk<T>(_ block: @MainActor () async throws -> T) async throws -> T {
    do {
        return try await block()
    } catch let e as PurpleumeError {
        throw PigeonError(code: e.code.rawValue, message: e.message, details: e.toMsg())
    } catch is CancellationError {
        throw flutterError(.aborted, "cancelled")
    }
}

@MainActor
final class PluginCore {
    let events = EventHandler()
    let flutterApi: PurpleumeFlutterApi
    var rooms: [Int64: Room] = [:]
    var pumps: [Int64: Task<Void, Never>] = [:]
    /// Weak: Flutter owns the platform views and releases them when their widget goes.
    var views: [Int64: WeakView] = [:]

    init(messenger: FlutterBinaryMessenger) {
        flutterApi = PurpleumeFlutterApi(binaryMessenger: messenger)
    }

    func room(_ id: Int64) throws -> Room {
        guard let room = rooms[id] else { throw flutterError(.notConnected, "the room is not connected") }
        return room
    }

    func remotePub(_ id: Int64, _ sid: String) throws -> RemoteTrackPublication {
        for p in try room(id).remoteParticipants.values {
            if let pub = p.publications[sid] { return pub }
        }
        throw flutterError(.notConnected, "the publication is gone")
    }

    /// The track of a publication in the room, local or remote, if it has one now.
    func track(_ roomId: Int64, _ sid: String?) -> Track? {
        guard let sid, let room = rooms[roomId] else { return nil }
        if let pub = room.localParticipant.publications[sid] { return pub.track }
        for p in room.remoteParticipants.values {
            if let t = p.publications[sid]?.track { return t }
        }
        return nil
    }

    func refreshViews(_ roomId: Int64) {
        views = views.filter { $0.value.view != nil }
        for case let v? in views.values.map(\.view) where v.roomId == roomId { v.refresh() }
    }

    /// Leave every room and stop delivering events: the engine is gone.
    func detach() {
        events.sink = nil
        let left = Array(rooms.values)
        rooms.removeAll()
        for pump in pumps.values { pump.cancel() }
        pumps.removeAll()
        views.removeAll()
        for room in left {
            Task { @MainActor in await room.disconnect() }
        }
    }

    /// A room the Dart side lost track of under the same id (a hot restart starts its ids again
    /// at 1): nobody could leave it any more, so leave it now.
    private func replace(_ id: Int64) {
        guard let old = rooms.removeValue(forKey: id) else { return }
        pumps.removeValue(forKey: id)?.cancel()
        Task { @MainActor in await old.disconnect() }
    }

    func connect(_ id: Int64, _ token: String, _ o: ConnectOptionsMsg) async throws -> RoomSnapshotMsg {
        replace(id)
        return try await sdk {
            let api = flutterApi
            let provider: (@Sendable () async throws -> String)? = o.hasTokenProvider
                ? { @Sendable in try await api.getToken(roomId: id) }
                : nil
            let level: LogLevel
            switch o.logLevel {
            case "debug": level = .debug
            case "info": level = .info
            case "error": level = .error
            case "silent": level = .silent
            default: level = .warn
            }
            let room = try await Room.connect(
                token: token,
                options: ConnectOptions(
                    rtcUrl: o.rtcUrl,
                    autoSubscribe: o.autoSubscribe,
                    tokenProvider: provider,
                    reconnect: o.reconnect.map {
                        ReconnectPolicy(maxAttempts: Int($0.maxAttempts), initialDelayMs: Int($0.initialDelayMs), maxDelayMs: Int($0.maxDelayMs))
                    },
                    moderation: ModerationOptions(autoBlur: o.autoBlur),
                    audio: AudioOptions(manageSession: o.manageAudio),
                    logLevel: level,
                    edge: o.edge == "off" ? .off : .auto,
                    apiUrl: o.apiUrl
                )
            )
            rooms[id] = room
            let stream = room.events
            // The pump runs after this call has replied: the Dart side has the
            // room before its first event.
            pumps[id] = Task { @MainActor [weak self] in
                for await event in stream {
                    self?.forward(id, room, event)
                }
            }
            return snapshotOf(room)
        }
    }

    private func forward(_ id: Int64, _ room: Room, _ event: RoomEvent) {
        // A room replaced under its id (see replace) says nothing more to the Dart side, and its
        // end must not take the new room's entry with it.
        guard rooms[id] === room else { return }
        if let msg = eventMsg(id, room, event) {
            events.sink?.success(msg)
        }
        if case .disconnected = event {
            rooms[id] = nil
            pumps[id]?.cancel()
            pumps[id] = nil
        }
        refreshViews(id)
    }
}

/// `PurpleumeHostApi`, calling the core on the main actor.
final class HostApi: PurpleumeHostApi {
    private let core: PluginCore

    init(core: PluginCore) {
        self.core = core
    }

    func connect(roomId: Int64, token: String, options: ConnectOptionsMsg) async throws -> RoomSnapshotMsg {
        try await core.connect(roomId, token, options)
    }

    func disconnect(roomId: Int64) async throws {
        guard let room = await core.rooms[roomId] else { return }
        await room.disconnect()
    }

    func snapshot(roomId: Int64) throws -> RoomSnapshotMsg {
        try MainActor.assumeIsolated { snapshotOf(try core.room(roomId)) }
    }

    func publishCamera(roomId: Int64, options: CameraOptionsMsg) async throws -> PublicationMsg {
        try await sdk { @MainActor in
            let pub = try await core.room(roomId).localParticipant.publishCamera(
                CameraOptions(
                    position: options.facing == "back" ? .back : .front,
                    width: Int(options.width),
                    height: Int(options.height),
                    frameRate: Int(options.frameRate),
                    maxBitrate: options.maxBitrate.map { Int($0) },
                    simulcast: options.simulcast
                )
            )
            core.refreshViews(roomId)
            return publicationMsg(pub)
        }
    }

    func publishMicrophone(roomId: Int64, options: MicrophoneOptionsMsg) async throws -> PublicationMsg {
        try await sdk { @MainActor in
            let pub = try await core.room(roomId).localParticipant.publishMicrophone(
                MicrophoneOptions(
                    echoCancellation: options.echoCancellation,
                    noiseSuppression: options.noiseSuppression,
                    autoGainControl: options.autoGainControl
                )
            )
            return publicationMsg(pub)
        }
    }

    func unpublish(roomId: Int64, trackSid: String) async throws {
        try await sdk { @MainActor in
            let local = try core.room(roomId).localParticipant
            guard let pub = local.publications[trackSid] else { return }
            try await local.unpublish(pub)
            core.refreshViews(roomId)
        }
    }

    func setMuted(roomId: Int64, trackSid: String, muted: Bool) async throws {
        try await sdk { @MainActor in
            let local = try core.room(roomId).localParticipant
            guard let pub = local.publications[trackSid] else { return }
            try await local.setMuted(pub, muted: muted)
        }
    }

    func switchCamera(roomId: Int64) async throws -> String {
        try await sdk { @MainActor in
            let local = try core.room(roomId).localParticipant
            try await local.switchCamera()
            core.refreshViews(roomId)
            return local.cameraPosition == .back ? "back" : "front"
        }
    }

    func subscribe(roomId: Int64, trackSid: String) async throws {
        try await sdk { @MainActor in
            try await core.remotePub(roomId, trackSid).subscribe()
            core.refreshViews(roomId)
        }
    }

    func unsubscribe(roomId: Int64, trackSid: String) async throws {
        try await sdk { @MainActor in
            try await core.remotePub(roomId, trackSid).unsubscribe()
            core.refreshViews(roomId)
        }
    }

    func setQuality(roomId: Int64, trackSid: String, quality: String) async throws {
        try await sdk { @MainActor in
            try core.remotePub(roomId, trackSid).setQuality(VideoQuality(rawValue: quality) ?? .auto)
        }
    }

    func setPriority(roomId: Int64, trackSid: String, priority: Int64) async throws {
        try await sdk { @MainActor in
            try core.remotePub(roomId, trackSid).setPriority(Int(priority))
        }
    }

    func getStats(roomId: Int64) async throws -> StatsMsg {
        try await sdk { @MainActor in
            let s = try await core.room(roomId).stats()
            return StatsMsg(
                rttMs: s.rttMs,
                packetLoss: s.packetLoss,
                bitrateUp: Int64(s.bitrateUp),
                bitrateDown: Int64(s.bitrateDown),
                connectionType: s.connectionType?.rawValue,
                timestamp: Int64(s.timestamp)
            )
        }
    }

    func updateVideoView(viewId: Int64, roomId: Int64, trackSid: String?, fit: String, mirror: Bool?) throws {
        MainActor.assumeIsolated {
            core.views[viewId]?.view?.update(roomId: roomId, trackSid: trackSid, fit: fit, mirror: mirror)
        }
    }
}
