import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'schedule.dart';
import 'services/alarms.dart';
import 'services/db.dart';
import 'services/native.dart';
import 'services/settings.dart';
import 'services/voice.dart';
import 'voice_parser.dart';

class AppState extends ChangeNotifier {
  final AppDatabase db;
  final AppSettings settings;
  final Voice voice = Voice();

  List<Task> tasks = [];
  List<Note> notes = [];
  List<Completion> completions = [];
  List<Suggestion> suggestions = [];
  StreamSubscription<AlarmEvent>? _events;

  AppState(this.db, this.settings);

  static Future<AppState> load() async {
    final s = AppState(await AppDatabase.open(), await AppSettings.load());
    await s.refresh();
    s._events = Alarms.events.listen(s._onAlarmEvent);
    await s._ensureAlarms();
    return s;
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    tasks = await db.tasks();
    notes = await db.notes();
    completions = await db.completions();
    suggestions = await db.suggestions();
    _sortTasks();
    notifyListeners();
  }

  void _sortTasks() {
    tasks.sort((a, b) {
      final ad = a.nextRingAt ?? a.dueAt, bd = b.nextRingAt ?? b.dueAt;
      if (ad == null && bd == null) return b.createdAt.compareTo(a.createdAt);
      if (ad == null) return 1;
      if (bd == null) return -1;
      return ad.compareTo(bd);
    });
  }

  List<Task> get activeTasks => tasks.where((t) => !t.done).toList();

