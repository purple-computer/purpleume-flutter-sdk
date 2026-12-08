import 'enums.dart';
import 'messages.g.dart';
import 'options.dart';

/// What a participant, a publication or a track asks of its room. [Room]
/// implements it.
abstract interface class RoomHost {
  int get roomId;
  Future<LocalTrackPublication> publishCamera(CameraOptions options);
  Future<LocalTrackPublication> publishMicrophone(MicrophoneOptions options);
  Future<void> unpublish(String trackSid);
  Future<void> setMuted(String trackSid, bool muted);
  Future<CameraFacing> switchCamera();
  Future<Track> subscribe(String trackSid);
  Future<void> unsubscribe(String trackSid);
  Future<void> setQuality(String trackSid, VideoQuality quality);
  Future<void> setPriority(String trackSid, int priority);
}

/// A playable media track: one you publish, or a remote one you are
/// subscribed to. Show video with [VideoView]. Remote audio plays by itself.
class Track {
  Track(this.host, this.sid, this.kind, this.source, {required this.isLocal});

  final RoomHost host;

  /// Server-assigned track id (`tr_...`).
  final String sid;
  final TrackKind kind;
  final TrackSource source;

  /// True for a track you publish.
  final bool isLocal;

  @override
  String toString() => 'Track($sid, ${source.value})';
}

/// One simulcast layer of a video track, lowest resolution first in
/// [TrackPublication.layers]. [rid] is `q` (quarter), `h` (half) or `f` (full
/// resolution). Sizes are hints, `null` when unknown.
class TrackLayer {
  const TrackLayer(this.rid, {this.width, this.height});
  final String rid;
  final int? width;
  final int? height;
}

/// A track a participant has announced to the room.
sealed class TrackPublication {
  TrackPublication(this.host, this.sid, this.kind, this.source);

  final RoomHost host;

  /// Server-assigned track id (`tr_...`). Stable across a resumed reconnect.
  final String sid;
  final TrackKind kind;
  final TrackSource source;

  /// True while the publisher (or the server) has muted the track.
  bool muted = false;

  /// Current moderation state of the track. [TrackModerationState.off] also
  /// once the project's settings stop moderating a published track; its cover
  /// is lifted then.
  TrackModerationState moderation = TrackModerationState.off;

  /// Why the account's moderation is paused, and when it resumes if known.
  /// Set exactly while [moderation] is [TrackModerationState.paused]: the
  /// track is not analysed (with fail mode `open` it keeps flowing, with
  /// `closed` the server holds it back) and its [VideoView]s show no blur and
  /// no placeholder. What to do with such video is your choice.
  ModerationPause? moderationPause;

  /// The simulcast layers of a video track, lowest resolution first. `null`
  /// for audio and for video sent as a single encoding.
  List<TrackLayer>? layers;

  /// The playable track, when there is one.
  Track? get track;

  void apply(PublicationMsg m) {
    muted = m.muted;
    moderation = TrackModerationState.of(m.moderation);
    moderationPause = moderation == TrackModerationState.paused ? ModerationPause.fromMsg(m) : null;
    layers = m.layers?.map((l) => TrackLayer(l.rid, width: l.width, height: l.height)).toList();
  }
}

/// A track you publish. Show [track] with a [VideoView] for a self-view.
final class LocalTrackPublication extends TrackPublication {
  LocalTrackPublication(super.host, super.sid, super.kind, super.source)
      : track = Track(host, sid, kind, source, isLocal: true);

  @override
  final Track track;

  /// True while the server has muted the track (the REST API, for example a
  /// host muting a participant). Only the server can lift it:
  /// [LocalParticipant.setMuted] with `false` throws [PurpleumeException]
  /// `forbidden` meanwhile. [muted] is true as well.
  bool mutedByServer = false;

