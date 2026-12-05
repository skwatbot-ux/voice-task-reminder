import 'package:flutter_test/flutter_test.dart';
import 'package:voice_task_reminder/models.dart';
import 'package:voice_task_reminder/schedule.dart';

void main() {
  const tuition =
      Recurrence(kind: RepeatKind.monthly, monthStart: 1, monthEnd: 3);

  test('monthly range: inside the window starts now', () {
    final from = DateTime(2026, 12, 2, 15, 0);
    expect(firstOccurrence(tuition, from, 10, 0), from);
  });

  test('monthly range: before the window waits for day 1', () {
    expect(firstOccurrence(tuition, DateTime(2026, 11, 30, 8), 10, 0),
        DateTime(2026, 12, 1, 10, 0));
  });

  test('monthly range: after the window goes to next month', () {
    expect(firstOccurrence(tuition, DateTime(2026, 12, 5, 8), 10, 0),
        DateTime(2027, 1, 1, 10, 0));
  });

  test('done on a monthly task moves to next month', () {
    expect(nextOccurrence(tuition, DateTime(2026, 12, 1, 10)),
        DateTime(2027, 1, 1, 10));
  });

  test('monthly on the 31st clamps to short months', () {
    const r = Recurrence(kind: RepeatKind.monthly, monthStart: 31, monthEnd: 31);
    expect(nextOccurrence(r, DateTime(2027, 1, 31, 9)), DateTime(2027, 2, 28, 9));
  });

  test('weekly picks the next chosen weekday', () {
    const r = Recurrence(kind: RepeatKind.weekly, weekdays: {1, 4});
    // Monday 7 Dec 2026 -> Thursday 10 Dec.
    expect(nextOccurrence(r, DateTime(2026, 12, 7, 9)), DateTime(2026, 12, 10, 9));
  });

  test('daily', () {
    expect(nextOccurrence(const Recurrence(kind: RepeatKind.daily),
        DateTime(2026, 12, 31, 8)), DateTime(2027, 1, 1, 8));
  });

  test('last day of the range', () {
    expect(isLastDayOfRange(tuition, DateTime(2026, 12, 3)), isTrue);
    expect(isLastDayOfRange(tuition, DateTime(2026, 12, 2)), isFalse);
  });
}
