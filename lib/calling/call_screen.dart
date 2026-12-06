import 'dart:async';

import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'calling_service.dart';

/// An audio or video call. [join] connects to the call: either starting a
/// new one or answering one.
class CallScreen extends StatefulWidget {
  final Future<CallJoin> Function() join;
  final String title;
  final bool outgoing;
  const CallScreen({
    super.key,
    required this.join,
    required this.title,
    this.outgoing = false,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final _room = Room(roomOptions: const RoomOptions(adaptiveStream: true, dynacast: true));
  late final CallingService _calls = context.read<CallingService>();
  CallJoin? _join;
  String? _error;
  bool _micOn = true;
  bool _camOn = false;
  bool _speakerOn = false;
  bool _ended = false;
  Timer? _noAnswer;
  StreamSubscription<bool>? _endedSub;
  late final EventsListener<RoomEvent> _events = _room.createListener();

  @override
  void initState() {
    super.initState();
    _room.addListener(_onRoomChange);
    _start();
  }

  Future<void> _start() async {
    try {
      final j = await widget.join();
      if (!mounted) return;
      _join = j;
      _camOn = j.video;
      _speakerOn = j.video;
      await _room.connect(j.url, j.token);
      await _room.localParticipant?.setMicrophoneEnabled(true);
      if (j.video) await _room.localParticipant?.setCameraEnabled(true);
      await AudioManager.instance.setSpeakerOutputPreferred(_speakerOn);
      await FlutterCallkitIncoming.setCallConnected(j.callId);
      _events.on<ParticipantDisconnectedEvent>((_) {
        if (_room.remoteParticipants.isEmpty) _hangUp();
      });
      _events.on<RoomDisconnectedEvent>((_) => _close());
      _endedSub = _calls.callEnded(j.callId).listen((ended) {
        if (ended) _hangUp();
      });
      if (widget.outgoing) {
        _noAnswer = Timer(const Duration(seconds: 45), () {
          if (_room.remoteParticipants.isEmpty) _hangUp();
        });
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = _friendly(e));
    }
  }

  String _friendly(Object e) {
    final s = e.toString();
    final m = RegExp(r'\] (.+)$').firstMatch(s);
    return m?.group(1) ?? 'Could not connect the call.';
  }

  void _onRoomChange() {
    if (_room.remoteParticipants.isNotEmpty) _noAnswer?.cancel();
    if (mounted) setState(() {});
  }

  Future<void> _hangUp() async {
    if (_ended) return;
    _ended = true;
    final j = _join;
    if (j != null) await _calls.endCall(j.callId);
    await _room.disconnect();
    _close();
  }

  void _close() {
    if (mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _noAnswer?.cancel();
    _endedSub?.cancel();
    _events.dispose();
    _room.removeListener(_onRoomChange);
    _room.disconnect();
    _room.dispose();
    super.dispose();
  }

  Widget _tile(Participant p, {bool local = false}) {
    VideoTrack? track;
    for (final pub in p.videoTrackPublications) {
      final t = pub.track;
      if (t is VideoTrack && !pub.muted) track = t;
    }
    return Container(
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (track != null)
            VideoTrackRenderer(track, fit: VideoViewFit.cover)
          else
            Center(
              child: CircleAvatar(
                radius: 40,
                child: Text(
                  (p.name.isEmpty ? '?' : p.name[0]).toUpperCase(),
                  style: const TextStyle(fontSize: 32),
                ),
              ),
            ),
          Positioned(
            left: 12,
            bottom: 12,
            child: Text(local ? 'You' : (p.name.isEmpty ? 'Member' : p.name),
                style: const TextStyle(color: Colors.white, fontSize: 16)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remotes = _room.remoteParticipants.values.toList();
    final local = _room.localParticipant;
    final status = _error ??
        (_join == null
            ? 'Connecting…'
            : remotes.isEmpty
                ? (widget.outgoing ? 'Ringing…' : 'Connecting…')
                : null);
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xff0d1b2a),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Text(widget.title,
                      style: const TextStyle(color: Colors.white, fontSize: 24)),
                  if (status != null)
                    Text(status, style: const TextStyle(color: Colors.white70)),
                ]),
              ),
              Expanded(
                child: remotes.isEmpty
                    ? (local != null && _camOn
                        ? _tile(local, local: true)
                        : const SizedBox())
                    : Stack(children: [
                        GridView.count(
                          crossAxisCount: remotes.length > 1 ? 2 : 1,
                          childAspectRatio: remotes.length > 1 ? 0.75 : 0.6,
                          children: [for (final p in remotes) _tile(p)],
                        ),
                        if (local != null && _camOn)
                          Positioned(
                            right: 12,
                            top: 12,
                            width: 110,
                            height: 150,
                            child: _tile(local, local: true),
                          ),
                      ]),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _RoundButton(
                      icon: _micOn ? Icons.mic : Icons.mic_off,
                      label: _micOn ? 'Mute' : 'Unmute',
                      onTap: () async {
                        _micOn = !_micOn;
                        await local?.setMicrophoneEnabled(_micOn);
                        setState(() {});
                      },
                    ),
                    _RoundButton(
                      icon: _camOn ? Icons.videocam : Icons.videocam_off,
                      label: 'Camera',
                      onTap: () async {
                        _camOn = !_camOn;
                        await local?.setCameraEnabled(_camOn);
                        setState(() {});
                      },
                    ),
                    _RoundButton(
                      icon: _speakerOn ? Icons.volume_up : Icons.hearing,
                      label: _speakerOn ? 'Speaker' : 'Earpiece',
                      onTap: () async {
                        _speakerOn = !_speakerOn;
                        await AudioManager.instance.setSpeakerOutputPreferred(_speakerOn);
                        setState(() {});
                      },
                    ),
                    _RoundButton(
                      icon: Icons.call_end,
                      label: 'End',
                      color: Colors.red,
                      onTap: _hangUp,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  const _RoundButton({required this.icon, required this.label, required this.onTap, this.color});

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton.filled(
            style: IconButton.styleFrom(
              backgroundColor: color ?? Colors.white24,
              padding: const EdgeInsets.all(16),
            ),
            iconSize: 30,
            onPressed: onTap,
            icon: Icon(icon, color: Colors.white),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(color: Colors.white70)),
        ],
      );
}
