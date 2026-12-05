import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../services/settings.dart';
import 'format.dart';

class TaskEditScreen extends StatefulWidget {
  final Task? task;

  /// Pre-filled values for a new task (from voice input or a note).
  final Task? draft;
  const TaskEditScreen({super.key, this.task, this.draft});

  @override
  State<TaskEditScreen> createState() => _TaskEditScreenState();
}

class _TaskEditScreenState extends State<TaskEditScreen> {
  late final TextEditingController _title;
  late final TextEditingController _details;
  DateTime? _due;
  late Recurrence _rec;
  int? _interval;

  @override
  void initState() {
    super.initState();
    final t = widget.task ?? widget.draft;
    _title = TextEditingController(text: t?.title ?? '');
    _details = TextEditingController(text: t?.details ?? '');
    _due = t?.dueAt;
    _rec = t?.recurrence ?? Recurrence.none;
    _interval = t?.intervalMinutes;
  }

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
    );
    if (d == null) return;
    final base = _due ?? DateTime(now.year, now.month, now.day, 9);
    setState(() => _due = DateTime(d.year, d.month, d.day, base.hour, base.minute));
  }

  Future<void> _pickTime() async {
    final base = _due ?? DateTime.now();
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(base));
    if (t == null) return;
    setState(() => _due = DateTime(base.year, base.month, base.day, t.hour, t.minute));
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final state = context.read<AppState>();
    final base = widget.task ?? Task(title: title);
    await state.saveTask(base.copyWith(
      title: title,
      details: _details.text.trim(),
      dueAt: () => _due,
      recurrence: _rec,
      intervalMinutes: () => _interval,
      done: false,
    ));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final defaultInterval = state.settings.intervalMinutes;
    const dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.task == null ? 'New task' : 'Edit task'),
        actions: [
          if (widget.task != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                await state.deleteTask(widget.task!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _title,
            autofocus: widget.task == null && widget.draft == null,
            textCapitalization: TextCapitalization.sentences,
            style: Theme.of(context).textTheme.titleLarge,
            decoration: const InputDecoration(
                labelText: 'Task', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _details,
            minLines: 2,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                labelText: 'Details (optional)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          Text('When', style: Theme.of(context).textTheme.titleMedium),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ActionChip(
              avatar: const Icon(Icons.event),
              label: Text(_due == null ? 'Pick date' : formatDue(_due!).split(',').first),
              onPressed: _pickDate,
            ),
            ActionChip(
              avatar: const Icon(Icons.schedule),
              label: Text(_due == null
                  ? 'Pick time'
                  : TimeOfDay.fromDateTime(_due!).format(context)),
              onPressed: _pickTime,
            ),
            if (_due != null)
              ActionChip(
                avatar: const Icon(Icons.alarm_off),
                label: const Text('No reminder'),
                onPressed: () => setState(() => _due = null),
              ),
          ]),
          const SizedBox(height: 16),
          DropdownButtonFormField<RepeatKind>(
            initialValue: _rec.kind,
            decoration: const InputDecoration(
                labelText: 'Repeat', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: RepeatKind.none, child: Text('Does not repeat')),
              DropdownMenuItem(value: RepeatKind.daily, child: Text('Every day')),
              DropdownMenuItem(value: RepeatKind.weekly, child: Text('Every week')),
              DropdownMenuItem(value: RepeatKind.monthly, child: Text('Every month')),
            ],
            onChanged: (k) => setState(() {
              final day = (_due ?? DateTime.now()).day;
              _rec = Recurrence(
                kind: k!,
                weekdays: k == RepeatKind.weekly
                    ? {(_due ?? DateTime.now()).weekday}
                    : const {},
                monthStart: day,
                monthEnd: day,
              );
            }),
          ),
          if (_rec.kind == RepeatKind.weekly) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    label: Text(dayLetters[d - 1]),
                    selected: _rec.weekdays.contains(d),
                    onSelected: (on) => setState(() {
                      final days = {..._rec.weekdays};
                      on ? days.add(d) : days.remove(d);
                      _rec = Recurrence(kind: RepeatKind.weekly, weekdays: days);
                    }),
                  ),
              ],
            ),
          ],
          if (_rec.kind == RepeatKind.monthly) ...[
            const SizedBox(height: 8),
            Row(children: [
              const Text('From day '),
              _DayPicker(
                value: _rec.monthStart,
                onChanged: (v) => setState(() => _rec = Recurrence(
                    kind: RepeatKind.monthly,
                    monthStart: v,
                    monthEnd: _rec.monthEnd < v ? v : _rec.monthEnd)),
              ),
              const Text('  to day '),
              _DayPicker(
                value: _rec.monthEnd,
                onChanged: (v) => setState(() => _rec = Recurrence(
                    kind: RepeatKind.monthly,
                    monthStart: _rec.monthStart > v ? v : _rec.monthStart,
                    monthEnd: v)),
              ),
            ]),
            Text(
              'It starts reminding on the first day and keeps ringing until you mark it done.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          DropdownButtonFormField<int?>(
            initialValue: _interval,
            decoration: const InputDecoration(
                labelText: 'Ring again every', border: OutlineInputBorder()),
            items: [
              DropdownMenuItem(
                  value: null,
                  child: Text('Default (${formatMinutes(defaultInterval)})')),
              for (final m in AppSettings.intervalChoices)
                DropdownMenuItem(value: m, child: Text(formatMinutes(m))),
            ],
            onChanged: (v) => setState(() => _interval = v),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _DayPicker extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _DayPicker({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return DropdownButton<int>(
      value: value,
      items: [
        for (var d = 1; d <= 31; d++)
          DropdownMenuItem(value: d, child: Text('$d')),
      ],
      onChanged: (v) => onChanged(v!),
    );
  }
}
