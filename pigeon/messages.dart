// The interface between Dart and the native SDKs (Android `com.purpleume:rtc`,
// iOS `PurpleumeRTC`). After editing this file, regenerate with
//   dart run pigeon --input pigeon/messages.dart
// and commit the generated files.
//
// Enum values cross as their wire strings (`"camera"`, `"flagged"`, ...), the
// same strings the Web SDK and the protocol use, so a value a newer native SDK
// adds does not break an older Dart side.
//
// State lives in the native SDK. Every event carries a snapshot of the room,
// which the Dart side merges into its objects before it hands the event out.
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartPackageName: 'purpleume',
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut: 'android/src/main/kotlin/com/purpleume/flutter/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.purpleume.flutter'),
    swiftOut: 'ios/purpleume/Sources/purpleume/Messages.g.swift',
  ),
)
class ReconnectPolicyMsg {
  ReconnectPolicyMsg({
    required this.maxAttempts,
    required this.initialDelayMs,
    required this.maxDelayMs,
  });
  int maxAttempts;
  int initialDelayMs;
  int maxDelayMs;
}

class ConnectOptionsMsg {
  ConnectOptionsMsg({
    this.rtcUrl,
    required this.autoSubscribe,
    required this.hasTokenProvider,
    this.reconnect,
    required this.autoBlur,
    required this.logLevel,
    required this.manageAudio,
    required this.edge,
    required this.apiUrl,
  });
  String? rtcUrl;
  bool autoSubscribe;

  /// The app gave `ConnectOptions.getToken`: the native side asks
  /// [PurpleumeFlutterApi.getToken] for a fresh token.
  bool hasTokenProvider;

  /// `null` disables reconnection.
  ReconnectPolicyMsg? reconnect;
  bool autoBlur;

  /// `debug`, `info`, `warn`, `error` or `silent`.
  String logLevel;
  bool manageAudio;

  /// `auto` or `off`.
  String edge;
  String apiUrl;
}

class CameraOptionsMsg {
  CameraOptionsMsg({
    required this.facing,
    required this.width,
    required this.height,
    required this.frameRate,
    this.maxBitrate,
    required this.simulcast,
  });

  /// `front` or `back`.
  String facing;
  int width;
  int height;
  int frameRate;
  int? maxBitrate;
  bool simulcast;
}

class MicrophoneOptionsMsg {
  MicrophoneOptionsMsg({
    required this.echoCancellation,
    required this.noiseSuppression,
    required this.autoGainControl,
  });
  bool echoCancellation;
  bool noiseSuppression;
  bool autoGainControl;
}

class LayerMsg {
  LayerMsg({required this.rid, this.width, this.height});
  String rid;
  int? width;
  int? height;
}

class PublicationMsg {
  PublicationMsg({
    required this.sid,
    required this.kind,
    required this.source,
    required this.muted,
    this.mutedByServer,
    this.mutedByPublisher,
    required this.moderation,
    this.moderationPauseReason,
    this.moderationPauseResumesAt,
    this.layers,
    required this.hasTrack,
    required this.subscribed,
    required this.paused,
    required this.quality,
    required this.priority,
  });
  String sid;
  String kind;
  String source;
  bool muted;

  /// Your own publications only (null for remote ones): the server has muted
  /// the track, and you have muted it yourself. `muted` is either of them.
  bool? mutedByServer;
  bool? mutedByPublisher;
  String moderation;

  /// Set exactly while [moderation] is `paused`: why the account's moderation
  /// is paused (`quota`, `review`, or a later value), and when it resumes by
  /// itself in milliseconds since the Unix epoch (null when not known).
  String? moderationPauseReason;
  int? moderationPauseResumesAt;
  List<LayerMsg>? layers;

  /// A playable track is there: always for your own publications, once
  /// subscribed for remote ones.
  bool hasTrack;

  // Remote publications only; false, false, `auto`, 0 for your own.
  bool subscribed;
  bool paused;
  String quality;
  int priority;
}

class ParticipantMsg {
  ParticipantMsg({
    required this.sid,
    required this.identity,
    this.name,
    this.metadata,
    required this.connectionQuality,
    required this.publications,
  });
  String sid;
  String identity;
  String? name;
  String? metadata;
  String connectionQuality;
  List<PublicationMsg> publications;
}

class PermissionsMsg {
  PermissionsMsg({
    required this.canPublish,
    required this.canSubscribe,
    required this.sources,
  });
  bool canPublish;
  bool canSubscribe;
  List<String> sources;
}

class LocalParticipantMsg {
  LocalParticipantMsg({
    required this.participant,
    required this.permissions,
    required this.videoModerated,
    this.unmoderatedReason,
  });
  ParticipantMsg participant;
  PermissionsMsg permissions;
  bool videoModerated;
  String? unmoderatedReason;
}

class ConnectionInfoMsg {
  ConnectionInfoMsg({
    required this.url,
    required this.via,
    this.edgeId,
    this.rttMs,
    this.coreId,
  });
  String url;

  /// `home`, `edge` or `core`.
  String via;
  String? edgeId;
  double? rttMs;
  String? coreId;
}

