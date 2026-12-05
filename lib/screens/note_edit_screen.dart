import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../voice_parser.dart';
import 'task_edit_screen.dart';

/// Note editor with a simple formatting toolbar and voice dictation.
///
/// Formatting uses plain-text markers so notes stay readable anywhere:
/// "# " heading, "- [ ] " checklist item, "- " bullet, **bold**.
/// The Read view renders them, and checklist items can be ticked there.
class NoteEditScreen extends StatefulWidget {
  final Note? note;
  const NoteEditScreen({super.key, this.note});

  @override
  State<NoteEditScreen> createState() => _NoteEditScreenState();
}

class _NoteEditScreenState extends State<NoteEditScreen> {
  late Note _note = widget.note ?? Note();
  late final _title = TextEditingController(text: _note.title);
  late final _body = TextEditingController(text: _note.body);
  late final AppState _state = context.read<AppState>();
  late bool _reading = widget.note != null && widget.note!.body.isNotEmpty;
  bool _dictating = false;
  String _partial = '';

  @override
  void dispose() {
    _state.voice.stopListening();
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final empty = _title.text.trim().isEmpty && _body.text.trim().isEmpty;
    if (empty && _note.id == null) return;
    _note = await _state.saveNote(_note.copyWith(
      title: _title.text.trim(),
      body: _body.text,
    ));
  }

