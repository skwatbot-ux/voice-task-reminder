import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../calling/calls_tab.dart';
import '../main.dart' show homeTab;
import 'done_tab.dart';
import 'notes_tab.dart';
import 'settings_screen.dart';
import 'suggestions_tab.dart';
import 'tasks_tab.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const titles = ['Tasks', 'Notes', 'Calls', 'Suggestions', 'Done'];
    final count = context.watch<AppState>().suggestions.length;
    return ValueListenableBuilder<int>(
      valueListenable: homeTab,
      builder: (context, tab, _) => Scaffold(
        appBar: AppBar(
          title: Text(titles[tab]),
          actions: [
            IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
            ),
          ],
        ),
        body: IndexedStack(
          index: tab,
          children: const [TasksTab(), NotesTab(), CallsTab(), SuggestionsTab(), DoneTab()],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => homeTab.value = i,
          destinations: [
            const NavigationDestination(
                icon: Icon(Icons.alarm_outlined),
                selectedIcon: Icon(Icons.alarm),
                label: 'Tasks'),
            const NavigationDestination(
                icon: Icon(Icons.sticky_note_2_outlined),
                selectedIcon: Icon(Icons.sticky_note_2),
                label: 'Notes'),
            const NavigationDestination(
                icon: Icon(Icons.call_outlined),
                selectedIcon: Icon(Icons.call),
                label: 'Calls'),
            NavigationDestination(
                icon: Badge(
                    isLabelVisible: count > 0,
                    label: Text('$count'),
                    child: const Icon(Icons.mark_email_unread_outlined)),
                selectedIcon: const Icon(Icons.mark_email_unread),
                label: 'Inbox'),
            const NavigationDestination(
                icon: Icon(Icons.task_alt_outlined),
                selectedIcon: Icon(Icons.task_alt),
                label: 'Done'),
          ],
        ),
      ),
    );
  }
}
