import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../schedule.dart';
import '../services/settings.dart';
import 'format.dart';
import 'task_edit_screen.dart';
import 'voice_add_sheet.dart';

class TasksTab extends StatelessWidget {
  const TasksTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final tasks = state.activeTasks;
    return Scaffold(
      body: tasks.isEmpty
          ? const _Empty()
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: 160),
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) => _TaskTile(task: tasks[i]),
            ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'type',
            tooltip: 'Type a task',
            onPressed: () => Navigator.push(context,
                MaterialPageRoute<void>(builder: (_) => const TaskEditScreen())),
            child: const Icon(Icons.edit),
          ),
          const SizedBox(height: 12),
          FloatingActionButton.extended(
            heroTag: 'voice',
            onPressed: () => showVoiceAddSheet(context),
            icon: const Icon(Icons.mic),
            label: const Text('Say a task'),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          'No tasks yet.\n\nTap "Say a task" and try:\n'
          '"Pay electricity bill tomorrow at 5 pm"\n'
          '"Pay tuition fee from 1st to 3rd of every month at 10 am"',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  final Task task;
  const _TaskTile({required this.task});

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final ring = task.nextRingAt ?? task.dueAt;
    final overdue = task.dueAt != null && task.dueAt!.isBefore(DateTime.now());
    final lines = <String>[
      if (ring != null)
        (task.nextRingAt != null ? 'Snoozed until ' : '') + formatDue(ring),
      if (task.recurrence.repeats) task.recurrence.describe(),
      if (task.dueAt != null)
        'Rings every ${formatMinutes(task.intervalMinutes ?? state.settings.intervalMinutes)} until done',
      if (isLastDayOfRange(task.recurrence, DateTime.now()) && overdue)
        'Last day!',
    ];
    return Dismissible(
      key: ValueKey(task.id),
      background: Container(
        color: Colors.green,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 24),
        child: const Icon(Icons.check, color: Colors.white),
      ),
      secondaryBackground: Container(
        color: scheme.error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete, color: scheme.onError),
      ),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          await state.completeTask(task);
          return false;
        }
        return await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Delete this task?'),
                content: Text(task.title),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Delete')),
                ],
              ),
            ) ??
            false;
      },
      onDismissed: (_) => state.deleteTask(task),
      child: ListTile(
        leading: Checkbox(
          value: false,
          onChanged: (_) => state.completeTask(task),
        ),
        title: Text(task.title,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: lines.isEmpty
            ? null
            : Text(lines.join('\n'),
                style: TextStyle(color: overdue ? scheme.error : null)),
        isThreeLine: lines.length > 1,
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => TaskEditScreen(task: task))),
      ),
    );
  }
}