  /// True while you have muted the track yourself ([LocalParticipant.setMuted],
  /// or the SDK's camera mute while the app is in the background). Kept apart
  /// from [mutedByServer]: you can mute a track the server has muted, and it
  /// stays muted when the server lifts its mute. [muted] is
  /// `mutedByPublisher || mutedByServer`.
  bool mutedByPublisher = false;

  @override
  void apply(PublicationMsg m) {
    super.apply(m);
    mutedByServer = m.mutedByServer ?? false;
    mutedByPublisher = m.mutedByPublisher ?? false;
  }
}

/// A track published by a remote participant.
final class RemoteTrackPublication extends TrackPublication {
  RemoteTrackPublication(super.host, super.sid, super.kind, super.source);

  /// True when subscribed, or when a subscription is being established.
  bool subscribed = false;

  /// True while the server has stopped sending this subscription because the
  /// downlink cannot carry it. Show a placeholder; the subscription stays.
  bool paused = false;

  /// Highest quality wanted for this subscription. Default [VideoQuality.auto].
  VideoQuality quality = VideoQuality.auto;

  /// Bandwidth priority among your video subscriptions: higher values are
  /// served first when the downlink is short. Default `0`.
  int priority = 0;

  Track? _track;

  /// The remote track; set from `TrackSubscribed` until `TrackUnsubscribed`.
  @override
  Track? get track => _track;

  @override
  void apply(PublicationMsg m) {
    super.apply(m);
    subscribed = m.subscribed;
    paused = m.paused;
    quality = VideoQuality.of(m.quality);
    priority = m.priority;
    if (!m.hasTrack) {
      _track = null;
    } else {
      _track ??= Track(host, sid, kind, source, isLocal: false);
    }
  }

  /// Start receiving the track. Returns the track once it can be shown;
  /// returns at once when already subscribed.
  ///
  /// Throws [PurpleumeException] `forbidden`, `notConnected`, `limitExceeded`,
  /// `timeout`.
  Future<Track> subscribe() => host.subscribe(sid);

  /// Stop receiving the track. No-op when not subscribed.
  Future<void> unsubscribe() => host.unsubscribe(sid);

  /// Change the highest quality wanted. Takes effect at the next keyframe of
  /// the chosen layer. Remembered for later subscriptions of this publication.
  /// No effect on audio and on tracks with a single encoding.
  Future<void> setQuality(VideoQuality quality) => host.setQuality(sid, quality);

  /// Change [priority]. Give visible or pinned tracks a higher value than
  /// off-screen ones.
  Future<void> setPriority(int priority) => host.setPriority(sid, priority);
}

/// Someone in the room. [LocalParticipant] is you, [RemoteParticipant]
/// everyone else.
sealed class Participant {
  Participant(this.host, this.identity, this.sid);

  final RoomHost host;

  /// Your id for the participant, from the token. Unique within the room.
  final String identity;

  /// Server-assigned id of this participant session (`pa_...`). Changes when a
  /// reconnect could not resume.
  String sid;
  String? name;
  String? metadata;

  /// Latest connection quality. `good` until the first measurement.
  ConnectionQuality connectionQuality = ConnectionQuality.good;

  bool get isLocal;

  /// The participant's publications, keyed by track sid.
  Map<String, TrackPublication> get publications;

  /// First publication with the given source, if any.
  TrackPublication? getPublication(TrackSource source) {
    for (final p in publications.values) {
      if (p.source == source) return p;
    }
    return null;
  }

  void applyFields(ParticipantMsg m) {
    sid = m.sid;
    name = m.name;
    metadata = m.metadata;
    connectionQuality = ConnectionQuality.of(m.connectionQuality);
  }
}

/// A participant other than you.
final class RemoteParticipant extends Participant {
  RemoteParticipant(super.host, super.identity, super.sid);

  @override
  bool get isLocal => false;

  @override
  Map<String, RemoteTrackPublication> publications = const {};

  @override
  RemoteTrackPublication? getPublication(TrackSource source) =>
      super.getPublication(source) as RemoteTrackPublication?;