class ModerationStatusMsg {
  ModerationStatusMsg({
    required this.available,
    required this.failMode,
    this.processedIn,
  });
  bool available;
  String failMode;
  String? processedIn;
}

class RoomSnapshotMsg {
  RoomSnapshotMsg({
    required this.name,
    required this.sid,
    required this.region,
    required this.state,
    required this.connectionInfo,
    required this.moderationStatus,
    required this.localParticipant,
    required this.remoteParticipants,
  });
  String name;
  String sid;
  String region;
  String state;
  ConnectionInfoMsg connectionInfo;
  ModerationStatusMsg moderationStatus;
  LocalParticipantMsg localParticipant;
  List<ParticipantMsg> remoteParticipants;
}

class ErrorMsg {
  ErrorMsg({
    required this.code,
    required this.message,
    required this.retryable,
    this.retryAfterMs,
    this.reason,
    this.limit,
  });
  String code;
  String message;
  bool retryable;
  int? retryAfterMs;
  String? reason;
  String? limit;
}

/// One event of one room. [type] is the Web SDK's event name
/// (`participantJoined`, `trackSubscribed`, `connectionQuality`, ...). The
/// other fields are set as the type needs them.
class RoomEventMsg {
  RoomEventMsg({
    required this.roomId,
    required this.type,
    required this.room,
    this.participantSid,
    this.participant,
    this.trackSid,
    this.publication,
    this.flag,
    this.text1,
    this.text2,
    this.text3,
    this.text4,
    this.number1,
    this.number2,
    this.error,
  });
  int roomId;
  String type;

  /// The room after the event.
  RoomSnapshotMsg room;

  /// The participant concerned, with its state after the event (also for
  /// `participantLeft`, when it is no longer in [room]).
  String? participantSid;
  ParticipantMsg? participant;

  /// The publication concerned, with its state after the event (also for
  /// `trackUnpublished`, when it is no longer in [room]).
  String? trackSid;
  PublicationMsg? publication;

  /// `trackMuted`: muted. `moderationStatus`: available. `reconnected`: resumed.
  bool? flag;

  /// `moderation`: state, category, action, incidentId (with `paused`, the
  /// reason and the date are the publication's moderationPause). `trackModerationStatus`:
  /// moderation, reason, failMode. `moderationStatus`: failMode, processedIn.
  /// `participantLeft`: reason. `trackPaused` / `trackResumed`: reason.
  /// `disconnected`: reason. `connectionQuality`: quality. `limitExceeded`:
  /// limit, message.
  String? text1;
  String? text2;
  String? text3;
  String? text4;

  /// `reconnecting`: attempt, delayMs. `rateLimited`: retryAfterMs.
  int? number1;
  int? number2;

  /// `disconnected`: the error, when there was one.
  ErrorMsg? error;
}

class StatsMsg {
  StatsMsg({
    this.rttMs,
    this.packetLoss,
    required this.bitrateUp,
    required this.bitrateDown,
    this.connectionType,
    required this.timestamp,
  });
  double? rttMs;
  double? packetLoss;
  int bitrateUp;
  int bitrateDown;
  String? connectionType;

  /// Milliseconds since the Unix epoch.
  int timestamp;
}

/// Calls from Dart. Errors come back as `PlatformException` whose `code` is a
/// `PurpleumeErrorCode` wire value and whose `details` is an [ErrorMsg].
/// [roomId] is chosen by the Dart side before [connect].
@HostApi()
abstract class PurpleumeHostApi {
  @async
  RoomSnapshotMsg connect(int roomId, String token, ConnectOptionsMsg options);

  @async
  void disconnect(int roomId);

  RoomSnapshotMsg snapshot(int roomId);

  @async
  PublicationMsg publishCamera(int roomId, CameraOptionsMsg options);

  @async
  PublicationMsg publishMicrophone(int roomId, MicrophoneOptionsMsg options);

  @async
  void unpublish(int roomId, String trackSid);

  @async
  void setMuted(int roomId, String trackSid, bool muted);

  /// Returns the facing now in use: `front` or `back`.
  @async
  String switchCamera(int roomId);

  @async
  void subscribe(int roomId, String trackSid);

  @async
  void unsubscribe(int roomId, String trackSid);

  @async
  void setQuality(int roomId, String trackSid, String quality);

  @async
  void setPriority(int roomId, String trackSid, int priority);

  @async
  StatsMsg getStats(int roomId);

  /// Point a video view (a platform view, by its id) at another track, or
  /// change how it draws. [mirror] `null` means the default: mirrored for your
  /// own front camera.
  void updateVideoView(
    int viewId,
    int roomId,
    String? trackSid,
    String fit,
    bool? mirror,
  );
}

/// Calls from the native side.
@FlutterApi()
abstract class PurpleumeFlutterApi {
  /// A fresh connection token for the room, from `ConnectOptions.getToken`.
  @async
  String getToken(int roomId);
}

/// The events of every room, in order.
@EventChannelApi()
abstract class PurpleumeEventApi {
  RoomEventMsg roomEvents();
}
