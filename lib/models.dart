/// Data types used across the app.
library;

enum RepeatKind { none, daily, weekly, monthly }

/// How a task repeats.
///
/// * [RepeatKind.weekly] uses [weekdays] (1 = Monday … 7 = Sunday).
/// * [RepeatKind.monthly] uses the day range [monthStart]..[monthEnd], for
///   example 1..3 for "the first three days of every month".
class Recurrence {
  final RepeatKind kind;
  final Set<int> weekdays;
  final int monthStart;
  final int monthEnd;

  const Recurrence({
    this.kind = RepeatKind.none,
    this.weekdays = const {},
    this.monthStart = 1,
    this.monthEnd = 1,
  });

  static const none = Recurrence();

  bool get repeats => kind != RepeatKind.none;

  Map<String, Object?> toMap() => {
        'repeat_kind': kind.name,
        'weekdays': (weekdays.toList()..sort()).join(','),
        'month_start': monthStart,
        'month_end': monthEnd,
      };

  factory Recurrence.fromMap(Map<String, Object?> m) {
    final days = (m['weekdays'] as String? ?? '')
        .split(',')
        .where((s) => s.isNotEmpty)
        .map(int.parse)
        .toSet();
    return Recurrence(
      kind: RepeatKind.values.byName(m['repeat_kind'] as String? ?? 'none'),
      weekdays: days,
      monthStart: m['month_start'] as int? ?? 1,
      monthEnd: m['month_end'] as int? ?? 1,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Recurrence &&
      other.kind == kind &&
      other.monthStart == monthStart &&
      other.monthEnd == monthEnd &&
      other.weekdays.length == weekdays.length &&
      other.weekdays.containsAll(weekdays);

  @override
  int get hashCode => Object.hash(kind, monthStart, monthEnd,
      Object.hashAllUnordered(weekdays));

  @override
  String toString() => describe();

  /// A short human description, e.g. "Every month, days 1–3".
  String describe() {
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    switch (kind) {
      case RepeatKind.none:
        return 'Does not repeat';
      case RepeatKind.daily:
        return 'Every day';
      case RepeatKind.weekly:
        final d = weekdays.toList()..sort();
        return d.isEmpty
            ? 'Every week'
            : 'Every ${d.map((x) => names[x - 1]).join(', ')}';
      case RepeatKind.monthly:
        return monthStart == monthEnd
            ? 'Every month on day $monthStart'
            : 'Every month, days $monthStart–$monthEnd';
    }
  }
}

class Task {
  final int? id;
  final String title;
  final String details;

  /// When the current occurrence is due. Null means "no reminder".
  final DateTime? dueAt;

  /// When the alarm will ring next (after a snooze). Null means [dueAt].
  final DateTime? nextRingAt;
  final Recurrence recurrence;

  /// Minutes between repeat rings for this task. Null uses the app default.
  final int? intervalMinutes;
  final bool done;
  final DateTime createdAt;

  Task({
    this.id,
    required this.title,
    this.details = '',
    this.dueAt,
    this.nextRingAt,
    this.recurrence = Recurrence.none,
    this.intervalMinutes,
    this.done = false,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Task copyWith({
    int? id,
    String? title,
    String? details,
    DateTime? Function()? dueAt,
    DateTime? Function()? nextRingAt,
    Recurrence? recurrence,
    int? Function()? intervalMinutes,
    bool? done,
  }) =>
      Task(
        id: id ?? this.id,
        title: title ?? this.title,
        details: details ?? this.details,
        dueAt: dueAt != null ? dueAt() : this.dueAt,
        nextRingAt: nextRingAt != null ? nextRingAt() : this.nextRingAt,
        recurrence: recurrence ?? this.recurrence,
        intervalMinutes:
            intervalMinutes != null ? intervalMinutes() : this.intervalMinutes,
        done: done ?? this.done,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'details': details,
        'due_at': dueAt?.millisecondsSinceEpoch,
        'next_ring_at': nextRingAt?.millisecondsSinceEpoch,
        'interval_minutes': intervalMinutes,
        'done': done ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
        ...recurrence.toMap(),
      };

  factory Task.fromMap(Map<String, Object?> m) => Task(
        id: m['id'] as int?,
        title: m['title'] as String,
        details: m['details'] as String? ?? '',
        dueAt: _date(m['due_at']),
        nextRingAt: _date(m['next_ring_at']),
        intervalMinutes: m['interval_minutes'] as int?,
        done: (m['done'] as int? ?? 0) == 1,
        createdAt: _date(m['created_at']) ?? DateTime.now(),
        recurrence: Recurrence.fromMap(m),
      );
}

class Note {
  final int? id;
  final String title;
  final String body;
  final bool pinned;
  final List<String> tags;
  final DateTime updatedAt;

  Note({
    this.id,
    this.title = '',
    this.body = '',
    this.pinned = false,
    this.tags = const [],
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  Note copyWith({
    int? id,
    String? title,
    String? body,
    bool? pinned,
    List<String>? tags,
  }) =>
      Note(
        id: id ?? this.id,
        title: title ?? this.title,
        body: body ?? this.body,
        pinned: pinned ?? this.pinned,
        tags: tags ?? this.tags,
        updatedAt: DateTime.now(),
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'body': body,
        'pinned': pinned ? 1 : 0,
        'tags': tags.join(','),
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory Note.fromMap(Map<String, Object?> m) => Note(
        id: m['id'] as int?,
        title: m['title'] as String? ?? '',
        body: m['body'] as String? ?? '',
        pinned: (m['pinned'] as int? ?? 0) == 1,
        tags: (m['tags'] as String? ?? '')
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
        updatedAt: _date(m['updated_at']),
      );

  bool matches(String query) {
    final q = query.toLowerCase();
    return title.toLowerCase().contains(q) ||
        body.toLowerCase().contains(q) ||
        tags.any((t) => t.toLowerCase().contains(q));
  }
}

/// One entry in the Done list.
class Completion {
  final int? id;
  final int taskId;
  final String title;
  final DateTime completedAt;

  Completion({
    this.id,
    required this.taskId,
    required this.title,
    required this.completedAt,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'task_id': taskId,
        'title': title,
        'completed_at': completedAt.millisecondsSinceEpoch,
      };

  factory Completion.fromMap(Map<String, Object?> m) => Completion(
        id: m['id'] as int?,
        taskId: m['task_id'] as int,
        title: m['title'] as String,
        completedAt: _date(m['completed_at'])!,
      );
}

DateTime? _date(Object? v) =>
    v == null ? null : DateTime.fromMillisecondsSinceEpoch(v as int);

/// A reminder the app found in a message or email, waiting for approval.
class Suggestion {
  final int? id;
  final String source;
  final String sender;
  final String text;
  final DateTime receivedAt;

  Suggestion({
    this.id,
    required this.source,
    required this.sender,
    required this.text,
    required this.receivedAt,
  });

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'source': source,
        'sender': sender,
        'text': text,
        'received_at': receivedAt.millisecondsSinceEpoch,
      };

  factory Suggestion.fromMap(Map<String, Object?> m) => Suggestion(
        id: m['id'] as int?,
        source: m['source'] as String? ?? '',
        sender: m['sender'] as String? ?? '',
        text: m['text'] as String? ?? '',
        receivedAt: _date(m['received_at']) ?? DateTime.now(),
      );
}