  void apply(ParticipantMsg m) {
    applyFields(m);
    final next = <String, RemoteTrackPublication>{};
    for (final pm in m.publications) {
      final pub = publications[pm.sid] ??
          RemoteTrackPublication(host, pm.sid, TrackKind.of(pm.kind), TrackSource.of(pm.source));
      pub.apply(pm);
      next[pm.sid] = pub;
    }
    publications = Map.unmodifiable(next);
  }
}

/// What the connection token allows you to do.
class ParticipantPermissions {
  const ParticipantPermissions({
    required this.canPublish,
    required this.canSubscribe,
    required this.sources,
  });
  final bool canPublish;
  final bool canSubscribe;
  final List<TrackSource> sources;
}

/// You. Obtained from [Room.localParticipant].
///
/// The `publish*` methods throw [PurpleumeException] with `forbidden` when the
/// token does not allow the source, `notConnected` when the room is not
/// connected, `limitExceeded` when a plan limit is hit, `invalidRequest` when
/// the source is already published, and `timeout`. Capture errors:
/// `devicePermissionDenied` (the permission is not granted; the SDK never asks
/// for it), `deviceNotFound`, `deviceInUse`.
final class LocalParticipant extends Participant {
  LocalParticipant(super.host, super.identity, super.sid);

  @override
  bool get isLocal => true;

  @override
  Map<String, LocalTrackPublication> publications = const {};

  /// What the token allows.
  ParticipantPermissions permissions = const ParticipantPermissions(
    canPublish: false,
    canSubscribe: false,
    sources: [],
  );

  /// True while video you publish is being analysed by moderation.
  bool videoModerated = false;

  /// Set when your project asked for your video to be moderated and it is not:
  /// `"remote_not_allowed"` or `"region_none"`. Treat unknown values as opaque.
  String? unmoderatedReason;

  @override
  LocalTrackPublication? getPublication(TrackSource source) =>
      super.getPublication(source) as LocalTrackPublication?;

  void apply(LocalParticipantMsg m) {
    applyFields(m.participant);
    permissions = ParticipantPermissions(
      canPublish: m.permissions.canPublish,
      canSubscribe: m.permissions.canSubscribe,
      sources: m.permissions.sources.map(TrackSource.of).toList(),
    );
    videoModerated = m.videoModerated;
    unmoderatedReason = m.unmoderatedReason;
    final next = <String, LocalTrackPublication>{};
    for (final pm in m.participant.publications) {
      final pub = publications[pm.sid] ??
          LocalTrackPublication(host, pm.sid, TrackKind.of(pm.kind), TrackSource.of(pm.source));
      pub.apply(pm);
      next[pm.sid] = pub;
    }
    publications = Map.unmodifiable(next);
  }

  /// Capture the camera and publish it. The camera permission must be granted
  /// already.
  Future<LocalTrackPublication> publishCamera([CameraOptions options = const CameraOptions()]) =>
      host.publishCamera(options);

  /// Capture the microphone and publish it. The microphone permission must be
  /// granted already.
  Future<LocalTrackPublication> publishMicrophone([MicrophoneOptions options = const MicrophoneOptions()]) =>
      host.publishMicrophone(options);

  /// Stop publishing one publication. No-op when it is not published.
  Future<void> unpublish(LocalTrackPublication publication) => host.unpublish(publication.sid);

  /// Stop publishing every publication with the given source.
  Future<void> unpublishSource(TrackSource source) async {
    for (final p in publications.values.where((p) => p.source == source).toList()) {
      await host.unpublish(p.sid);
    }
  }

  /// Mute or unmute one publication. A muted track stays published but sends
  /// no media.
  ///
  /// Unmuting a track the server has muted
  /// ([LocalTrackPublication.mutedByServer]) throws [PurpleumeException]
  /// `forbidden` and changes nothing; muting it is allowed, and your mute then
  /// stays when the server lifts its own.
  Future<void> setMuted(LocalTrackPublication publication, bool muted) => host.setMuted(publication.sid, muted);

