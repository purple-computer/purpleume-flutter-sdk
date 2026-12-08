import 'enums.dart';
import 'errors.dart';
import 'model.dart';

/// Everything a [Room] reports, collected from [Room.events]. The event set
/// and the field names match the Web SDK's events and the native SDKs'
/// `RoomEvent`. Events may be added in minor versions: keep a default branch
/// when you switch on them.
sealed class RoomEvent {
  const RoomEvent();
}

/// A remote participant joined. Not emitted for participants already present
/// at connect.
final class ParticipantJoined extends RoomEvent {
  const ParticipantJoined(this.participant);
  final RemoteParticipant participant;
}

/// A remote participant left. Their tracks were unpublished first.
final class ParticipantLeft extends RoomEvent {
  const ParticipantLeft(this.participant, [this.reason]);
  final RemoteParticipant participant;

  /// The server's `participantLeft.reason`: `"left"`, `"kicked"`, `"banned"`,
  /// `"replaced"`, `"timeout"`, `"room_closed"`, `"account_suspended"`,
  /// `"moderation"`, `"server_restart"`, `"free_allowance_exhausted"`, or a
  /// value added later (treat unknown values like `"left"`). `null` when the
  /// SDK found the participant gone itself, after a reconnect.
  final String? reason;
}

/// A publication appeared (local or remote).
final class TrackPublished extends RoomEvent {
  const TrackPublished(this.participant, this.publication);
  final Participant participant;
  final TrackPublication publication;
}

/// A publication went away (local or remote).
final class TrackUnpublished extends RoomEvent {
  const TrackUnpublished(this.participant, this.publication);
  final Participant participant;
  final TrackPublication publication;
}

/// A remote track is ready to show.
final class TrackSubscribed extends RoomEvent {
  const TrackSubscribed(this.participant, this.publication, this.track);
  final RemoteParticipant participant;
  final RemoteTrackPublication publication;
  final Track track;
}

/// A remote track stopped being received.
final class TrackUnsubscribed extends RoomEvent {
  const TrackUnsubscribed(this.participant, this.publication, this.track);
  final RemoteParticipant participant;
  final RemoteTrackPublication publication;
  final Track track;
}

/// A publication was muted or unmuted, by its publisher or by the server. For
/// your own publications it also fires when who holds the mute changes
/// ([LocalTrackPublication.mutedByServer],
/// [LocalTrackPublication.mutedByPublisher]) while [muted] stays the same.
final class TrackMuted extends RoomEvent {
  const TrackMuted(this.participant, this.publication, this.muted);
  final Participant participant;
  final TrackPublication publication;
  final bool muted;
}

/// The server stopped sending a subscribed video track: the downlink cannot
/// carry it. [reason] is `"bandwidth"` today.
final class TrackPaused extends RoomEvent {
  const TrackPaused(this.participant, this.publication, this.reason);
  final RemoteParticipant participant;
  final RemoteTrackPublication publication;
  final String reason;
}

/// A paused track is being sent again. Not emitted when the pause ends because
/// the subscription ended.
final class TrackResumed extends RoomEvent {
  const TrackResumed(this.participant, this.publication, this.reason);
  final RemoteParticipant participant;
  final RemoteTrackPublication publication;
  final String reason;
}

/// A video track was flagged or cleared, or the account's moderation was
/// paused or resumed. The participant may be you: your own tracks are
/// moderated too.
///
/// [ModerationState.paused]: the Free plan's moderation minutes or free
/// allowance are used up, or the sign-up is under review. The track keeps
/// flowing and is not analysed; the SDK shows no blur and no placeholder.
/// [reason] and [resumesAt] say why and until when, as
/// `publication.moderationPause` does. [ModerationState.resumed]: analysed
/// again, `publication.moderation` is [TrackModerationState.clear]. With
/// `paused` and `resumed`, [category] is [ModerationCategory.unknown] and
/// [action] is [ModerationAction.notify]: ignore them.
final class Moderation extends RoomEvent {
  const Moderation(this.participant, this.publication, this.state, this.category, this.action,
      [this.incidentId, this.reason, this.resumesAt]);
  final Participant participant;
  final TrackPublication publication;
  final ModerationState state;
  final ModerationCategory category;
  final ModerationAction action;

  /// The moderation incident on the server (`inc_...`), the same id as in
  /// webhooks and the REST API. `null` when the server gave none.
  final String? incidentId;

  /// With [ModerationState.paused]: why, `"quota"` or `"review"` (treat other
  /// values as opaque). `null` with the other states.
  final String? reason;

  /// With [ModerationState.paused]: when moderation resumes by itself (UTC);
  /// `null` when no date is known, and with the other states.
  final DateTime? resumesAt;
}

/// One video track stopped being analysed, or is analysed again, while
/// moderation as a whole is available. While [moderation] is
/// [TrackModerationState.unavailable] and [failMode] is
/// [ModerationFailMode.closed], the server withholds the track and its
/// [VideoView]s show a placeholder. [moderation] is [TrackModerationState.off]
/// when the project's settings no longer moderate the track.
final class TrackModerationStatus extends RoomEvent {
  const TrackModerationStatus(this.participant, this.publication, this.moderation, this.reason, this.failMode);
  final Participant participant;
  final TrackPublication publication;
  final TrackModerationState moderation;

  /// With `unavailable`: why the track is not analysed (`"project_concurrency"`,
  /// `"node_concurrency"`, `"remote_not_allowed"`, `"region_none"`,
  /// `"unsupported_codec"`, ...). Treat unknown values as opaque.
  final String? reason;
  final ModerationFailMode failMode;
}

/// Moderation became unavailable or recovered for this room, or the region
/// that analyses its frames changed (the Web SDK's `moderationStatus`).
final class ModerationStatusChanged extends RoomEvent {
  const ModerationStatusChanged(this.status);
  final ModerationStatus status;
}

/// The connection was lost and a reconnect attempt is starting. Emitted once
/// per attempt.
final class Reconnecting extends RoomEvent {
  const Reconnecting(this.attempt, this.delayMs);
  final int attempt;
  final int delayMs;
}

/// The connection is back. `resumed == false` means the SDK joined again: sids
/// changed, your tracks were republished and subscriptions restored.
final class Reconnected extends RoomEvent {
  const Reconnected(this.resumed);
  final bool resumed;
}

/// The room ended. Final; emitted exactly once per room.
final class Disconnected extends RoomEvent {
  const Disconnected(this.reason, [this.error]);
  final DisconnectReason reason;
  final PurpleumeException? error;
}

/// A participant's connection quality changed (the Web SDK's
/// `connectionQuality`).
final class ConnectionQualityChanged extends RoomEvent {
  const ConnectionQualityChanged(this.participant, this.quality);
  final Participant participant;
  final ConnectionQuality quality;
}

/// The server throttled this client. The room stays connected.
final class RateLimited extends RoomEvent {
  const RateLimited(this.retryAfterMs);
  final int? retryAfterMs;
}

/// A plan or project limit stopped an operation. The room stays connected.
/// [limit] is `"publish_tracks"` or `"subscribe_tracks"` today, or `"unknown"`.
/// Treat unknown values as opaque.
final class LimitExceeded extends RoomEvent {
  const LimitExceeded(this.limit, this.message);
  final String limit;
  final String message;
}
