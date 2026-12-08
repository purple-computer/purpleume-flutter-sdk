import 'dart:async';

import 'package:flutter/foundation.dart';

import 'enums.dart';
import 'errors.dart';
import 'events.dart';
import 'messages.g.dart';
import 'model.dart';
import 'options.dart';

/// The link to the native SDK: one per app. Tests replace it with
/// [debugSetPlatform].
class _Platform implements PurpleumeFlutterApi {
  _Platform(this.host, this.events) {
    PurpleumeFlutterApi.setUp(this);
  }

  final PurpleumeHostApi host;
  final Stream<RoomEventMsg> events;
  final Map<int, Room> rooms = {};
  StreamSubscription<RoomEventMsg>? _sub;
  int _nextId = 1;

  int register(Room room) {
    final id = _nextId++;
    rooms[id] = room;
    _sub ??= events.listen((e) => rooms[e.roomId]?._onEvent(e));
    return id;
  }

  void unregister(int id) => rooms.remove(id);

  @override
  Future<String> getToken(int roomId) async {
    final get = rooms[roomId]?._options.getToken;
    if (get == null) throw StateError('no getToken for room $roomId');
    return get();
  }
}

_Platform? _platform;

_Platform get _plat => _platform ??= _Platform(PurpleumeHostApi(), roomEvents());

/// Replace the native side, for tests of this package and of apps.
@visibleForTesting
void debugSetPlatform(PurpleumeHostApi host, Stream<RoomEventMsg> events) {
  _platform?._sub?.cancel();
  _platform = _Platform(host, events);
}

/// A connection to one room.
///
/// The room is also a [Listenable]: it notifies after every event, so a
/// [ListenableBuilder] on it redraws when participants, publications or the
/// room's state change.
class Room extends ChangeNotifier implements RoomHost {
  Room._(this._options) {
    roomId = _plat.register(this);
  }

  final ConnectOptions _options;

  @override
  late final int roomId;

  /// Join the room named in [token]. The server is chosen from the token's
  /// region. Returns once joined, with [remoteParticipants] already filled;
  /// nothing is published until you call a `publish*` method.
  ///
  /// [token] is a connection token minted by your server, never an API key.
  ///
  /// Throws [PurpleumeException] `invalidToken`, `unauthorized`, `forbidden`,
  /// `accountSuspended`, `regionAtCapacity`, `rateLimited`, `limitExceeded`,
  /// `connectionFailed`, `timeout`, `aborted`.
  static Future<Room> connect(String token, {ConnectOptions options = const ConnectOptions()}) async {
    final room = Room._(options);
    try {
      final snap = await _plat.host.connect(room.roomId, token, options.toMsg());
      room._apply(snap);
      room._ready = true;
      for (final e in room._early) {
        room._onEvent(e);
      }
      room._early.clear();
      return room;
    } catch (e) {
      _plat.unregister(room.roomId);
      throw PurpleumeException.wrap(e);
    }
  }

  final _events = StreamController<RoomEvent>.broadcast();
  final List<RoomEventMsg> _early = [];
  bool _ready = false;
  bool _closed = false;

  /// Everything the room reports, in order. A broadcast stream: listen as
  /// many times as you like. It closes after [Disconnected].
  Stream<RoomEvent> get events => _events.stream;

  /// The room's name, from the token.
  String name = '';

  /// Server-assigned id of the room session.
  String sid = '';

  /// The region the room lives in.
  String region = '';

  RoomState state = RoomState.connecting;

  /// Where the room is connected.
  ConnectionInfo connectionInfo = const ConnectionInfo(url: '', via: ConnectionVia.home);

  /// Latest moderation availability for this room.
  ModerationStatus moderationStatus = const ModerationStatus(available: true, failMode: ModerationFailMode.open);

  /// You.
  late final LocalParticipant localParticipant;

  /// Everyone else, keyed by identity.
  Map<String, RemoteParticipant> remoteParticipants = const {};

  /// A normalized connection summary.
  Future<RoomStats> getStats() async {
    final s = await guard(() => _plat.host.getStats(roomId));
    return RoomStats(
      rttMs: s.rttMs,
      packetLoss: s.packetLoss,
      bitrateUp: s.bitrateUp,
      bitrateDown: s.bitrateDown,
      connectionType: ConnectionType.of(s.connectionType),
      timestamp: s.timestamp,
    );
  }