  /// Mute or unmute every publication with the given source.
  Future<void> setSourceMuted(TrackSource source, bool muted) async {
    for (final p in publications.values.where((p) => p.source == source).toList()) {
      await host.setMuted(p.sid, muted);
    }
  }

  /// Switch the published camera between front and back. Returns the facing
  /// now in use.
  ///
  /// Throws [PurpleumeException] `notConnected` when no camera is published,
  /// `deviceNotFound` when the device has a single camera.
  Future<CameraFacing> switchCamera() => host.switchCamera();
}

/// Where a room is connected, from [Room.connectionInfo].
class ConnectionInfo {
  const ConnectionInfo({required this.url, required this.via, this.edgeId, this.rttMs, this.coreId});

  /// Signaling URL of the node in use (or last tried while connecting).
  final String url;
  final ConnectionVia via;

  /// Id of the edge, when [via] is [ConnectionVia.edge].
  final String? edgeId;

  /// Median round-trip time measured to this endpoint when it was chosen.
  final double? rttMs;

  /// Id of the core, when [via] is [ConnectionVia.core].
  final String? coreId;

  static ConnectionInfo fromMsg(ConnectionInfoMsg m) => ConnectionInfo(
        url: m.url,
        via: ConnectionVia.of(m.via),
        edgeId: m.edgeId,
        rttMs: m.rttMs,
        coreId: m.coreId,
      );
}

/// Why the account's moderation is paused, and when it resumes by itself.
class ModerationPause {
  const ModerationPause({required this.reason, this.resumesAt});

  /// `"quota"` (the Free plan's moderation minutes or the free allowance are
  /// used up) or `"review"` (the account's sign-up is under review). Treat
  /// other values as opaque.
  final String reason;

  /// When moderation resumes by itself (the next billing period, with
  /// `"quota"`), in UTC; `null` when no date is known.
  final DateTime? resumesAt;

  static ModerationPause fromMsg(PublicationMsg m) => ModerationPause(
        reason: m.moderationPauseReason ?? '',
        resumesAt: m.moderationPauseResumesAt == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m.moderationPauseResumesAt!, isUtc: true),
      );

  @override
  bool operator ==(Object other) => other is ModerationPause && other.reason == reason && other.resumesAt == resumesAt;

  @override
  int get hashCode => Object.hash(reason, resumesAt);

  @override
  String toString() => 'ModerationPause(reason: $reason, resumesAt: $resumesAt)';
}

/// Latest moderation availability for a room, and where its frames are analysed.
class ModerationStatus {
  const ModerationStatus({required this.available, required this.failMode, this.processedIn});

  /// False while moderation is unavailable.
  final bool available;

  /// What happens to moderated video while unavailable.
  final ModerationFailMode failMode;

  /// Region whose moderation service analyses the frames right now; `null`
  /// when the server did not say, or while frames are analysed nowhere.
  final String? processedIn;

  static ModerationStatus fromMsg(ModerationStatusMsg m) => ModerationStatus(
        available: m.available,
        failMode: ModerationFailMode.of(m.failMode),
        processedIn: m.processedIn,
      );
}

/// Connection summary from [Room.getStats]. Values are `null` until measured.
class RoomStats {
  const RoomStats({
    this.rttMs,
    this.packetLoss,
    required this.bitrateUp,
    required this.bitrateDown,
    this.connectionType,
    required this.timestamp,
  });
  final double? rttMs;

  /// Fraction (0-1) of packets lost over the last few seconds, the worse of
  /// sending and receiving.
  final double? packetLoss;
  final int bitrateUp;
  final int bitrateDown;
  final ConnectionType? connectionType;

  /// Milliseconds since the Unix epoch.
  final int timestamp;
}
