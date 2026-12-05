/// Date maths for task occurrences. Pure functions, no Flutter imports.
library;

import 'models.dart';

int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

DateTime _at(int y, int m, int d, int hour, int minute) =>
    DateTime(y, m, d, hour, minute);

/// The first occurrence of [r] at [hour]:[minute] that is not before [from].
///
/// For a monthly day range (e.g. days 1–3), if [from] already falls inside
/// the range and today's time has passed, the occurrence is [from] itself so
/// the reminder starts right away instead of waiting a month.
DateTime firstOccurrence(Recurrence r, DateTime from, int hour, int minute) {
  switch (r.kind) {
    case RepeatKind.none:
      var t = _at(from.year, from.month, from.day, hour, minute);
      if (t.isBefore(from)) t = _at(t.year, t.month, t.day + 1, hour, minute);
      return t;
    case RepeatKind.daily:
      var t = _at(from.year, from.month, from.day, hour, minute);
      if (t.isBefore(from)) t = _at(t.year, t.month, t.day + 1, hour, minute);
      return t;
    case RepeatKind.weekly:
      final days = r.weekdays.isEmpty ? {from.weekday} : r.weekdays;
      for (var i = 0; i <= 7; i++) {
        final t = _at(from.year, from.month, from.day + i, hour, minute);
        if (days.contains(t.weekday) && !t.isBefore(from)) return t;
      }
      throw StateError('unreachable');
    case RepeatKind.monthly:
      final dim = daysInMonth(from.year, from.month);
      final start = r.monthStart.clamp(1, dim);
      final end = r.monthEnd.clamp(start, dim);
      final startThisMonth = _at(from.year, from.month, start, hour, minute);
      if (!startThisMonth.isBefore(from)) return startThisMonth;
      if (from.day <= end) {
        final today = _at(from.year, from.month, from.day, hour, minute);
        return today.isBefore(from) ? from : today;
      }
      final nextStart = r.monthStart
          .clamp(1, daysInMonth(from.year, from.month + 1));
      return _at(from.year, from.month + 1, nextStart, hour, minute);
  }
}

/// The occurrence after [current], or null for a one-off task.
///
/// Called when a repeating task is marked done.
DateTime? nextOccurrence(Recurrence r, DateTime current) {
  final h = current.hour, m = current.minute;
  switch (r.kind) {
    case RepeatKind.none:
      return null;
    case RepeatKind.daily:
      return _at(current.year, current.month, current.day + 1, h, m);
    case RepeatKind.weekly:
      final days = r.weekdays.isEmpty ? {current.weekday} : r.weekdays;
      for (var i = 1; i <= 7; i++) {
        final t = _at(current.year, current.month, current.day + i, h, m);
        if (days.contains(t.weekday)) return t;
      }
      throw StateError('unreachable');
    case RepeatKind.monthly:
      final y = current.month == 12 ? current.year + 1 : current.year;
      final mo = current.month == 12 ? 1 : current.month + 1;
      return _at(y, mo, r.monthStart.clamp(1, daysInMonth(y, mo)), h, m);
  }
}

/// True when [now] is the last day of a monthly range, e.g. the 3rd for 1–3.
bool isLastDayOfRange(Recurrence r, DateTime now) {
  if (r.kind != RepeatKind.monthly || r.monthStart == r.monthEnd) return false;
  final end = r.monthEnd.clamp(1, daysInMonth(now.year, now.month));
  return now.day == end;
}