  Task? taskById(int id) {
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Makes sure every task that should ring has an alarm. Alarms survive app
  /// restarts on their own, so existing ones are left alone.
  Future<void> _ensureAlarms() async {
    for (final t in activeTasks) {
      if (t.dueAt != null && !await Alarms.exists(t.id!)) {
        await Alarms.schedule(t, settings);
      }
    }
  }

  Future<void> _onAlarmEvent(AlarmEvent e) async {
    switch (e) {
      case AlarmMoved(:final id, :final nextRingAt):
        // Snoozed from the notification.
        final t = taskById(id);
        if (t != null) {
          await _save(t.copyWith(nextRingAt: () => nextRingAt));
        }
      case AlarmDropped(:final id):
        // The phone was off when it should have rung: ring again soon.
        final t = taskById(id);
        if (t != null && !t.done) await Alarms.schedule(t, settings);
    }
  }

  Future<Task> _save(Task t) async {
    final saved = await db.saveTask(t);
    final i = tasks.indexWhere((x) => x.id == saved.id);
    if (i >= 0) {
      tasks[i] = saved;
    } else {
      tasks.add(saved);
    }
    _sortTasks();
    notifyListeners();
    return saved;
  }

  /// Adds or edits a task and (re)schedules its alarm.
  Future<Task> saveTask(Task t) async {
    final saved = await _save(t.copyWith(nextRingAt: () => null));
    await Alarms.schedule(saved, settings);
    return saved;
  }

  Future<void> deleteTask(Task t) async {
    if (t.id == null) return;
    await Alarms.cancel(t.id!);
    await db.deleteTask(t.id!);
    tasks.removeWhere((x) => x.id == t.id);
    notifyListeners();
  }

  /// Marks a task done. A repeating task moves to its next occurrence.
  Future<void> completeTask(Task t) async {
    await Alarms.cancel(t.id!);
    final c = Completion(
        taskId: t.id!, title: t.title, completedAt: DateTime.now());
    await db.addCompletion(c);
    completions.insert(0, c);

    var next = t.dueAt == null ? null : nextOccurrence(t.recurrence, t.dueAt!);
    final now = DateTime.now();
    while (next != null && next.isBefore(now)) {
      next = nextOccurrence(t.recurrence, next);
    }
    if (next != null) {
      final saved = await _save(
          t.copyWith(dueAt: () => next, nextRingAt: () => null, done: false));
      await Alarms.schedule(saved, settings);
    } else {
      await _save(t.copyWith(done: true, nextRingAt: () => null));
    }
  }

  /// Rings again in [minutes] (null = default snooze).
  Future<void> snoozeTask(Task t, int? minutes) async {
    final m = minutes ?? settings.snoozeMinutes;
    await Alarms.silence(t.id!);
    final saved = await _save(t.copyWith(
        nextRingAt: () => DateTime.now().add(Duration(minutes: m))));
    await Alarms.schedule(saved, settings);
  }

  Future<void> reopenTask(Task t) async {
    final saved = await _save(t.copyWith(done: false, nextRingAt: () => null));
    await Alarms.schedule(saved, settings);
  }

  Future<Note> saveNote(Note n) async {
    final saved = await db.saveNote(n);
    notes = await db.notes();
    notifyListeners();
    return saved;
  }

  Future<void> deleteNote(Note n) async {
    if (n.id == null) return;
    await db.deleteNote(n.id!);
    notes.removeWhere((x) => x.id == n.id);
    notifyListeners();
  }

  Future<void> clearDoneList() async {
    await db.clearCompletions();
    completions = [];
    notifyListeners();
  }

  /// Moves messages caught by the Android notification reader into the
  /// suggestions list. Returns how many were added.
  Future<int> importMessages() async {
    final pending = await NativeBridge.takePendingMessages();
    var added = 0;
    for (final m in pending) {
      final text = (m['text'] as String? ?? '').trim();
      if (text.isEmpty) continue;
      suggestions.insert(
        0,
        await db.addSuggestion(Suggestion(
          source: m['source'] as String? ?? '',
          sender: m['sender'] as String? ?? '',
          text: text,
          receivedAt: DateTime.fromMillisecondsSinceEpoch(
              (m['time'] as int?) ?? DateTime.now().millisecondsSinceEpoch),
        )),
      );
      added++;
    }
    if (added > 0) notifyListeners();
    return added;
  }

  /// Adds a suggestion as a task, or dismisses it when [task] is null.
  Future<void> resolveSuggestion(Suggestion s, {Task? task}) async {
    if (task != null) await saveTask(task);
    if (s.id != null) await db.deleteSuggestion(s.id!);
    suggestions.removeWhere((x) => x.id == s.id);
    notifyListeners();
  }

  /// Handles a ringing alarm when the person is on a call or navigating.
  /// Returns true when it was handled here and no alarm screen is needed.
  Future<bool> handleQuietModes(int alarmId) async {
    final t = taskById(alarmId);
    if (t == null || t.done) return false;
    if (settings.quietOnCalls && await NativeBridge.isInCall()) {
      // Try again shortly; it rings once the call is over.
      await snoozeTask(t, 2);
      return true;
    }
    if (!await NativeBridge.isNavigating()) return false;
    if (settings.whileDriving == 'wait') {
      await snoozeTask(t, 3);
      return true;
    }
    // Speak softly instead of the alarm, then listen for a short reply.
    await Alarms.silence(alarmId);
    final bn = settings.speechLocale.startsWith('bn');
    await voice.speak(
        bn ? 'রিমাইন্ডার: ${t.title}।' : 'Reminder: ${t.title}. Say done, or later.',
        localeId: settings.speechLocale);
    final reply = await voice.listen(
        localeId: settings.speechLocale,
        listenFor: const Duration(seconds: 6),
        pauseFor: const Duration(seconds: 2));
    switch (parseRingCommand(reply)) {
      case DoneCommand():
        await completeTask(t);
        await voice.speak(bn ? 'সম্পন্ন।' : 'Marked as done.',
            localeId: settings.speechLocale);
      case SnoozeCommand(:final minutes):
        await snoozeTask(t, minutes);
        await voice.speak(bn ? 'ঠিক আছে।' : 'Okay.', localeId: settings.speechLocale);
      case UnknownCommand():
        await snoozeTask(t, t.intervalMinutes ?? settings.intervalMinutes);
    }
    return true;
  }

  Future<void> saveSettings() async {
    await settings.save();
    for (final t in activeTasks) {
      await Alarms.schedule(t, settings);
    }
    notifyListeners();
  }
}
