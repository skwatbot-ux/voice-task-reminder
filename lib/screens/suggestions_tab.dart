import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../services/native.dart';
import '../voice_parser.dart';
import 'format.dart';
import 'task_edit_screen.dart';

/// Turns a message into a draft task: the schedule is parsed from the text,
/// the title is shortened, and the full message goes into the details.
Task draftFromMessage(Suggestion s, int defaultHour) {
  final flat = s.text.replaceAll('\n', ' ');
  final p = parseTask(flat, defaultHour: defaultHour);
  var title = p.title;
  if (title.length > 70) title = '${title.substring(0, 67)}…';
  final from = s.sender.isEmpty ? s.source : '${s.sender} (${s.source})';
  return Task(
    title: title,
    details: 'From $from:\n${s.text}',
    dueAt: p.dueAt,
    recurrence: p.recurrence,
    intervalMinutes: p.intervalMinutes,
  );
}

class SuggestionsTab extends StatefulWidget {
  const SuggestionsTab({super.key});

  @override
  State<SuggestionsTab> createState() => _SuggestionsTabState();
}

class _SuggestionsTabState extends State<SuggestionsTab> {
  bool? _access;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final a = await NativeBridge.hasNotificationAccess();
    if (mounted) setState(() => _access = a);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final items = state.suggestions;
    return RefreshIndicator(
      onRefresh: () async {
        await state.importMessages();
        await _check();
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (Platform.isAndroid && _access == false)
            Card(
              margin: const EdgeInsets.all(12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Find reminders in WhatsApp and email',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    const Text(
                        'Allow "Notification access" and the app will spot new messages '
                        'that mention a time or date, like "Meeting tomorrow at 10 am", '
                        'and suggest a reminder. Messages stay on your phone.'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () async {
                        await NativeBridge.openNotificationAccess();
                      },
                      child: const Text('Allow notification access'),
                    ),
                  ],
                ),
              ),
            ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                Platform.isAndroid
                    ? 'No suggestions yet.\n\nYou can also share any message or '
                        'email to this app (Share → Task Reminder) to make a reminder.'
                    : 'No suggestions yet.\n\nShare a message or email to this app to make a reminder.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final s in items) _SuggestionCard(suggestion: s),
        ],
      ),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  final Suggestion suggestion;
  const _SuggestionCard({required this.suggestion});

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final draft = draftFromMessage(suggestion, state.settings.defaultHour);
    final s = suggestion;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${s.source}${s.sender.isEmpty ? '' : ' · ${s.sender}'} · '
              '${DateFormat('d MMM, h:mm a').format(s.receivedAt)}',
              style: theme.textTheme.labelMedium,
            ),
            const SizedBox(height: 6),
            Text(s.text, maxLines: 5, overflow: TextOverflow.ellipsis),
            const Divider(height: 24),
            Text(draft.title, style: theme.textTheme.titleMedium),
            Text([
              draft.dueAt == null ? 'No time found, pick one when you add it' : formatDue(draft.dueAt!),
              if (draft.recurrence.repeats) draft.recurrence.describe(),
            ].join(' · ')),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => state.resolveSuggestion(s),
                  child: const Text('Dismiss'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () async {
                    await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => TaskEditScreen(draft: draft)));
                    await state.resolveSuggestion(s);
                  },
                  child: const Text('Edit'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: draft.dueAt == null
                      ? null
                      : () => state.resolveSuggestion(s, task: draft),
                  child: const Text('Add'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