  /// Leave the room. [Disconnected] with [DisconnectReason.clientInitiated]
  /// follows. Never throws.
  Future<void> disconnect() async {
    if (_closed) return;
    try {
      await _plat.host.disconnect(roomId);
    } catch (_) {
      // disconnect never throws.
    }
  }

  // --- RoomHost -------------------------------------------------------------

  Future<void> _refresh() async {
    _apply(await _plat.host.snapshot(roomId));
    notifyListeners();
  }

  LocalTrackPublication _localPub(String sid) {
    final pub = localParticipant.publications[sid];
    if (pub == null) {
      throw const PurpleumeException(PurpleumeErrorCode.internal, 'the publication is not in the room');
    }
    return pub;
  }

  @override
  Future<LocalTrackPublication> publishCamera(CameraOptions options) => guard(() async {
        final m = await _plat.host.publishCamera(roomId, options.toMsg());
        await _refresh();
        return _localPub(m.sid);
      });

  @override
  Future<LocalTrackPublication> publishMicrophone(MicrophoneOptions options) => guard(() async {
        final m = await _plat.host.publishMicrophone(roomId, options.toMsg());
        await _refresh();
        return _localPub(m.sid);
      });

  @override
  Future<void> unpublish(String trackSid) => guard(() async {
        await _plat.host.unpublish(roomId, trackSid);
        await _refresh();
      });

  @override
  Future<void> setMuted(String trackSid, bool muted) => guard(() async {
        await _plat.host.setMuted(roomId, trackSid, muted);
        await _refresh();
      });

  @override
  Future<CameraFacing> switchCamera() => guard(() async => CameraFacing.of(await _plat.host.switchCamera(roomId)));

  @override
  Future<Track> subscribe(String trackSid) => guard(() async {
        await _plat.host.subscribe(roomId, trackSid);
        await _refresh();
        for (final p in remoteParticipants.values) {
          final t = p.publications[trackSid]?.track;
          if (t != null) return t;
        }
        throw const PurpleumeException(PurpleumeErrorCode.notConnected, 'the publication is gone');
      });

  @override
  Future<void> unsubscribe(String trackSid) => guard(() async {
        await _plat.host.unsubscribe(roomId, trackSid);
        await _refresh();
      });

  @override
  Future<void> setQuality(String trackSid, VideoQuality quality) => guard(() async {
        await _plat.host.setQuality(roomId, trackSid, quality.value);
        await _refresh();
      });

  @override
  Future<void> setPriority(String trackSid, int priority) => guard(() async {
        await _plat.host.setPriority(roomId, trackSid, priority);
        await _refresh();
      });

  // --- State ------------------------------------------------------------------

  bool _haveLocal = false;

  void _apply(RoomSnapshotMsg s) {
    name = s.name;
    sid = s.sid;
    region = s.region;
    state = RoomState.of(s.state);
    connectionInfo = ConnectionInfo.fromMsg(s.connectionInfo);
    moderationStatus = ModerationStatus.fromMsg(s.moderationStatus);
    final lp = s.localParticipant;
    if (!_haveLocal) {
      localParticipant = LocalParticipant(this, lp.participant.identity, lp.participant.sid);
      _haveLocal = true;
    }
    localParticipant.apply(lp);
    final next = <String, RemoteParticipant>{};
    for (final pm in s.remoteParticipants) {
      final p = remoteParticipants[pm.identity] ?? RemoteParticipant(this, pm.identity, pm.sid);
      p.apply(pm);
      next[pm.identity] = p;
    }
    remoteParticipants = Map.unmodifiable(next);
  }

  /// Finds the participant an event names, in the state after it or, for one
  /// who left, in the state before it.
  Participant _participant(RoomEventMsg e, Map<String, RemoteParticipant> before) {
    final sid = e.participantSid ?? e.participant?.sid;
    if (sid == localParticipant.sid) return localParticipant;
    for (final p in remoteParticipants.values) {
      if (p.sid == sid) return p;
    }
    for (final p in before.values) {
      if (p.sid == sid) {
        if (e.participant != null) p.apply(e.participant!);
        return p;
      }
    }
    final m = e.participant;
    if (m == null) return localParticipant;
    return RemoteParticipant(this, m.identity, m.sid)..apply(m);
  }

