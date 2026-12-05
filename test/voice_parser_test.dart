import 'package:flutter_test/flutter_test.dart';
import 'package:voice_task_reminder/models.dart';
import 'package:voice_task_reminder/voice_parser.dart';

void main() {
  // Saturday 5 December 2026, 3:10 pm.
  final now = DateTime(2026, 12, 5, 15, 10);
  ParsedTask p(String s) => parseTask(s, now: now);

  test('tomorrow at 5 pm', () {
    final r = p('Remind me to pay electricity bill tomorrow at 5 pm');
    expect(r.title, 'Pay electricity bill');
    expect(r.dueAt, DateTime(2026, 12, 6, 17, 0));
    expect(r.recurrence.repeats, isFalse);
  });

  test('bare "at 5" means 5 pm', () {
    final r = p('call the bank at 5');
    expect(r.title, 'Call the bank');
    expect(r.dueAt, DateTime(2026, 12, 5, 17, 0));
  });

  test('time already passed today moves to tomorrow', () {
    final r = p('take medicine at 9 am');
    expect(r.dueAt, DateTime(2026, 12, 6, 9, 0));
  });

  test('24-hour time', () {
    expect(p('meeting at 18:30').dueAt, DateTime(2026, 12, 5, 18, 30));
  });

  test('in 2 hours', () {
    final r = p('check the oven in 2 hours');
    expect(r.title, 'Check the oven');
    expect(r.dueAt, DateTime(2026, 12, 5, 17, 10));
  });

  test('specific date', () {
    final r = p('doctor appointment on 12 December at 10:30 am');
    expect(r.title, 'Doctor appointment');
    expect(r.dueAt, DateTime(2026, 12, 12, 10, 30));
  });

  test('past date rolls to next year', () {
    expect(p('renew passport on March 3').dueAt, DateTime(2027, 3, 3, 9, 0));
  });

  test('day/month numbers', () {
    expect(p('submit form on 20/12').dueAt, DateTime(2026, 12, 20, 9, 0));
  });

  test('weekday', () {
    final r = p('parents meeting on Monday at 10 am');
    expect(r.title, 'Parents meeting');
    expect(r.dueAt, DateTime(2026, 12, 7, 10, 0));
  });

  test('tuition fee on days 1 to 3 of every month', () {
    final r = p('pay children tuition fee from 1st to 3rd of every month at 10 am');
    expect(r.title, 'Pay children tuition fee');
    expect(r.recurrence,
        const Recurrence(kind: RepeatKind.monthly, monthStart: 1, monthEnd: 3));
    expect(r.dueAt, DateTime(2027, 1, 1, 10, 0));
  });

  test('first 3 days of every month', () {
    final r = p('pay tuition fee in the first 3 days of every month');
    expect(r.recurrence,
        const Recurrence(kind: RepeatKind.monthly, monthStart: 1, monthEnd: 3));
    expect(r.title, 'Pay tuition fee');
  });

  test('every month on the 10th', () {
    final r = p('pay rent every month on the 10th');
    expect(r.recurrence,
        const Recurrence(kind: RepeatKind.monthly, monthStart: 10, monthEnd: 10));
    expect(r.dueAt, DateTime(2026, 12, 10, 9, 0));
  });

  test('every day at 8 am with ring interval', () {
    final r = p('take vitamins every day at 8 am and remind me every 15 minutes');
    expect(r.title, 'Take vitamins');
    expect(r.recurrence.kind, RepeatKind.daily);
    expect(r.intervalMinutes, 15);
    expect(r.dueAt, DateTime(2026, 12, 6, 8, 0));
  });

  test('every Friday', () {
    final r = p('go to the mosque every friday at 1 pm');
    expect(r.recurrence.kind, RepeatKind.weekly);
    expect(r.recurrence.weekdays, {5});
    expect(r.dueAt, DateTime(2026, 12, 11, 13, 0));
  });

  test('every hour is an interval, not a schedule', () {
    final r = p('drink water every hour');
    expect(r.title, 'Drink water');
    expect(r.intervalMinutes, 60);
    expect(r.recurrence.repeats, isFalse);
    expect(r.dueAt, isNotNull);
  });

  test('no time means no reminder', () {
    final r = p('buy a new phone charger');
    expect(r.title, 'Buy a new phone charger');
    expect(r.dueAt, isNull);
  });

  test('tonight', () {
    expect(p('call mother tonight').dueAt, DateTime(2026, 12, 5, 20, 0));
  });

  test('Bengali digits', () {
    expect(p('meeting at ৫ pm').dueAt, DateTime(2026, 12, 5, 17, 0));
  });

  group('ring commands', () {
    test('done', () {
      expect(parseRingCommand('Done'), isA<DoneCommand>());
      expect(parseRingCommand("yes I've finished it"), isA<DoneCommand>());
      expect(parseRingCommand('হয়ে গেছে'), isA<DoneCommand>());
    });
    test('snooze with amount', () {
      final c = parseRingCommand('remind me in 1 hour');
      expect(c, isA<SnoozeCommand>());
      expect((c as SnoozeCommand).minutes, 60);
      expect((parseRingCommand('snooze 15 minutes') as SnoozeCommand).minutes,
          15);
      expect((parseRingCommand('half an hour') as SnoozeCommand).minutes, 30);
      expect((parseRingCommand('২ ঘন্টা পরে') as SnoozeCommand).minutes, 120);
    });
    test('snooze without amount', () {
      final c = parseRingCommand('later');
      expect((c as SnoozeCommand).minutes, isNull);
      expect(parseRingCommand('not yet'), isA<SnoozeCommand>());
    });
    test('unknown', () {
      expect(parseRingCommand('hmm'), isA<UnknownCommand>());
    });
  });
}
