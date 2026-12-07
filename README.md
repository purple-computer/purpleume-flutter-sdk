# purpleUMe SDK for Flutter

Client SDK for [purpleUMe](https://purpleume.com), real-time video with built-in video moderation,
for Flutter apps on Android and iOS.

It wraps the purpleUMe [Android SDK](https://github.com/purple-computer/purpleume-android-sdk) and
[iOS SDK](https://github.com/purple-computer/purpleume-ios-sdk): connecting, reconnecting,
simulcast, statistics and the moderation cover are theirs. The names are those of the Web, Android
and iOS SDKs: `Room.connect(token)`, participants, publications, events and errors.

> Preview release (`0.1.0-beta.0`). Screen sharing and messages are not available yet.

## Requirements

- Flutter 3.44 or later, with Swift Package Manager on (the default from 3.44). The iOS SDK is
  distributed with Swift Package Manager only.
- Android 7.0 (API 24) or later, compiled with API 36.1 or later. iOS 15 or later.
- Not in the same app as `flutter_webrtc`: both bring their own WebRTC library.

## Install

```sh
flutter pub add purpleume
```

The Android SDK is published at `https://purpleume.com/maven`, not on Maven Central. Add it to the
repositories of your app, in `android/build.gradle.kts`:

```kotlin
allprojects {
    repositories {
        google()
        mavenCentral()
        maven("https://purpleume.com/maven")
    }
}
```

Camera and microphone permissions are the app's; the SDK never asks for them:

- Android: `CAMERA`, `RECORD_AUDIO` and `MODIFY_AUDIO_SETTINGS` in `AndroidManifest.xml`, requested
  at run time before publishing (for example with `permission_handler`).
- iOS: `NSCameraUsageDescription` and `NSMicrophoneUsageDescription` in `Info.plist`. iOS asks the
  user the first time the camera or the microphone starts.

## Join a room and show video

Mint the connection token on your server with a server SDK
([Server SDKs](https://purpleume.com/docs/server-sdks/)); your API key never reaches the app.

```dart
import 'package:flutter/material.dart';
import 'package:purpleume/purpleume.dart';

class Call extends StatefulWidget {
  const Call({super.key, required this.token});
  final String token;

  @override
  State<Call> createState() => _CallState();
}

class _CallState extends State<Call> {
  Room? room;

  @override
  void initState() {
    super.initState();
    () async {
      final r = await Room.connect(widget.token);
      setState(() => room = r);
      await r.localParticipant.publishCamera();
      await r.localParticipant.publishMicrophone();
    }();
  }

  @override
  void dispose() {
    room?.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = room;
    if (r == null) return const Center(child: CircularProgressIndicator());
    // The room notifies after every event: rebuild from its state.
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) => GridView.count(
        crossAxisCount: 2,
        children: [
          VideoView(track: r.localParticipant.getPublication(TrackSource.camera)?.track),
          for (final p in r.remoteParticipants.values)
            VideoView(track: p.getPublication(TrackSource.camera)?.track),
        ],
      ),
    );
  }
}
```

Received audio plays by itself. Events are a stream:

```dart
room.events.listen((e) {
  switch (e) {
    case TrackSubscribed(:final participant, :final track):
      print('${participant.identity} ${track.source}');
    case Disconnected(:final reason):
      print('left: ${reason.value}');
    default:
      break;
  }
});
```

Errors are `PurpleumeException` with a `code` (`PurpleumeErrorCode`), the same codes as the other
SDKs.

## VideoView

`VideoView(track: ..., fit: VideoFit.cover, mirror: null)` places the native SDK's own video view
(Android `TextureViewRenderer`, iOS `VideoView`) with a platform view. `fit` is `cover` (crop) or
`contain` (bars). `mirror: null` mirrors your own front camera only.

## Video and moderation

A track flagged with the action `blur` is blurred in its `VideoView`s (on Android, a real blur from
Android 12; below that, an opaque cover). A track the server withholds (action `block`) is covered.
The `Moderation` and `TrackModerationStatus` events and `publication.moderation` are those of the
other SDKs. Set `ConnectOptions(moderation: ModerationOptions(autoBlur: false))` to draw your own
cover for blurred tracks.

## Differences from the native SDKs

- No adaptive stream: choose the quality of a subscription with `setQuality` and `setPriority`.
- `publishScreen`, `publishTrack`, messages, regions and RTT measurement are not available yet.
- In the iOS simulator, which has no camera, `publishCamera` throws `deviceNotFound`.

## License

Apache License 2.0. See `LICENSE` and `NOTICE`.