  void _insertLinePrefix(String prefix) {
    final text = _body.text;
    final sel = _body.selection;
    final pos = sel.isValid ? sel.start : text.length;
    final lineStart = text.lastIndexOf('\n', pos - 1) + 1;
    final updated = text.replaceRange(lineStart, lineStart, prefix);
    _body.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: pos + prefix.length),
    );
  }

  void _wrapBold() {
    final sel = _body.selection;
    final text = _body.text;
    if (!sel.isValid || sel.isCollapsed) {
      final pos = sel.isValid ? sel.start : text.length;
      _body.value = TextEditingValue(
        text: text.replaceRange(pos, pos, '****'),
        selection: TextSelection.collapsed(offset: pos + 2),
      );
      return;
    }
    final inner = text.substring(sel.start, sel.end);
    _body.value = TextEditingValue(
      text: text.replaceRange(sel.start, sel.end, '**$inner**'),
      selection: TextSelection.collapsed(offset: sel.end + 4),
    );
  }

  Future<void> _dictate() async {
    if (_dictating) {
      await _state.voice.stopListening();
      return;
    }
    setState(() {
      _dictating = true;
      _partial = '';
    });
    final text = await _state.voice.listen(
      localeId: _state.settings.speechLocale,
      listenFor: const Duration(minutes: 1),
      pauseFor: const Duration(seconds: 4),
      onPartial: (p) => mounted ? setState(() => _partial = p) : null,
    );
    if (!mounted) return;
    setState(() {
      _dictating = false;
      _partial = '';
      _reading = false;
    });
    if (text.trim().isEmpty) return;
    final current = _body.text;
    final sep = current.isEmpty || current.endsWith('\n') ? '' : '\n';
    _body.text = '$current$sep${text.trim()}';
    await _save();
  }

  Future<void> _makeTask() async {
    final lines = _body.text
        .split('\n')
        .map((l) => l.replaceFirst(RegExp(r'^(#+ |- \[[ x]\] |- )'), '').trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return;
    final line = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(title: Text('Make a task from which line?')),
          for (final l in lines)
            ListTile(title: Text(l), onTap: () => Navigator.pop(c, l)),
        ],
      ),
    );
    if (line == null || !mounted) return;
    final p = parseTask(line, defaultHour: _state.settings.defaultHour);
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TaskEditScreen(
          draft: Task(
            title: p.title,
            dueAt: p.dueAt,
            recurrence: p.recurrence,
            intervalMinutes: p.intervalMinutes,
            details: _title.text.isEmpty ? '' : 'From note: ${_title.text}',
          ),
        ),
      ),
    );
  }

  Future<void> _editTags() async {
    final c = TextEditingController(text: _note.tags.join(', '));
    final result = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Tags'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'work, family, bills'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (result == null) return;
    final tags = result.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
    setState(() => _note = _note.copyWith(tags: tags));
    await _save();
  }

  void _toggleCheckbox(int lineIndex) {
    final lines = _body.text.split('\n');
    final l = lines[lineIndex];
    lines[lineIndex] = l.startsWith('- [x] ')
        ? l.replaceFirst('- [x] ', '- [ ] ')
        : l.replaceFirst('- [ ] ', '- [x] ');
    setState(() => _body.text = lines.join('\n'));
    _save();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (_, _) => _save(),
      child: Scaffold(
        appBar: AppBar(
          actions: [
            IconButton(
              tooltip: _reading ? 'Edit' : 'Read',
              icon: Icon(_reading ? Icons.edit : Icons.visibility),
              onPressed: () async {
                await _save();
                setState(() => _reading = !_reading);
              },
            ),
            IconButton(
              tooltip: _note.pinned ? 'Unpin' : 'Pin',
              icon: Icon(_note.pinned ? Icons.push_pin : Icons.push_pin_outlined),
              onPressed: () async {
                setState(() => _note = _note.copyWith(pinned: !_note.pinned));
                await _save();
              },
            ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                switch (v) {
                  case 'tags':
                    await _editTags();
                  case 'task':
                    await _makeTask();
                  case 'delete':
                    await _state.deleteNote(_note);
                    if (context.mounted) Navigator.pop(context);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'task', child: Text('Make a task from a line')),
                PopupMenuItem(value: 'tags', child: Text('Tags')),
                PopupMenuItem(value: 'delete', child: Text('Delete note')),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                style: Theme.of(context).textTheme.headlineSmall,
                decoration: const InputDecoration(hintText: 'Title', border: InputBorder.none),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (_note.tags.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(spacing: 6, children: [
                    for (final t in _note.tags) Chip(label: Text('#$t')),
                  ]),
                ),
              ),
            Expanded(
              child: _reading
                  ? _NoteReader(text: _body.text, onToggle: _toggleCheckbox)
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        controller: _body,
                        maxLines: null,
                        expands: true,
                        textAlignVertical: TextAlignVertical.top,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                            hintText: 'Write or dictate your note…',
                            border: InputBorder.none),
                      ),
                    ),
            ),
            if (_dictating)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(_partial.isEmpty ? 'Listening…' : _partial,
                    style: Theme.of(context).textTheme.titleMedium),
              ),
            BottomAppBar(
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Heading',
                    icon: const Icon(Icons.title),
                    onPressed: _reading ? null : () => _insertLinePrefix('# '),
                  ),
                  IconButton(
                    tooltip: 'Checklist item',
                    icon: const Icon(Icons.check_box_outlined),
                    onPressed: _reading ? null : () => _insertLinePrefix('- [ ] '),
                  ),
                  IconButton(
                    tooltip: 'Bullet',
                    icon: const Icon(Icons.format_list_bulleted),
                    onPressed: _reading ? null : () => _insertLinePrefix('- '),
                  ),
                  IconButton(
                    tooltip: 'Bold',
                    icon: const Icon(Icons.format_bold),
                    onPressed: _reading ? null : _wrapBold,
                  ),
                  const Spacer(),
                  FloatingActionButton.small(
                    heroTag: 'dictate',
                    tooltip: 'Dictate',
                    onPressed: _dictate,
                    child: Icon(_dictating ? Icons.stop : Icons.mic),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteReader extends StatelessWidget {
  final String text;
  final ValueChanged<int> onToggle;
  const _NoteReader({required this.text, required this.onToggle});

  List<TextSpan> _inline(String s, TextStyle? base) {
    final spans = <TextSpan>[];
    final re = RegExp(r'\*\*(.+?)\*\*');
    var i = 0;
    for (final m in re.allMatches(s)) {
      if (m.start > i) spans.add(TextSpan(text: s.substring(i, m.start)));
      spans.add(TextSpan(
          text: m.group(1), style: const TextStyle(fontWeight: FontWeight.bold)));
      i = m.end;
    }
    if (i < s.length) spans.add(TextSpan(text: s.substring(i)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final lines = text.split('\n');
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: lines.length,
      itemBuilder: (context, i) {
        final l = lines[i];
        if (l.startsWith('# ') || l.startsWith('## ')) {
          final t = l.replaceFirst(RegExp(r'^#+ '), '');
          return Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Text.rich(TextSpan(children: _inline(t, theme.titleLarge)),
                style: theme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          );
        }
        final checked = l.startsWith('- [x] ');
        if (checked || l.startsWith('- [ ] ')) {
          final t = l.substring(6);
          return CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: checked,
            onChanged: (_) => onToggle(i),
            title: Text.rich(
              TextSpan(children: _inline(t, theme.bodyLarge)),
              style: theme.bodyLarge?.copyWith(
                  decoration: checked ? TextDecoration.lineThrough : null),
            ),
          );
        }
        if (l.startsWith('- ')) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text.rich(
                TextSpan(children: [
                  const TextSpan(text: '•  '),
                  ..._inline(l.substring(2), theme.bodyLarge),
                ]),
                style: theme.bodyLarge),
          );
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text.rich(TextSpan(children: _inline(l, theme.bodyLarge)),
              style: theme.bodyLarge),
        );
      },
    );
  }
}
