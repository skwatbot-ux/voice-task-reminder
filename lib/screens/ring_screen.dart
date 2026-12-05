import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../schedule.dart';
import '../services/alarms.dart';
import '../services/settings.dart';
import '../voice_parser.dart';

/// Full-screen alarm. Shown over the lock screen when a task rings.
///
/// The person can tap Done or a snooze button, or answer by voice ("done",
/// "remind me in 1 hour"). If nobody answers within the ring time, the task
/// snoozes itself by its interval, so it keeps coming back until it is done.
class RingScreen extends StatefulWidget {
  final int alarmId;
  const RingScreen({super.key, required this.alarmId});

  @override
  State<RingScreen> createState() => _RingScreenState();
}

class _RingScreenState extends State<RingScreen> {
  Timer? _giveUp;
  Timer? _speakTimer;
  bool _resolved = false;
  bool _listening = false;
  String _heard = '';
  late final AppState _state = context.read<AppState>();

  Task? get _task => _state.taskById(widget.alarmId);

  @override
  void initState() {
    super.initState();
    _giveUp = Timer(Duration(seconds: _state.settings.ringSeconds), () {
      final t = _task;
      if (t != null) {
        _resolve(() => _state.snoozeTask(
            t, t.intervalMinutes ?? _state.settings.intervalMinutes));
      }
    });
    if (_state.settings.readAloud) {
      _speakTimer = Timer(const Duration(seconds: 4), _speakAndListen);
    }
  }

  @override
  void dispose() {
    _giveUp?.cancel();
    _speakTimer?.cancel();
    _state.voice.stopListening();
    _state.voice.stopSpeaking();
    super.dispose();
  }

  Future<void> _resolve(Future<void> Function() action) async {
    if (_resolved) return;
    _resolved = true;
    _giveUp?.cancel();
    _speakTimer?.cancel();
    await action();
    if (mounted) Navigator.of(context).pop();
  }

  void _done() {
    final t = _task;
    if (t == null) {
      _resolve(() => Alarms.cancel(widget.alarmId));
    } else {
      _resolve(() => _state.completeTask(t));
    }
  }

  void _snooze(int? minutes) {
    final t = _task;
    if (t == null) {
      _resolve(() => Alarms.cancel(widget.alarmId));
    } else {
      _resolve(() => _state.snoozeTask(t, minutes));
    }
  }

  /// Quietens the alarm, reads the task aloud, then listens for a reply.
  Future<void> _speakAndListen() async {
    final t = _task;
    if (t == null || _resolved || _listening) return;
    final s = _state.settings;
    await Alarms.silence(widget.alarmId);
    final bengali = s.speechLocale.startsWith('bn');
    await _state.voice.speak(
      bengali
          ? 'রিমাইন্ডার: ${t.title}। কাজ হয়ে গেলে বলুন "হয়ে গেছে", অথবা বলুন "এক ঘন্টা পরে"।'
          : 'Reminder: ${t.title}. Say done, or say remind me in one hour.',
      localeId: s.speechLocale,
    );
    if (!mounted || _resolved) return;
    setState(() {
      _listening = true;
      _heard = '';
    });
    final text = await _state.voice.listen(
      localeId: s.speechLocale,
      listenFor: const Duration(seconds: 8),
      pauseFor: const Duration(seconds: 2),
      onPartial: (p) => mounted ? setState(() => _heard = p) : null,
    );
    if (!mounted || _resolved) return;
    setState(() => _listening = false);
    switch (parseRingCommand(text)) {
      case DoneCommand():
        await _state.voice.speak(bengali ? 'ঠিক আছে, সম্পন্ন।' : 'Okay, marked as done.',
            localeId: s.speechLocale);
        _done();
      case SnoozeCommand(:final minutes):
        final m = minutes ?? s.snoozeMinutes;
        await _state.voice.speak(
            bengali ? 'ঠিক আছে, $m মিনিট পরে মনে করিয়ে দেব।' : 'Okay, I will remind you in ${formatMinutes(m)}.',
            localeId: s.speechLocale);
        _snooze(m);
      case UnknownCommand():
        // No clear answer: the screen stays up and the alarm comes back
        // after the ring time.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _task;
    final s = _state.settings;
    final interval = t?.intervalMinutes ?? s.intervalMinutes;
    final scheme = Theme.of(context).colorScheme;
    final lastDay = t != null && isLastDayOfRange(t.recurrence, DateTime.now());
    final snoozes = {15, 30, 60, interval}.toList()..sort();
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: scheme.primaryContainer,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                Icon(Icons.alarm, size: 72, color: scheme.onPrimaryContainer),
                const SizedBox(height: 16),
                Text(
                  TimeOfDay.now().format(context),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const Spacer(),
                Text(
                  t?.title ?? 'Reminder',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: scheme.onPrimaryContainer),
                ),
                if (t != null && t.details.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(t.details,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium),
                ],
                if (lastDay) ...[
                  const SizedBox(height: 12),
                  Text('Today is the last day!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: scheme.error,
                          fontSize: 20,
                          fontWeight: FontWeight.bold)),
                ],
                const SizedBox(height: 8),
                Text('Rings again every ${formatMinutes(interval)} until done',
                    textAlign: TextAlign.center),
                const Spacer(),
                if (_listening || _heard.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _listening && _heard.isEmpty ? 'Listening…' : '"$_heard"',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                SizedBox(
                  height: 72,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700),
                    onPressed: _done,
                    icon: const Icon(Icons.check, size: 32),
                    label: const Text('Done', style: TextStyle(fontSize: 24)),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    for (final m in snoozes)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: OutlinedButton(
                            onPressed: () => _snooze(m),
                            child: Text(formatMinutes(m), textAlign: TextAlign.center),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Center(
                  child: IconButton.filledTonal(
                    iconSize: 36,
                    tooltip: 'Answer by voice',
                    onPressed: _listening ? null : _speakAndListen,
                    icon: const Icon(Icons.mic),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
