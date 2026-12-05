import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import 'note_edit_screen.dart';

class NotesTab extends StatefulWidget {
  const NotesTab({super.key});

  @override
  State<NotesTab> createState() => _NotesTabState();
}

class _NotesTabState extends State<NotesTab> {
  String _query = '';
  String? _tag;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final tags = {for (final n in state.notes) ...n.tags}.toList()..sort();
    final notes = state.notes
        .where((n) => _query.isEmpty || n.matches(_query))
        .where((n) => _tag == null || n.tags.contains(_tag))
        .toList();
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SearchBar(
              hintText: 'Search notes',
              leading: const Icon(Icons.search),
              onChanged: (q) => setState(() => _query = q),
            ),
          ),
          if (tags.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final t in tags)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(t),
                        selected: _tag == t,
                        onSelected: (on) => setState(() => _tag = on ? t : null),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: notes.isEmpty
                ? Center(
                    child: Text(state.notes.isEmpty
                        ? 'No notes yet. Tap + to write or dictate one.'
                        : 'No matching notes.'))
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: notes.length,
                    itemBuilder: (context, i) => _NoteCard(note: notes[i]),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'newNote',
        tooltip: 'New note',
        onPressed: () => Navigator.push(context,
            MaterialPageRoute<void>(builder: (_) => const NoteEditScreen())),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  final Note note;
  const _NoteCard({required this.note});

  @override
  Widget build(BuildContext context) {
    final preview = note.body
        .split('\n')
        .map((l) => l.replaceFirst(RegExp(r'^(#+ |- \[[ x]\] |- )'), ''))
        .where((l) => l.trim().isNotEmpty)
        .take(3)
        .join('\n');
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        leading: note.pinned ? const Icon(Icons.push_pin) : null,
        title: Text(note.title.isEmpty ? 'Untitled' : note.title,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          [
            if (preview.isNotEmpty) preview,
            [
              DateFormat('d MMM, h:mm a').format(note.updatedAt),
              ...note.tags.map((t) => '#$t'),
            ].join('  '),
          ].join('\n'),
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
                builder: (_) => NoteEditScreen(note: note))),
      ),
    );
  }
}
