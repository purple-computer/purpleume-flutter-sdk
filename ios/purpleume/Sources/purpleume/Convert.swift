import PurpleumeRTC

// The SDK's objects as the messages of pigeon/messages.dart. Enums cross as
// their wire strings.

extension PurpleumeError {
    func toMsg() -> ErrorMsg {
        ErrorMsg(
            code: code.rawValue,
            message: message,
            retryable: retryable,
            retryAfterMs: retryAfterMs.map { Int64($0) },
            reason: reason,
            limit: limit
        )
    }
}

@MainActor
func publicationMsg(_ p: TrackPublication) -> PublicationMsg {
    let remote = p as? RemoteTrackPublication
    let local = p as? LocalTrackPublication
    return PublicationMsg(
        sid: p.sid,
        kind: p.kind.rawValue,
        source: p.source.rawValue,
        muted: p.muted,
        mutedByServer: local?.mutedByServer,
        mutedByPublisher: local?.mutedByPublisher,
        moderation: p.moderation.rawValue,
        moderationPauseReason: p.moderationPause?.reason,
        moderationPauseResumesAt: p.moderationPause?.resumesAt.map { Int64(($0.timeIntervalSince1970 * 1000).rounded()) },
        layers: p.layers?.map { LayerMsg(rid: $0.rid, width: $0.width.map { Int64($0) }, height: $0.height.map { Int64($0) }) },
        hasTrack: p.track != nil,
        subscribed: remote?.subscribed ?? false,
        paused: remote?.paused ?? false,
        quality: remote?.quality.rawValue ?? "auto",
        priority: Int64(remote?.priority ?? 0)
    )
}

@MainActor
func participantMsg(_ p: Participant) -> ParticipantMsg {
    let pubs: [TrackPublication]
    if let local = p as? LocalParticipant {
        pubs = Array(local.publications.values)
    } else if let remote = p as? RemoteParticipant {
        pubs = Array(remote.publications.values)
    } else {
        pubs = []
    }
    return ParticipantMsg(
        sid: p.sid,
        identity: p.identity,
        name: p.name,
        metadata: p.metadata,
        connectionQuality: p.connectionQuality.rawValue,
        publications: pubs.map(publicationMsg)
    )
}

@MainActor
func snapshotOf(_ room: Room) -> RoomSnapshotMsg {
    let info = room.connectionInfo
    let mod = room.moderationStatus
    let local = room.localParticipant
    return RoomSnapshotMsg(
        name: room.name,
        sid: room.sid,
        region: room.region,
        state: room.state.rawValue,
        connectionInfo: ConnectionInfoMsg(
            url: info.url.absoluteString,
            via: info.via.rawValue,
            edgeId: info.edgeId,
            rttMs: info.rttMs,
            coreId: info.coreId
        ),
        moderationStatus: ModerationStatusMsg(available: mod.available, failMode: mod.failMode.rawValue, processedIn: mod.processedIn),
        localParticipant: LocalParticipantMsg(
            participant: participantMsg(local),
            permissions: PermissionsMsg(
                canPublish: local.permissions.canPublish,
                canSubscribe: local.permissions.canSubscribe,
                sources: local.permissions.sources.map(\.rawValue)
            ),
            videoModerated: local.videoModerated,
            unmoderatedReason: local.unmoderatedReason
        ),
        remoteParticipants: room.remoteParticipants.values.map(participantMsg)
    )
}

/// `nil` for events the Dart side does not have (the iOS-only audio events).
@MainActor
func eventMsg(_ roomId: Int64, _ room: Room, _ e: RoomEvent) -> RoomEventMsg? {
    let snap = snapshotOf(room)
    func msg(
        _ type: String,
        _ participant: Participant? = nil,
        _ publication: TrackPublication? = nil,
        flag: Bool? = nil,
        text1: String? = nil,
        text2: String? = nil,
        text3: String? = nil,
        text4: String? = nil,
        number1: Int? = nil,
        number2: Int? = nil,
        error: PurpleumeError? = nil
    ) -> RoomEventMsg {
        RoomEventMsg(
            roomId: roomId,
            type: type,
            room: snap,
            participantSid: participant?.sid,
            participant: participant.map(participantMsg),
            trackSid: publication?.sid,
            publication: publication.map(publicationMsg),
            flag: flag,
            text1: text1,
            text2: text2,
            text3: text3,
            text4: text4,
            number1: number1.map { Int64($0) },
            number2: number2.map { Int64($0) },
            error: error?.toMsg()
        )
    }
    switch e {
    case let .participantJoined(p): return msg("participantJoined", p)
    case let .participantLeft(p, reason): return msg("participantLeft", p, text1: reason)
    case let .trackPublished(p, pub): return msg("trackPublished", p, pub)
    case let .trackUnpublished(p, pub): return msg("trackUnpublished", p, pub)
    case let .trackSubscribed(p, pub, _): return msg("trackSubscribed", p, pub)
    case let .trackUnsubscribed(p, pub, _): return msg("trackUnsubscribed", p, pub)
    case let .trackMuted(p, pub, muted): return msg("trackMuted", p, pub, flag: muted)
    case let .trackPaused(p, pub, reason): return msg("trackPaused", p, pub, text1: reason)
    case let .trackResumed(p, pub, reason): return msg("trackResumed", p, pub, text1: reason)
    case let .moderation(p, pub, state, category, action, incidentId, _, _):
        // With `paused`, the reason and the date cross as the publication's moderationPause.
        return msg("moderation", p, pub, text1: state.rawValue, text2: category.rawValue, text3: action.rawValue, text4: incidentId)
    case let .trackModerationStatus(p, pub, moderation, reason, failMode):
        return msg("trackModerationStatus", p, pub, text1: moderation.rawValue, text2: reason, text3: failMode.rawValue)
    case let .moderationStatus(s):
        return msg("moderationStatus", flag: s.available, text1: s.failMode.rawValue, text2: s.processedIn)
    case let .reconnecting(attempt, delayMs): return msg("reconnecting", number1: attempt, number2: delayMs)
    case let .reconnected(resumed): return msg("reconnected", flag: resumed)
    case let .disconnected(reason, error): return msg("disconnected", text1: reason.rawValue, error: error)
    case let .connectionQuality(p, quality): return msg("connectionQuality", p, text1: quality.rawValue)
    case let .rateLimited(retryAfterMs): return msg("rateLimited", number1: retryAfterMs)
    case let .limitExceeded(limit, message): return msg("limitExceeded", text1: limit, text2: message)
    default: return nil
    }
}
