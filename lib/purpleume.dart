/// purpleUMe rooms for Flutter apps on Android and iOS.
///
/// ```dart
/// final room = await Room.connect(token);
/// room.events.listen((e) {
///   if (e is TrackSubscribed) setState(() => remote = e.track);
/// });
/// final camera = await room.localParticipant.publishCamera();
/// await room.localParticipant.publishMicrophone();
/// // VideoView(track: camera.track)
/// ```
library;

export 'src/enums.dart';
export 'src/errors.dart' show PurpleumeErrorCode, PurpleumeException;
export 'src/events.dart';
export 'src/model.dart' hide RoomHost;
export 'src/options.dart' hide defaultApiUrl;
export 'src/room.dart' show Room;
export 'src/video_view.dart' show VideoView;
export 'src/version.dart';
