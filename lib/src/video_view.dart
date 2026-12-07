import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'enums.dart';
import 'messages.g.dart';
import 'model.dart';

/// The platform view type both native sides register.
const String videoViewType = 'purpleume/video';

/// Shows a video [Track]. It is the native SDK's own view (Android
/// `TextureViewRenderer`, iOS `VideoView`) placed with a platform view, so the
/// moderation cover (the blur and the placeholder of a withheld track) works
/// as it does in a native app.
///
/// Size it like any widget. Nothing is drawn while [track] is `null` or an
/// audio track.
class VideoView extends StatefulWidget {
  const VideoView({
    super.key,
    required this.track,
    this.fit = VideoFit.cover,
    this.mirror,
  });

  final Track? track;
  final VideoFit fit;

  /// Mirror the picture. `null` (the default) mirrors your own front camera
  /// only.
  final bool? mirror;

  @override
  State<VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends State<VideoView> {
  int? _viewId;
  final PurpleumeHostApi _host = PurpleumeHostApi();

  Map<String, Object?> get _params => {
        'roomId': widget.track?.host.roomId,
        'trackSid': widget.track?.sid,
        'fit': widget.fit.value,
        'mirror': widget.mirror,
      };

  @override
  void didUpdateWidget(VideoView old) {
    super.didUpdateWidget(old);
    final id = _viewId;
    if (id == null) return;
    if (old.track?.sid != widget.track?.sid ||
        old.track?.host.roomId != widget.track?.host.roomId ||
        old.fit != widget.fit ||
        old.mirror != widget.mirror) {
      _host.updateVideoView(
        id,
        widget.track?.host.roomId ?? 0,
        widget.track?.sid,
        widget.fit.value,
        widget.mirror,
      );
    }
  }

  void _created(int id) {
    _viewId = id;
    // The track may have changed while the view was being created.
    _host.updateVideoView(id, widget.track?.host.roomId ?? 0, widget.track?.sid, widget.fit.value, widget.mirror);
  }

  @override
  Widget build(BuildContext context) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidView(
          viewType: videoViewType,
          creationParams: _params,
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: _created,
        );
      case TargetPlatform.iOS:
        return UiKitView(
          viewType: videoViewType,
          creationParams: _params,
          creationParamsCodec: const StandardMessageCodec(),
          onPlatformViewCreated: _created,
        );
      default:
        return const SizedBox.expand();
    }
  }
}
