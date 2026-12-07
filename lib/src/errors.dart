import 'package:flutter/services.dart';

import 'messages.g.dart';

/// Stable, machine-readable error codes. `value` is the same string the Web,
/// Android and iOS SDKs use.
///
/// Client-side codes:
/// - [invalidToken]: the token is malformed or carries no region.
/// - [unsupportedBrowser]: the device lacks something required (the name is
///   kept for parity with the Web SDK).
/// - [connectionFailed]: the server could not be reached or media could not be
///   established.
/// - [timeout]: an operation did not complete in time.
/// - [notConnected]: the call needs a connected room.
/// - [devicePermissionDenied] / [deviceNotFound] / [deviceInUse]: capture
///   failed. The SDK never shows a permission dialog: ask for the camera and
///   microphone permissions yourself before publishing.
/// - [aborted]: cancelled by `disconnect()` or superseded.
enum PurpleumeErrorCode {
  invalidRequest('invalid_request'),
  invalidToken('invalid_token'),
  unauthorized('unauthorized'),
  forbidden('forbidden'),
  accountSuspended('account_suspended'),
  rateLimited('rate_limited'),
  limitExceeded('limit_exceeded'),
  regionUnknown('region_unknown'),
  regionAtCapacity('region_at_capacity'),
  unsupportedBrowser('unsupported_browser'),
  connectionFailed('connection_failed'),
  timeout('timeout'),
  notConnected('not_connected'),
  devicePermissionDenied('device_permission_denied'),
  deviceNotFound('device_not_found'),
  deviceInUse('device_in_use'),
  aborted('aborted'),
  internal('internal'),
  unknown('unknown');

  const PurpleumeErrorCode(this.value);
  final String value;

  static PurpleumeErrorCode of(String? wire) {
    for (final v in values) {
      if (v.value == wire) return v;
    }
    return unknown;
  }
}

/// The only exception type the SDK throws. Branch on [code]; [message] is for
/// humans and may change.
class PurpleumeException implements Exception {
  const PurpleumeException(
    this.code,
    this.message, {
    this.retryable = false,
    this.retryAfterMs,
    this.reason,
    this.limit,
  });

  final PurpleumeErrorCode code;
  final String message;

  /// True when trying the same call again later can succeed.
  final bool retryable;

  /// Suggested wait before retrying. Set with [PurpleumeErrorCode.rateLimited]
  /// when the server gave one.
  final int? retryAfterMs;

  /// The server's finer reason, when it gave one. Today only
  /// `"moderation_unavailable_in_region"`, with code
  /// [PurpleumeErrorCode.forbidden] on a refused [Room.connect]. Treat unknown
  /// values as opaque.
  final String? reason;

  /// Which limit was hit, when the server named it: `"publish_tracks"`,
  /// `"subscribe_tracks"`, `"room_participants"`, `"project_participants"`,
  /// `"region_capacity"`. Treat unknown values as opaque.
  final String? limit;

  @override
  String toString() => 'PurpleumeException(${code.value}): $message';

  static PurpleumeException fromMsg(ErrorMsg m) => PurpleumeException(
        PurpleumeErrorCode.of(m.code),
        m.message,
        retryable: m.retryable,
        retryAfterMs: m.retryAfterMs,
        reason: m.reason,
        limit: m.limit,
      );

  /// Turns what a platform call threw into a [PurpleumeException].
  static PurpleumeException wrap(Object error) {
    if (error is PurpleumeException) return error;
    if (error is PlatformException) {
      final details = error.details;
      if (details is ErrorMsg) return fromMsg(details);
      return PurpleumeException(
        PurpleumeErrorCode.of(error.code),
        error.message ?? error.code,
      );
    }
    return PurpleumeException(PurpleumeErrorCode.internal, error.toString());
  }
}

/// Runs a platform call and turns its errors into [PurpleumeException].
Future<T> guard<T>(Future<T> Function() call) async {
  try {
    return await call();
  } catch (e) {
    throw PurpleumeException.wrap(e);
  }
}
