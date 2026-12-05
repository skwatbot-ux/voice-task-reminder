import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';

class DoneTab extends StatelessWidget {
  const DoneTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final items = state.completions;
    if (items.isEmpty) {
      return const Center(child: Text('Tasks you finish will show up here.'));
    }
    return ListView.builder(
      itemCount: items.length + 1,
      itemBuilder: (context, i) {
        if (i == items.length) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: TextButton(
              onPressed: () => state.clearDoneList(),
              child: const Text('Clear the Done list'),
            ),
          );
        }
        final c = items[i];
        final task = state.taskById(c.taskId);
        return ListTile(
          leading: const Icon(Icons.check_circle, color: Colors.green),
          title: Text(c.title),
          subtitle: Text('Done ${DateFormat('d MMM, h:mm a').format(c.completedAt)}'),
          trailing: task != null && task.done
              ? TextButton(
                  onPressed: () => state.reopenTask(task),
                  child: const Text('Undo'),
                )
              : null,
        );
      },
    );
  }
}