  TrackPublication _publication(RoomEventMsg e, Participant p, Map<String, TrackPublication> before) {
    final sid = e.trackSid ?? e.publication?.sid ?? '';
    final now = p.publications[sid];
    if (now != null) return now;
    final old = before[sid];
    final m = e.publication;
    if (old != null) {
      if (m != null) old.apply(m);
      return old;
    }
    if (m == null) {
      throw StateError('event ${e.type} names no publication');
    }
    final kind = TrackKind.of(m.kind);
    final source = TrackSource.of(m.source);
    final pub = p is LocalParticipant
        ? LocalTrackPublication(this, m.sid, kind, source)
        : RemoteTrackPublication(this, m.sid, kind, source);
    return pub..apply(m);
  }

  void _onEvent(RoomEventMsg e) {
    if (!_ready) {
      _early.add(e);
      return;
    }
    if (_closed) return;
    final beforeParticipants = remoteParticipants;
    final beforePubs = <String, TrackPublication>{
      ...localParticipant.publications,
      for (final p in remoteParticipants.values) ...p.publications,
    };
    final beforeTracks = <String, Track>{
      for (final p in remoteParticipants.values)
        for (final pub in p.publications.values)
          if (pub.track != null) pub.sid: pub.track!,
    };
    _apply(e.room);

    RoomEvent? out;
    Participant p() => _participant(e, beforeParticipants);
    TrackPublication pub(Participant of) => _publication(e, of, beforePubs);
    switch (e.type) {
      case 'participantJoined':
        out = ParticipantJoined(p() as RemoteParticipant);
      case 'participantLeft':
        out = ParticipantLeft(p() as RemoteParticipant, e.text1);
      case 'trackPublished':
        final who = p();
        out = TrackPublished(who, pub(who));
      case 'trackUnpublished':
        final who = p();
        out = TrackUnpublished(who, pub(who));
      case 'trackSubscribed':
        final who = p() as RemoteParticipant;
        final rp = pub(who) as RemoteTrackPublication;
        final track = rp.track ?? beforeTracks[rp.sid];
        if (track != null) out = TrackSubscribed(who, rp, track);
      case 'trackUnsubscribed':
        final who = p() as RemoteParticipant;
        final rp = pub(who) as RemoteTrackPublication;
        final track = beforeTracks[rp.sid] ?? Track(this, rp.sid, rp.kind, rp.source, isLocal: false);
        out = TrackUnsubscribed(who, rp, track);
      case 'trackMuted':
        final who = p();
        out = TrackMuted(who, pub(who), e.flag ?? false);
      case 'trackPaused':
        final who = p() as RemoteParticipant;
        out = TrackPaused(who, pub(who) as RemoteTrackPublication, e.text1 ?? 'bandwidth');
      case 'trackResumed':
        final who = p() as RemoteParticipant;
        out = TrackResumed(who, pub(who) as RemoteTrackPublication, e.text1 ?? 'bandwidth');
      case 'moderation':
        final who = p();
        final publication = pub(who);
        final state = ModerationState.of(e.text1);
        // With `paused`, the reason and the date travel as the publication's pause.
        final pause = state == ModerationState.paused ? publication.moderationPause : null;
        out = Moderation(
          who,
          publication,
          state,
          ModerationCategory.of(e.text2),
          ModerationAction.of(e.text3),
          e.text4,
          pause?.reason,
          pause?.resumesAt,
        );
      case 'trackModerationStatus':
        final who = p();
        out = TrackModerationStatus(
          who,
          pub(who),
          TrackModerationState.of(e.text1),
          e.text2,
          ModerationFailMode.of(e.text3),
        );
      case 'moderationStatus':
        out = ModerationStatusChanged(ModerationStatus(
          available: e.flag ?? true,
          failMode: ModerationFailMode.of(e.text1),
          processedIn: e.text2,
        ));
      case 'reconnecting':
        out = Reconnecting(e.number1 ?? 0, e.number2 ?? 0);
      case 'reconnected':
        out = Reconnected(e.flag ?? false);
      case 'disconnected':
        state = RoomState.disconnected;
        out = Disconnected(
          DisconnectReason.of(e.text1),
          e.error == null ? null : PurpleumeException.fromMsg(e.error!),
        );
      case 'connectionQuality':
        out = ConnectionQualityChanged(p(), ConnectionQuality.of(e.text1));
      case 'rateLimited':
        out = RateLimited(e.number1);
      case 'limitExceeded':
        out = LimitExceeded(e.text1 ?? 'unknown', e.text2 ?? '');
    }
    if (out != null) _events.add(out);
    notifyListeners();
    if (out is Disconnected) {
      _closed = true;
      _plat.unregister(roomId);
      _events.close();
    }
  }
}
