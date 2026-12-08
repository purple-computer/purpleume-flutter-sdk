// Vocabulary shared with the Web SDK (sdk/js/src/api.ts), the native SDKs and
// the REST API. Every enum carries the wire string in `value`. Enums may gain
// members in minor versions: keep a default branch when you switch on one.

T _of<T extends Enum>(List<T> values, String? wire, String Function(T) value, T fallback) {
  for (final v in values) {
    if (value(v) == wire) return v;
  }
  return fallback;
}

/// What a track captures.
enum TrackSource {
  camera('camera'),
  microphone('microphone'),
  screen('screen');

  const TrackSource(this.value);
  final String value;

  static TrackSource of(String wire) => _of(values, wire, (v) => v.value, camera);
}

/// Media kind of a track.
enum TrackKind {
  audio('audio'),
  video('video');

  const TrackKind(this.value);
  final String value;

  static TrackKind of(String wire) => _of(values, wire, (v) => v.value, video);
}

/// Category a video track was flagged for. [unknown] stands for a category
/// this SDK version does not know.
enum ModerationCategory {
  sexual('sexual'),
  violence('violence'),
  dangerous('dangerous'),
  unknown('unknown');

  const ModerationCategory(this.value);
  final String value;

  static ModerationCategory of(String? wire) => _of(values, wire, (v) => v.value, unknown);
}

/// Action the project configured for a moderation category.
///
/// - [notify]: event only.
/// - [blur]: the SDK blurs the track's [VideoView]s while it is flagged (see
///   [ModerationOptions.autoBlur]).
/// - [block]: the server stops forwarding the track; its [VideoView]s show an
///   opaque placeholder meanwhile.
/// - [disconnect]: the server removes the participant.
enum ModerationAction {
  notify('notify'),
  blur('blur'),
  block('block'),
  disconnect('disconnect');

  const ModerationAction(this.value);
  final String value;

  /// An unknown action is treated as `notify`.
  static ModerationAction of(String? wire) => _of(values, wire, (v) => v.value, notify);
}

/// What a [Moderation] event says about a track. [paused]: the account's
/// moderation was paused; the track is not analysed and follows the project's
/// fail mode (`open`: it keeps flowing; `closed`: it is held back) (the
/// event's `reason` and `resumesAt` say why and until when). [resumed]: it is
/// analysed again (the publication is [TrackModerationState.clear]).
enum ModerationState {
  flagged('flagged'),
  clear('clear'),
  paused('paused'),
  resumed('resumed');

  const ModerationState(this.value);
  final String value;

  static ModerationState of(String? wire) => _of(values, wire, (v) => v.value, clear);
}

/// Moderation state of a publication. [off]: not moderated. [unavailable]: the
/// track is not being analysed (see [RoomEvent]s `ModerationStatusChanged` and
/// `TrackModerationStatus`); with fail mode [ModerationFailMode.closed] the
/// server withholds it meanwhile. [paused]: the account's moderation is paused
/// (`TrackPublication.moderationPause` says why); the track is not analysed
/// (fail mode `open`: it keeps flowing; `closed`: the server holds it back)
/// and is never blurred or covered.
enum TrackModerationState {
  off('off'),
  clear('clear'),
  flagged('flagged'),
  unavailable('unavailable'),
  paused('paused');

  const TrackModerationState(this.value);
  final String value;

  static TrackModerationState of(String? wire) => _of(values, wire, (v) => v.value, off);
}

/// What happens to moderated video while moderation is unavailable.
enum ModerationFailMode {
  open('open'),
  closed('closed');

  const ModerationFailMode(this.value);
  final String value;

  /// An unknown fail mode is `open`.
  static ModerationFailMode of(String? wire) => wire == 'closed' ? closed : open;
}

/// How media reaches the server. [relay] means through a TURN relay.
enum ConnectionType {
  udp('udp'),
  tcp('tcp'),
  relay('relay');

  const ConnectionType(this.value);
  final String value;

  static ConnectionType? of(String? wire) {
    for (final v in values) {
      if (v.value == wire) return v;
    }
    return null;
  }
}

/// Coarse quality of a participant's connection. [lost] means no media is flowing.
enum ConnectionQuality {
  excellent('excellent'),
  good('good'),
  poor('poor'),
  lost('lost');

  const ConnectionQuality(this.value);
  final String value;

  static ConnectionQuality of(String? wire) => _of(values, wire, (v) => v.value, good);
}

/// Log verbosity of the native SDK (Logcat on Android, the unified log on iOS).
enum LogLevel {
  debug('debug'),
  info('info'),
  warn('warn'),
  error('error'),
  silent('silent');

  const LogLevel(this.value);
  final String value;
}

/// Lifecycle of a [Room]: `connecting` -> `connected` <-> `reconnecting` ->
/// `disconnected`. `disconnected` is final; call [Room.connect] again for a new
/// room object.
enum RoomState {
  connecting('connecting'),
  connected('connected'),
  reconnecting('reconnecting'),
  disconnected('disconnected');

  const RoomState(this.value);
  final String value;

  static RoomState of(String? wire) => _of(values, wire, (v) => v.value, connected);
}

/// Highest quality wanted for a video subscription. [low] is the lowest
/// simulcast layer, [medium] the middle one, [high] and [auto] the best one;
/// the server never sends more than the downlink can carry.
enum VideoQuality {
  low('low'),
  medium('medium'),
  high('high'),
  auto('auto');

  const VideoQuality(this.value);
  final String value;

  static VideoQuality of(String? wire) => _of(values, wire, (v) => v.value, auto);
}

/// Front or back camera.
enum CameraFacing {
  front('front'),
  back('back');

  const CameraFacing(this.value);
  final String value;

  static CameraFacing of(String? wire) => wire == 'back' ? back : front;
}

/// Why a room ended. [serverRestart] and [idleTimeout] are reported only when
/// automatic reconnection is disabled.
enum DisconnectReason {
  clientInitiated('client_initiated'),
  kicked('kicked'),
  roomClosed('room_closed'),
  replaced('replaced'),
  unauthorized('unauthorized'),
  forbidden('forbidden'),
  rateLimited('rate_limited'),
  regionAtCapacity('region_at_capacity'),
  protocolError('protocol_error'),
  serverRestart('server_restart'),
  idleTimeout('idle_timeout'),
  reconnectFailed('reconnect_failed'),
  unknown('unknown');

  const DisconnectReason(this.value);
  final String value;

  static DisconnectReason of(String? wire) => _of(values, wire, (v) => v.value, unknown);
}

/// See [ConnectOptions.edge].
enum EdgeMode {
  /// Measure the region's edges (and its cores, a cover) and connect to the best edge.
  auto('auto'),

  /// Always connect to the region's URL.
  off('off');

  const EdgeMode(this.value);
  final String value;
}

/// Which kind of node a room is connected to ([ConnectionInfo.via]).
enum ConnectionVia {
  /// The region's own URL: the last resort.
  home('home'),

  /// One of the region's edge nodes: the normal case.
  edge('edge'),

  /// One of the region's cores, directly: a cover while no edge can be used.
  core('core');

  const ConnectionVia(this.value);
  final String value;

  static ConnectionVia of(String? wire) => _of(values, wire, (v) => v.value, home);
}

/// How a [VideoView] fills its box.
enum VideoFit {
  /// Fill the box, cropping the picture if needed.
  cover('cover'),

  /// Show the whole picture, with bars if needed.
  contain('contain');

  const VideoFit(this.value);
  final String value;
}
