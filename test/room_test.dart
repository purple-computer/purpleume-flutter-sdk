import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purpleume/purpleume.dart';
import 'package:purpleume/src/messages.g.dart';
import 'package:purpleume/src/room.dart' show debugSetPlatform;

// The native side, faked: it keeps a room as messages and answers with
// snapshots of it, as the plugins do.

PublicationMsg pub(String sid,
        {String kind = 'video',
        String source = 'camera',
        bool track = false,
        bool muted = false,
        bool? mutedByServer,
        bool? mutedByPublisher,
        String moderation = 'clear',
        String? pauseReason,
        int? pauseResumesAt}) =>
    PublicationMsg(
      sid: sid,
      kind: kind,
      source: source,
      muted: muted,
      mutedByServer: mutedByServer,
      mutedByPublisher: mutedByPublisher,
      moderation: moderation,
      moderationPauseReason: pauseReason,
      moderationPauseResumesAt: pauseResumesAt,
      hasTrack: track,
      subscribed: track,
      paused: false,
      quality: 'auto',
      priority: 0,
    );

ParticipantMsg part(String identity, String sid, [List<PublicationMsg> pubs = const []]) =>
    ParticipantMsg(sid: sid, identity: identity, connectionQuality: 'good', publications: pubs);

class FakeHost extends PurpleumeHostApi {
  List<ParticipantMsg> remotes = [part('bob', 'pa_bob', [pub('tr_bob_cam')])];
  List<PublicationMsg> locals = [];
  String state = 'connected';
  Object? connectError;
  final calls = <String>[];

  RoomSnapshotMsg snap() => RoomSnapshotMsg(
        name: 'demo',
        sid: 'rm_1',
        region: 'global',
        state: state,
        connectionInfo: ConnectionInfoMsg(url: 'wss://e1.example/rtc', via: 'edge', edgeId: 'sjc-e1'),
        moderationStatus: ModerationStatusMsg(available: true, failMode: 'open'),
        localParticipant: LocalParticipantMsg(
          participant: part('me', 'pa_me', locals),
          permissions: PermissionsMsg(canPublish: true, canSubscribe: true, sources: ['camera', 'microphone']),
          videoModerated: true,
        ),
        remoteParticipants: remotes,
      );

  @override
  Future<RoomSnapshotMsg> connect(int roomId, String token, ConnectOptionsMsg options) async {
    calls.add('connect $roomId $token');
    if (connectError != null) throw connectError!;
    return snap();
  }

  @override
  Future<RoomSnapshotMsg> snapshot(int roomId) async => snap();

  @override
  Future<PublicationMsg> publishCamera(int roomId, CameraOptionsMsg options) async {
    calls.add('publishCamera ${options.facing} ${options.width}x${options.height}');
    final p = pub('tr_me_cam', track: true);
    locals = [...locals, p];
    return p;
  }

  @override
  Future<void> subscribe(int roomId, String trackSid) async {
    calls.add('subscribe $trackSid');
    remotes = [part('bob', 'pa_bob', [pub(trackSid, track: true)])];
  }

  /// What the native side refuses `setMuted` with, when anything.
  PlatformException? muteError;

  @override
  Future<void> setMuted(int roomId, String trackSid, bool muted) async {
    calls.add('setMuted $trackSid $muted');
    if (muteError != null) throw muteError!;
  }

  @override
  Future<void> setQuality(int roomId, String trackSid, String quality) async => calls.add('setQuality $trackSid $quality');

  @override
  Future<void> disconnect(int roomId) async => calls.add('disconnect $roomId');
}

