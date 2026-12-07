// A small call: paste a connection token, join, publish the camera and the
// microphone, and see everyone's video. Mint the token on your server (see
// https://purpleume.com/docs/server-sdks/); never put an API key in an app.
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:purpleume/purpleume.dart';

void main() => runApp(const MaterialApp(home: CallPage()));

class CallPage extends StatefulWidget {
  const CallPage({super.key});

  @override
  State<CallPage> createState() => _CallPageState();
}

class _CallPageState extends State<CallPage> {
  final _token = TextEditingController(text: const String.fromEnvironment('PURPLEUME_TOKEN'));
  Room? _room;
  String? _error;
  bool _busy = false;

  Future<void> _join() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // The SDK never asks for permissions. On Android the app asks before
      // publishing; iOS asks by itself the first time the camera starts.
      if (defaultTargetPlatform == TargetPlatform.android) {
        await [Permission.camera, Permission.microphone].request();
      }
      final room = await Room.connect(_token.text.trim());
      room.events.listen((e) {
        if (e is Disconnected) setState(() => _room = null);
      });
      setState(() => _room = room);
      await room.localParticipant.publishCamera();
      await room.localParticipant.publishMicrophone();
    } on PurpleumeException catch (e) {
      setState(() => _error = '${e.code.value}: ${e.message}');
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    return Scaffold(
      appBar: AppBar(
        title: Text(room == null ? 'purpleUMe' : room.name),
        actions: [
          if (room != null) ...[
            IconButton(
              icon: const Icon(Icons.cameraswitch),
              onPressed: () => room.localParticipant.switchCamera(),
            ),
            IconButton(
              icon: const Icon(Icons.call_end),
              onPressed: () => room.disconnect(),
            ),
          ],
        ],
      ),
      body: room == null ? _joinForm() : _Grid(room: room),
    );
  }

  Widget _joinForm() => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _token,
              decoration: const InputDecoration(labelText: 'Connection token'),
              maxLines: 3,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _join, child: const Text('Join')),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 16), child: Text(_error!)),
          ],
        ),
      );
}

/// Everyone's camera, yours first. Rebuilt on every event of the room.
class _Grid extends StatelessWidget {
  const _Grid({required this.room});
  final Room room;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: room,
        builder: (context, _) {
          final tiles = <Widget>[
            _Tile(label: 'You', track: room.localParticipant.getPublication(TrackSource.camera)?.track),
            for (final p in room.remoteParticipants.values)
              _Tile(label: p.name ?? p.identity, track: p.getPublication(TrackSource.camera)?.track),
          ];
          return GridView.count(crossAxisCount: tiles.length > 4 ? 3 : 2, children: tiles);
        },
      );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.track});
  final String label;
  final Track? track;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: Colors.black, child: VideoView(track: track)),
          Positioned(
            left: 8,
            bottom: 8,
            child: Text(label, style: const TextStyle(color: Colors.white)),
          ),
        ],
      );
}
