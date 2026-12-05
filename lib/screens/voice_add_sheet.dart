import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../voice_parser.dart';
import 'format.dart';
import 'task_edit_screen.dart';

Future<void> showVoiceAddSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _VoiceAddSheet(),
    );

class _VoiceAddSheet extends StatefulWidget {
  const _VoiceAddSheet();

  @override
  State<_VoiceAddSheet> createState() => _VoiceAddSheetState();
}

class _VoiceAddSheetState extends State<_VoiceAddSheet> {
  String _heard = '';
  bool _listening = false;
  ParsedTask? _parsed;

  @override
  void initState() {
    super.initState();
    _voice; // capture before dispose
    WidgetsBinding.instance.addPostFrameCallback((_) => _listen());
  }

  Future<void> _listen() async {
    final state = context.read<AppState>();
    setState(() {
      _listening = true;
      _heard = '';
      _parsed = null;
    });
    final text = await state.voice.listen(
      localeId: state.settings.speechLocale,
      onPartial: (t) => mounted ? setState(() => _heard = t) : null,
    );
    if (!mounted) return;
    setState(() {
      _listening = false;
      _heard = text;
      _parsed = text.trim().isEmpty
          ? null
          : parseTask(text, defaultHour: state.settings.defaultHour);
    });
  }

  Task _toTask(ParsedTask p) => Task(
        title: p.title,
        dueAt: p.dueAt,
        recurrence: p.recurrence,
        intervalMinutes: p.intervalMinutes,
      );

  late final _voice = context.read<AppState>().voice;

  @override
  void dispose() {
    _voice.stopListening();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = _parsed;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          24, 0, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: IconButton.filled(
              iconSize: 48,
              onPressed: _listening ? null : _listen,
              icon: Icon(_listening ? Icons.graphic_eq : Icons.mic),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _listening
                ? (_heard.isEmpty ? 'Listening… say your task' : _heard)
                : (_heard.isEmpty ? "I didn't hear anything. Tap the mic to try again." : '"$_heard"'),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          if (p != null) ...[
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                title: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text([
                  p.dueAt == null ? 'No reminder time' : formatDue(p.dueAt!),
                  if (p.recurrence.repeats) p.recurrence.describe(),
                  if (p.intervalMinutes != null) 'Rings every ${p.intervalMinutes} min',
                ].join('\n')),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    final draft = _toTask(p);
                    final nav = Navigator.of(context);
                    nav.pop();
                    nav.push(MaterialPageRoute<void>(
                        builder: (_) => TaskEditScreen(draft: draft)));
                  },
                  child: const Text('Edit'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () async {
                    await context.read<AppState>().saveTask(_toTask(p));
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Save'),
                ),
              ),
            ]),
          ],
        ],
      ),
    );
  }
}
