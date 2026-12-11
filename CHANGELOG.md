## 0.1.0-beta.4

- Wraps the purpleUMe Android SDK 0.1.0-beta.5 and iOS SDK 0.1.0-beta.6 (before: 0.1.0-beta.4 and
  0.1.0-beta.5).
- iOS: with `manageAudio: false`, the category options and mode the app set on `AVAudioSession`
  (with the category `playAndRecord`) stay as they are when the microphone or playout starts.
  Before, WebRTC put back its own options.
- A publish that times out says where it stood: whether an offer carried the track and how long
  the exchange with the server has been waiting.

## 0.1.0-beta.3

- Wraps the purpleUMe Android SDK 0.1.0-beta.4 and iOS SDK 0.1.0-beta.5 (before: 0.1.0-beta.3 and
  0.1.0-beta.4).
- A connection that never opened says which host had no WebSocket connection and that a proxy, a
  firewall or a VPN may be blocking it, with the address of the network test
  (https://purpleume.com/network-test/). The code stays `connectionFailed`.

## 0.1.0-beta.2

- Android: 0.1.0-beta.1 did not compile (`Unresolved reference 'LocalTrackPublication'` in
  `Convert.kt`). The missing import is added. iOS was not affected.

## 0.1.0-beta.1

- Wraps the purpleUMe Android SDK 0.1.0-beta.3 and iOS SDK 0.1.0-beta.4 (before: 0.1.0-beta.2 and
  0.1.0-beta.3). The native side reads properties that the earlier versions do not have.
- `LocalTrackPublication.mutedByServer` and `mutedByPublisher`: the server's mute and your own are
  kept apart, as in the Web SDK. While the server mutes a track, `setMuted(publication, false)`
  throws `forbidden` at once and changes nothing; a track you muted yourself stays muted when the
  server lifts its mute.
- A track the project's moderation settings stop moderating is `TrackModerationState.off`, with
  its cover removed (`TrackModerationStatus` with `off`).
- Paused moderation: `ModerationState.paused` / `resumed` and `TrackModerationState.paused`. While
  the account's moderation is paused (Free plan limit, or the sign-up under review), the
  `Moderation` event carries `reason` and `resumesAt` (`DateTime?`, UTC), and
  `publication.moderationPause` (`ModerationPause`) holds the same. No video is analysed; with fail
  mode `open` it keeps flowing (with `closed` the server holds it back), without a cover.
- Connecting with a `roomId` that is still in use disconnects the old room first; the old room's
  last events no longer remove the new one.
- iOS: when the Flutter engine detaches (for example on hot restart), every room is disconnected,
  as on Android.
- Android: the purpleUMe Maven repository is used only for `com.purpleume` (`exclusiveContent`).
- When one location has several edge nodes, every participant of a room joins the same one of
  them, chosen from the room name (from the Android and iOS SDKs).

## 0.1.0-beta.0

- First preview: join a room, publish the camera and the microphone, subscribe, mute, switch the
  camera, statistics, reconnection, and `VideoView` with the moderation cover. Wraps the purpleUMe
  Android SDK 0.1.0-beta.2 and iOS SDK 0.1.0-beta.3. `ParticipantLeft.reason` and
  `Moderation.incidentId` as in those SDKs.
