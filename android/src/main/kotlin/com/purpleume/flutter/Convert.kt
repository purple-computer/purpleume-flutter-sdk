package com.purpleume.flutter

import com.purpleume.rtc.LocalParticipant
import com.purpleume.rtc.LocalTrackPublication
import com.purpleume.rtc.Participant
import com.purpleume.rtc.PurpleumeException
import com.purpleume.rtc.RemoteTrackPublication
import com.purpleume.rtc.Room
import com.purpleume.rtc.RoomEvent
import com.purpleume.rtc.TrackPublication

// The SDK's objects as the messages of pigeon/messages.dart. Enums cross as
// their wire strings.

internal fun errorMsg(code: String, message: String, retryable: Boolean) = ErrorMsg(code, message, retryable)

internal fun PurpleumeException.toMsg() =
    ErrorMsg(code.value, message ?: code.value, retryable, retryAfterMs, reason, limit)

internal fun publicationMsg(p: TrackPublication): PublicationMsg {
    val remote = p as? RemoteTrackPublication
    val local = p as? LocalTrackPublication
    return PublicationMsg(
        sid = p.sid,
        kind = p.kind.value,
        source = p.source.value,
        muted = p.muted,
        mutedByServer = local?.mutedByServer,
        mutedByPublisher = local?.mutedByPublisher,
        moderation = p.moderation.value,
        moderationPauseReason = p.moderationPause?.reason,
        moderationPauseResumesAt = p.moderationPause?.resumesAt,
        layers = p.layers?.map { LayerMsg(it.rid, it.width?.toLong(), it.height?.toLong()) },
        hasTrack = p.track != null,
        subscribed = remote?.subscribed ?: false,
        paused = remote?.paused ?: false,
        quality = remote?.quality?.value ?: "auto",
        priority = (remote?.priority ?: 0).toLong(),
    )
}

internal fun participantMsg(p: Participant) = ParticipantMsg(
    sid = p.sid,
    identity = p.identity,
    name = p.name,
    metadata = p.metadata,
    connectionQuality = p.connectionQuality.value,
    publications = p.publications.values.map(::publicationMsg),
)

internal fun localMsg(p: LocalParticipant) = LocalParticipantMsg(
    participant = participantMsg(p),
    permissions = PermissionsMsg(p.permissions.canPublish, p.permissions.canSubscribe, p.permissions.sources.map { it.value }),
    videoModerated = p.videoModerated,
    unmoderatedReason = p.unmoderatedReason,
)

internal fun snapshotOf(room: Room): RoomSnapshotMsg {
    val info = room.connectionInfo
    val mod = room.moderationStatus
    return RoomSnapshotMsg(
        name = room.name,
        sid = room.sid,
        region = room.region,
        state = room.state.value.value,
        connectionInfo = ConnectionInfoMsg(info.url, info.via.name.lowercase(), info.edgeId, info.rttMs, info.coreId),
        moderationStatus = ModerationStatusMsg(mod.available, mod.failMode.value, mod.processedIn),
        localParticipant = localMsg(room.localParticipant),
        remoteParticipants = room.remoteParticipants.values.map(::participantMsg),
    )
}

internal fun eventMsg(roomId: Long, room: Room, e: RoomEvent): RoomEventMsg {
    val snap = snapshotOf(room)
    fun msg(
        type: String,
        participant: Participant? = null,
        publication: TrackPublication? = null,
        flag: Boolean? = null,
        text1: String? = null,
        text2: String? = null,
        text3: String? = null,
        text4: String? = null,
        number1: Long? = null,
        number2: Long? = null,
        error: ErrorMsg? = null,
    ) = RoomEventMsg(
        roomId = roomId,
        type = type,
        room = snap,
        participantSid = participant?.sid,
        participant = participant?.let(::participantMsg),
        trackSid = publication?.sid,
        publication = publication?.let(::publicationMsg),
        flag = flag,
        text1 = text1,
        text2 = text2,
        text3 = text3,
        text4 = text4,
        number1 = number1,
        number2 = number2,
        error = error,
    )
    return when (e) {
        is RoomEvent.ParticipantJoined -> msg("participantJoined", e.participant)
        is RoomEvent.ParticipantLeft -> msg("participantLeft", e.participant, text1 = e.reason)
        is RoomEvent.TrackPublished -> msg("trackPublished", e.participant, e.publication)
        is RoomEvent.TrackUnpublished -> msg("trackUnpublished", e.participant, e.publication)
        is RoomEvent.TrackSubscribed -> msg("trackSubscribed", e.participant, e.publication)
        is RoomEvent.TrackUnsubscribed -> msg("trackUnsubscribed", e.participant, e.publication)
        is RoomEvent.TrackMuted -> msg("trackMuted", e.participant, e.publication, flag = e.muted)
        is RoomEvent.TrackPaused -> msg("trackPaused", e.participant, e.publication, text1 = e.reason)
        is RoomEvent.TrackResumed -> msg("trackResumed", e.participant, e.publication, text1 = e.reason)
        // With PAUSED, the reason and the date cross as the publication's moderationPause.
        is RoomEvent.Moderation ->
            msg("moderation", e.participant, e.publication, text1 = e.state.value, text2 = e.category?.value, text3 = e.action?.value, text4 = e.incidentId)
        is RoomEvent.TrackModerationStatus ->
            msg("trackModerationStatus", e.participant, e.publication, text1 = e.moderation.value, text2 = e.reason, text3 = e.failMode.value)
        is RoomEvent.ModerationStatus -> msg("moderationStatus", flag = e.available, text1 = e.failMode.value, text2 = e.processedIn)
        is RoomEvent.Reconnecting -> msg("reconnecting", number1 = e.attempt.toLong(), number2 = e.delayMs)
        is RoomEvent.Reconnected -> msg("reconnected", flag = e.resumed)
        is RoomEvent.Disconnected -> msg("disconnected", text1 = e.reason.value, error = e.error?.toMsg())
        is RoomEvent.ConnectionQualityChanged -> msg("connectionQuality", e.participant, text1 = e.quality.value)
        is RoomEvent.RateLimited -> msg("rateLimited", number1 = e.retryAfterMs)
        is RoomEvent.LimitExceeded -> msg("limitExceeded", text1 = e.limit, text2 = e.message)
    }
}