RoomEventMsg ev(FakeHost host, String type,
        {int roomId = 1, ParticipantMsg? participant, PublicationMsg? publication, bool? flag, String? text1, ErrorMsg? error}) =>
    RoomEventMsg(
      roomId: roomId,
      type: type,
      room: host.snap(),
      participantSid: participant?.sid,
      participant: participant,
      trackSid: publication?.sid,
      publication: publication,
      flag: flag,
      text1: text1,
      error: error,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeHost host;
  late StreamController<RoomEventMsg> native;

  setUp(() {
    host = FakeHost();
    native = StreamController<RoomEventMsg>();
    debugSetPlatform(host, native.stream);
  });

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  test('connect fills the room from the snapshot', () async {
    final room = await Room.connect('tok');
    expect(host.calls.single, startsWith('connect '));
    expect(room.name, 'demo');
    expect(room.state, RoomState.connected);
    expect(room.connectionInfo.via, ConnectionVia.edge);
    expect(room.connectionInfo.edgeId, 'sjc-e1');
    expect(room.localParticipant.identity, 'me');
    expect(room.localParticipant.permissions.sources, [TrackSource.camera, TrackSource.microphone]);
    expect(room.localParticipant.videoModerated, isTrue);
    final bob = room.remoteParticipants['bob']!;
    expect(bob.sid, 'pa_bob');
    final cam = bob.getPublication(TrackSource.camera)!;
    expect(cam.sid, 'tr_bob_cam');
    expect(cam.track, isNull);
    expect(cam.moderation, TrackModerationState.clear);
  });

  test('a refused connect throws PurpleumeException with the native details', () async {
    host.connectError = PlatformException(
      code: 'forbidden',
      message: 'no moderation here',
      details: ErrorMsg(code: 'forbidden', message: 'no moderation here', retryable: false, reason: 'moderation_unavailable_in_region'),
    );
    await expectLater(
      Room.connect('tok'),
      throwsA(isA<PurpleumeException>()
          .having((e) => e.code, 'code', PurpleumeErrorCode.forbidden)
          .having((e) => e.reason, 'reason', 'moderation_unavailable_in_region')),
    );
  });

  test('events update the objects and keep their identity', () async {
    final room = await Room.connect('tok');
    final bob = room.remoteParticipants['bob']!;
    final cam = bob.publications['tr_bob_cam']! ;
    final events = <RoomEvent>[];
    room.events.listen(events.add);
    var notified = 0;
    room.addListener(() => notified++);

    // Bob's camera is subscribed: the same publication gets a track.
    host.remotes = [part('bob', 'pa_bob', [pub('tr_bob_cam', track: true)])];
    native.add(ev(host, 'trackSubscribed', participant: host.remotes.first, publication: host.remotes.first.publications.first));
    await flush();
    final sub = events.last as TrackSubscribed;
    expect(sub.participant, same(bob));
    expect(sub.publication, same(cam));
    expect(sub.track, same(cam.track));
    expect(sub.track.isLocal, isFalse);
    final track = sub.track;

    // Muted.
    host.remotes = [part('bob', 'pa_bob', [pub('tr_bob_cam', track: true, muted: true)])];
    native.add(ev(host, 'trackMuted', participant: host.remotes.first, publication: host.remotes.first.publications.first, flag: true));
    await flush();
    expect((events.last as TrackMuted).muted, isTrue);
    expect(cam.muted, isTrue);
    expect(cam.track, same(track), reason: 'a mute keeps the track object');

    // Unsubscribed: the event carries the track that was shown.
    host.remotes = [part('bob', 'pa_bob', [pub('tr_bob_cam', muted: true)])];
    native.add(ev(host, 'trackUnsubscribed', participant: host.remotes.first, publication: host.remotes.first.publications.first));
    await flush();
    final unsub = events.last as TrackUnsubscribed;
    expect(unsub.track, same(track));
    expect(cam.track, isNull);

    // Unpublished, then Bob leaves: the events carry the objects that are gone.
    final gonePub = host.remotes.first.publications.first;
    host.remotes = [part('bob', 'pa_bob')];
    native.add(ev(host, 'trackUnpublished', participant: host.remotes.first, publication: gonePub));
    await flush();
    expect((events.last as TrackUnpublished).publication, same(cam));
    expect(bob.publications, isEmpty);

    final goneBob = host.remotes.first;
    host.remotes = [];
    native.add(ev(host, 'participantLeft', participant: goneBob, text1: 'kicked'));
    await flush();
    expect((events.last as ParticipantLeft).participant, same(bob));
    expect((events.last as ParticipantLeft).reason, 'kicked');
    expect(room.remoteParticipants, isEmpty);

    // Carol joins.
    host.remotes = [part('carol', 'pa_carol')];
    native.add(ev(host, 'participantJoined', participant: host.remotes.first));
    await flush();
    expect((events.last as ParticipantJoined).participant, same(room.remoteParticipants['carol']));
    expect(notified, 6);
  });

  test('publishCamera returns the publication in the room, with its track', () async {
    final room = await Room.connect('tok');
    final cam = await room.localParticipant.publishCamera(const CameraOptions(facing: CameraFacing.back, width: 640, height: 360));
    expect(host.calls.last, 'publishCamera back 640x360');
    expect(cam, same(room.localParticipant.getPublication(TrackSource.camera)));
    expect(cam.track.isLocal, isTrue);
    expect(cam.track.sid, 'tr_me_cam');

    // The trackPublished event that follows finds the same object.
    final events = <RoomEvent>[];
    room.events.listen(events.add);
    native.add(ev(host, 'trackPublished', participant: host.snap().localParticipant.participant, publication: host.locals.first));
    await flush();
    final e = events.single as TrackPublished;
    expect(e.participant, same(room.localParticipant));
    expect(e.publication, same(cam));
  });

  test('subscribe returns the track; setQuality goes through', () async {
    final room = await Room.connect('tok');
    final pub = room.remoteParticipants['bob']!.publications['tr_bob_cam']!;
    final track = await pub.subscribe();
    expect(track, same(pub.track));
    expect(pub.subscribed, isTrue);
    await pub.setQuality(VideoQuality.low);
    expect(host.calls.last, 'setQuality tr_bob_cam low');
  });

  test('events that arrive before connect returns are applied after it', () async {
    final future = Room.connect('tok');
    host.remotes = [...host.remotes, part('carol', 'pa_carol')];
    native.add(ev(host, 'participantJoined', participant: host.remotes.last));
    final room = await future;
    final events = <RoomEvent>[];
    room.events.listen(events.add);
    await flush();
    expect(room.remoteParticipants.keys, containsAll(['bob', 'carol']));
  });

  test('disconnected is the last event and closes the stream', () async {
    final room = await Room.connect('tok');
    final events = <RoomEvent>[];
    final done = Completer<void>();
    room.events.listen(events.add, onDone: done.complete);
    host.state = 'disconnected';
    native.add(ev(host, 'disconnected', text1: 'kicked', error: ErrorMsg(code: 'forbidden', message: 'removed', retryable: false)));
    native.add(ev(host, 'connectionQuality', participant: host.remotes.first, text1: 'poor'));
    await done.future;
    final d = events.single as Disconnected;
    expect(d.reason, DisconnectReason.kicked);
    expect(d.error?.code, PurpleumeErrorCode.forbidden);
    expect(room.state, RoomState.disconnected);
    await room.disconnect();
    expect(host.calls.where((c) => c.startsWith('disconnect')), isEmpty, reason: 'nothing to leave');
  });

  test('a value a newer native SDK adds does not break the Dart side', () async {
    final room = await Room.connect('tok');
    final events = <RoomEvent>[];
    room.events.listen(events.add);
    native.add(RoomEventMsg(roomId: 1, type: 'somethingNew', room: host.snap()));
    native.add(RoomEventMsg(
      roomId: 1,
      type: 'moderation',
      room: host.snap(),
      participantSid: 'pa_bob',
      trackSid: 'tr_bob_cam',
      text1: 'flagged',
      text2: 'brand_new_category',
      text3: 'brand_new_action',
    ));
    await flush();
    final m = events.single as Moderation;
    expect(m.category, ModerationCategory.unknown);
    expect(m.action, ModerationAction.notify);
    expect(m.participant, same(room.remoteParticipants['bob']));
    expect(m.incidentId, isNull);
  });

  test('moderation carries the incident id; participantLeft without a reason', () async {
    final room = await Room.connect('tok');
    final events = <RoomEvent>[];
    room.events.listen(events.add);
    native.add(RoomEventMsg(
      roomId: 1,
      type: 'moderation',
      room: host.snap(),
      participantSid: 'pa_bob',
      trackSid: 'tr_bob_cam',
      text1: 'flagged',
      text2: 'sexual',
      text3: 'blur',
      text4: 'inc_123',
    ));
    await flush();
    final m = events.single as Moderation;
    expect(m.incidentId, 'inc_123');
    expect(m.action, ModerationAction.blur);

    final goneBob = host.remotes.first;
    host.remotes = [];
    native.add(ev(host, 'participantLeft', participant: goneBob));
    await flush();
    expect((events.last as ParticipantLeft).reason, isNull);
  });

  test('your own publication tells the mute of the server from your own; an unmute it refuses throws forbidden', () async {
    final room = await Room.connect('tok');
    final cam = await room.localParticipant.publishCamera();
    final events = <RoomEvent>[];
    room.events.listen(events.add);
    final me = host.snap().localParticipant.participant;
    host.locals = [pub('tr_me_cam', track: true, muted: true, mutedByServer: true, mutedByPublisher: false)];
    native.add(ev(host, 'trackMuted', participant: me, publication: host.locals.first, flag: true));
    await flush();
    expect(cam.muted, isTrue);
    expect(cam.mutedByServer, isTrue);
    expect(cam.mutedByPublisher, isFalse);
    expect((events.last as TrackMuted).publication, same(cam));

    host.muteError = PlatformException(
      code: 'forbidden',
      message: 'the server muted this track; only the server can unmute it',
      details: ErrorMsg(code: 'forbidden', message: 'the server muted this track; only the server can unmute it', retryable: false),
    );
    await expectLater(
      room.localParticipant.setMuted(cam, false),
      throwsA(isA<PurpleumeException>().having((e) => e.code, 'code', PurpleumeErrorCode.forbidden)),
    );
    host.muteError = null;

    // You mute it too; the server lifts its mute; yours stays.
    await room.localParticipant.setMuted(cam, true);
    expect(host.calls.last, 'setMuted tr_me_cam true');
    host.locals = [pub('tr_me_cam', track: true, muted: true, mutedByServer: false, mutedByPublisher: true)];
    native.add(ev(host, 'trackMuted', participant: me, publication: host.locals.first, flag: true));
    await flush();
    expect(cam.muted, isTrue);
    expect(cam.mutedByServer, isFalse);
    expect(cam.mutedByPublisher, isTrue);
  });

  test('a track the settings stop moderating is off', () async {
    final room = await Room.connect('tok');
    final cam = room.remoteParticipants['bob']!.publications['tr_bob_cam']!;
    final events = <RoomEvent>[];
    room.events.listen(events.add);
    host.remotes = [part('bob', 'pa_bob', [pub('tr_bob_cam', moderation: 'off')])];
    native.add(RoomEventMsg(
      roomId: 1,
      type: 'trackModerationStatus',
      room: host.snap(),
      participantSid: 'pa_bob',
      trackSid: 'tr_bob_cam',
      text1: 'off',
      text3: 'open',
    ));
    await flush();
    final e = events.single as TrackModerationStatus;
    expect(e.moderation, TrackModerationState.off);
    expect(e.publication, same(cam));
    expect(cam.moderation, TrackModerationState.off);
  });

  test('a pause of the moderation reaches the event and the publication; a resume clears it', () async {
    final room = await Room.connect('tok');
    final cam = room.remoteParticipants['bob']!.publications['tr_bob_cam']!;
    final events = <RoomEvent>[];
    room.events.listen(events.add);
    final resumesAt = DateTime.utc(2027, 1, 7);
    host.remotes = [
      part('bob', 'pa_bob', [pub('tr_bob_cam', moderation: 'paused', pauseReason: 'quota', pauseResumesAt: resumesAt.millisecondsSinceEpoch)])
    ];
    native.add(RoomEventMsg(
      roomId: 1,
      type: 'moderation',
      room: host.snap(),
      participantSid: 'pa_bob',
      trackSid: 'tr_bob_cam',
      text1: 'paused',
    ));
    await flush();
    final paused = events.single as Moderation;
    expect(paused.state, ModerationState.paused);
    expect(paused.reason, 'quota');
    expect(paused.resumesAt, resumesAt);
    expect(paused.resumesAt!.isUtc, isTrue);
    expect(paused.category, ModerationCategory.unknown);
    expect(paused.action, ModerationAction.notify);
    expect(paused.publication, same(cam));
    expect(cam.moderation, TrackModerationState.paused);
    expect(cam.moderationPause, ModerationPause(reason: 'quota', resumesAt: resumesAt));

    // An unknown reason is passed through; no date.
    host.remotes = [part('bob', 'pa_bob', [pub('tr_bob_cam', moderation: 'paused', pauseReason: 'a_reason_from_the_future')])];
    native.add(RoomEventMsg(roomId: 1, type: 'moderation', room: host.snap(), participantSid: 'pa_bob', trackSid: 'tr_bob_cam', text1: 'paused'));
    await flush();
    expect((events.last as Moderation).reason, 'a_reason_from_the_future');
    expect((events.last as Moderation).resumesAt, isNull);
    expect(cam.moderationPause, const ModerationPause(reason: 'a_reason_from_the_future'));

    host.remotes = [part('bob', 'pa_bob', [pub('tr_bob_cam', moderation: 'clear')])];
    native.add(RoomEventMsg(roomId: 1, type: 'moderation', room: host.snap(), participantSid: 'pa_bob', trackSid: 'tr_bob_cam', text1: 'resumed'));
    await flush();
    final resumed = events.last as Moderation;
    expect(resumed.state, ModerationState.resumed);
    expect(resumed.reason, isNull);
    expect(resumed.resumesAt, isNull);
    expect(cam.moderation, TrackModerationState.clear);
    expect(cam.moderationPause, isNull);

    // Flagged carries no reason, as before.
    host.remotes = [part('bob', 'pa_bob', [pub('tr_bob_cam', moderation: 'flagged')])];
    native.add(RoomEventMsg(
        roomId: 1, type: 'moderation', room: host.snap(), participantSid: 'pa_bob', trackSid: 'tr_bob_cam', text1: 'flagged', text2: 'sexual', text3: 'blur'));
    await flush();
    final flagged = events.last as Moderation;
    expect(flagged.state, ModerationState.flagged);
    expect(flagged.category, ModerationCategory.sexual);
    expect(flagged.reason, isNull);
    expect(events, hasLength(4));
  });

  test('a track that is paused when you join is paused without an event', () async {
    host.remotes = [
      part('bob', 'pa_bob', [pub('tr_bob_cam', moderation: 'paused', pauseReason: 'review')])
    ];
    final room = await Room.connect('tok');
    final cam = room.remoteParticipants['bob']!.publications['tr_bob_cam']!;
    expect(cam.moderation, TrackModerationState.paused);
    expect(cam.moderationPause, const ModerationPause(reason: 'review'));
  });
}
