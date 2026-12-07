import 'enums.dart';
import 'messages.g.dart';

/// Default REST API base URL, used to look up edges ([EdgeMode.auto]).
const String defaultApiUrl = 'https://api.purpleume.com';

/// Automatic reconnection policy: exponential delays with full jitter from
/// [initialDelayMs] up to [maxDelayMs].
class ReconnectPolicy {
  const ReconnectPolicy({
    this.maxAttempts = 10,
    this.initialDelayMs = 300,
    this.maxDelayMs = 5000,
  });

  /// Attempts before giving up with [DisconnectReason.reconnectFailed].
  final int maxAttempts;

  /// Delay before the first attempt.
  final int initialDelayMs;

  /// Upper bound for the delay between attempts.
  final int maxDelayMs;
}

/// Client-side moderation behaviour.
class ModerationOptions {
  const ModerationOptions({this.autoBlur = true});

  /// Blur a track's [VideoView]s while it is flagged with action `blur`, and
  /// unblur them afterwards. Default `true`.
  ///
  /// On Android the blur is real only on Android 12 (API 31) and later; below
  /// that the view shows an opaque placeholder instead.
  ///
  /// Set to `false` to draw flagged tracks yourself from the `Moderation`
  /// events. This option controls the blur only: a track the server withholds
  /// (action `block`, or not analysed while the fail mode is `closed`) always
  /// gets the placeholder, so the view does not keep showing the last frame.
  final bool autoBlur;
}

/// Options for [Room.connect].
class ConnectOptions {
  const ConnectOptions({
    this.rtcUrl,
    this.autoSubscribe = true,
    this.getToken,
    this.reconnect = const ReconnectPolicy(),
    this.moderation = const ModerationOptions(),
    this.logLevel = LogLevel.warn,
    this.manageAudio = true,
    this.edge = EdgeMode.auto,
    this.apiUrl = defaultApiUrl,
  });

  /// Override the server URL (local development, proxies). By default it is
  /// derived from the token's region.
  final String? rtcUrl;

  /// Subscribe to every remote track as it is published.
  final bool autoSubscribe;

  /// Called when the SDK needs a fresh connection token: on reconnection after
  /// the original token has expired, after the server rejected it, and after a
  /// server restart.
  final Future<String> Function()? getToken;

  /// Reconnection policy, or `null` to disable reconnection.
  final ReconnectPolicy? reconnect;

  final ModerationOptions moderation;
  final LogLevel logLevel;

  /// Let the SDK manage the device's audio while connected (Android: audio mode,
  /// focus and route; iOS: the `AVAudioSession`), and restore it on disconnect.
  /// Set to `false` when the app manages audio itself, for example with CallKit.
  final bool manageAudio;

  /// Choose the node to connect to among the region's edges and cores. With
  /// [EdgeMode.auto] (the default) the SDK measures the region's edges before
  /// connecting and picks the best one. [EdgeMode.off] always connects to the
  /// region's URL. An explicit [rtcUrl] wins over both. [Room.connectionInfo]
  /// says where the room went.
  final EdgeMode edge;

  /// REST API base URL used to look up edges ([EdgeMode.auto]).
  final String apiUrl;

  ConnectOptionsMsg toMsg() => ConnectOptionsMsg(
        rtcUrl: rtcUrl,
        autoSubscribe: autoSubscribe,
        hasTokenProvider: getToken != null,
        reconnect: reconnect == null
            ? null
            : ReconnectPolicyMsg(
                maxAttempts: reconnect!.maxAttempts,
                initialDelayMs: reconnect!.initialDelayMs,
                maxDelayMs: reconnect!.maxDelayMs,
              ),
        autoBlur: moderation.autoBlur,
        logLevel: logLevel.value,
        manageAudio: manageAudio,
        edge: edge.value,
        apiUrl: apiUrl,
      );
}

/// Options for [LocalParticipant.publishCamera].
class CameraOptions {
  const CameraOptions({
    this.facing = CameraFacing.front,
    this.width = 1280,
    this.height = 720,
    this.frameRate = 30,
    this.maxBitrate,
    this.simulcast = true,
  });

  final CameraFacing facing;
  final int width;
  final int height;
  final int frameRate;

  /// Upper bound for the encoded bitrate (all simulcast layers together), bits
  /// per second. Default: chosen from the resolution.
  final int? maxBitrate;

  /// Send several layers of the same picture so the server can give each
  /// subscriber the size its screen and downlink call for: three layers when
  /// the shorter side is at least 540 pixels, two from 270 pixels, a single
  /// encoding below that. [TrackPublication.layers] of the returned
  /// publication says which it was. Set to `false` to send a single encoding.
  final bool simulcast;

  CameraOptionsMsg toMsg() => CameraOptionsMsg(
        facing: facing.value,
        width: width,
        height: height,
        frameRate: frameRate,
        maxBitrate: maxBitrate,
        simulcast: simulcast,
      );
}

/// Options for [LocalParticipant.publishMicrophone].
class MicrophoneOptions {
  const MicrophoneOptions({
    this.echoCancellation = true,
    this.noiseSuppression = true,
    this.autoGainControl = true,
  });

  final bool echoCancellation;
  final bool noiseSuppression;
  final bool autoGainControl;

  MicrophoneOptionsMsg toMsg() => MicrophoneOptionsMsg(
        echoCancellation: echoCancellation,
        noiseSuppression: noiseSuppression,
        autoGainControl: autoGainControl,
      );
}
