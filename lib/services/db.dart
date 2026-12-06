import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models.dart';

/// Local storage for tasks, notes and the Done list.
class AppDatabase {
  final Database _db;
  AppDatabase._(this._db);

  static Future<AppDatabase> open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'voice_task_reminder.db'),
      version: 2,
      onUpgrade: (db, from, to) async {
        if (from < 2) await _createSuggestions(db);
      },
      onCreate: (db, _) async {
        await _createSuggestions(db);
        await db.execute('''
          CREATE TABLE tasks(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            details TEXT NOT NULL DEFAULT '',
            due_at INTEGER,
            next_ring_at INTEGER,
            interval_minutes INTEGER,
            done INTEGER NOT NULL DEFAULT 0,
            created_at INTEGER NOT NULL,
            repeat_kind TEXT NOT NULL DEFAULT 'none',
            weekdays TEXT NOT NULL DEFAULT '',
            month_start INTEGER NOT NULL DEFAULT 1,
            month_end INTEGER NOT NULL DEFAULT 1
          )''');
        await db.execute('''
          CREATE TABLE notes(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL DEFAULT '',
            body TEXT NOT NULL DEFAULT '',
            pinned INTEGER NOT NULL DEFAULT 0,
            tags TEXT NOT NULL DEFAULT '',
            updated_at INTEGER NOT NULL
          )''');
        await db.execute('''
          CREATE TABLE completions(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            task_id INTEGER NOT NULL,
            title TEXT NOT NULL,
            completed_at INTEGER NOT NULL
          )''');
      },
    );
    return AppDatabase._(db);
  }

  static Future<void> _createSuggestions(Database db) => db.execute('''
        CREATE TABLE suggestions(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          source TEXT NOT NULL,
          sender TEXT NOT NULL DEFAULT '',
          text TEXT NOT NULL,
          received_at INTEGER NOT NULL
        )''');

  Future<List<Suggestion>> suggestions() async =>
      (await _db.query('suggestions', orderBy: 'received_at DESC'))
          .map(Suggestion.fromMap)
          .toList();

  Future<Suggestion> addSuggestion(Suggestion s) async =>
      Suggestion.fromMap({...s.toMap(), 'id': await _db.insert('suggestions', s.toMap())});

  Future<void> deleteSuggestion(int id) =>
      _db.delete('suggestions', where: 'id = ?', whereArgs: [id]);

  Future<List<Task>> tasks() async =>
      (await _db.query('tasks')).map(Task.fromMap).toList();

  Future<Task> saveTask(Task t) async {
    if (t.id == null) {
      final id = await _db.insert('tasks', t.toMap());
      return t.copyWith(id: id);
    }
    await _db.update('tasks', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
    return t;
  }

  Future<void> deleteTask(int id) =>
      _db.delete('tasks', where: 'id = ?', whereArgs: [id]);

  Future<List<Note>> notes() async =>
      (await _db.query('notes', orderBy: 'pinned DESC, updated_at DESC'))
          .map(Note.fromMap)
          .toList();

  Future<Note> saveNote(Note n) async {
    if (n.id == null) {
      final id = await _db.insert('notes', n.toMap());
      return n.copyWith(id: id);
    }
    await _db.update('notes', n.toMap(), where: 'id = ?', whereArgs: [n.id]);
    return n;
  }

  Future<void> deleteNote(int id) =>
      _db.delete('notes', where: 'id = ?', whereArgs: [id]);

  Future<List<Completion>> completions() async =>
      (await _db.query('completions', orderBy: 'completed_at DESC', limit: 500))
          .map(Completion.fromMap)
          .toList();

  Future<void> addCompletion(Completion c) => _db.insert('completions', c.toMap());

  Future<void> clearCompletions() => _db.delete('completions');
}
