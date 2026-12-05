/// Turns dictated sentences into tasks, and alarm replies into commands.
///
/// English is parsed fully. Bengali digits are converted, and common Bengali
/// alarm replies ("হয়ে গেছে", "পরে") are understood.
library;

import 'models.dart';
import 'schedule.dart';

class ParsedTask {
  final String title;
  final DateTime? dueAt;
  final Recurrence recurrence;
  final int? intervalMinutes;

  const ParsedTask({
    required this.title,
    this.dueAt,
    this.recurrence = Recurrence.none,
    this.intervalMinutes,
  });

  @override
  String toString() =>
      'ParsedTask($title, due: $dueAt, $recurrence, every: $intervalMinutes)';
}

const _months = {
  'january': 1, 'jan': 1, 'february': 2, 'feb': 2, 'march': 3, 'mar': 3,
  'april': 4, 'apr': 4, 'may': 5, 'june': 6, 'jun': 6, 'july': 7, 'jul': 7,
  'august': 8, 'aug': 8, 'september': 9, 'sep': 9, 'sept': 9, 'october': 10,
  'oct': 10, 'november': 11, 'nov': 11, 'december': 12, 'dec': 12,
};

const _weekdays = {
  'monday': 1, 'tuesday': 2, 'wednesday': 3, 'thursday': 4, 'friday': 5,
  'saturday': 6, 'sunday': 7,
};

const _smallNumbers = {
  'a': 1, 'an': 1, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5,
  'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11,
  'twelve': 12, 'fifteen': 15, 'twenty': 20, 'thirty': 30, 'forty five': 45,
  'first': 1, 'second': 2, 'third': 3, 'fourth': 4, 'fifth': 5,
};

const _monthNames =
    'january|february|march|april|may|june|july|august|september|october|'
    'november|december|jan|feb|mar|apr|jun|jul|aug|sept|sep|oct|nov|dec';
const _dayNames =
    'monday|tuesday|wednesday|thursday|friday|saturday|sunday';
const _num = r'(\d{1,2}|a|an|one|two|three|four|five|six|seven|eight|nine|ten|'
    r'eleven|twelve|fifteen|twenty|thirty|forty five|first|second|third|'
    r'fourth|fifth)';
const _ord = r'(?:st|nd|rd|th)?';

int? _toInt(String? s) {
  if (s == null) return null;
  return int.tryParse(s) ?? _smallNumbers[s.trim()];
}

/// Replaces Bengali digits with ASCII digits.
String normalizeDigits(String s) {
  const bn = '০১২৩৪৫৬৭৮৯';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = bn.indexOf(ch);
    b.write(i >= 0 ? '$i' : ch);
  }
  return b.toString();
}

ParsedTask parseTask(String input, {DateTime? now, int defaultHour = 9}) {
  final clock = now ?? DateTime.now();
  var s = ' ${normalizeDigits(input).toLowerCase().trim()} ';
  s = s.replaceAll(RegExp(r'[,!?]'), ' ').replaceAll(RegExp(r'\s+'), ' ');

  int? interval;
  var recurrence = Recurrence.none;
  int? hour, minute;
  DateTime? date;
  Duration? relative;

  String cut(RegExp re, void Function(Match m) onMatch) {
    final m = re.firstMatch(s);
    if (m != null) {
      onMatch(m);
      s = s.replaceRange(m.start, m.end, ' ');
    }
    return s;
  }

  // 1. Ring interval: "remind me every 15 minutes", "every half an hour".
  cut(RegExp(r' (?:and )?(?:remind me |ring |alarm )?every (?:half an? hour|half hour)\b'),
      (m) => interval = 30);
  cut(RegExp(' (?:and )?(?:remind me |ring |alarm )?every (?:$_num ?)?(minutes?|mins?|hours?|hrs?)\\b'),
      (m) {
    final n = _toInt(m.group(1)) ?? 1;
    interval = m.group(2)!.startsWith('h') ? n * 60 : n;
  });

  // 2. Monthly ranges.
  void monthly(int a, int b) => recurrence = Recurrence(
      kind: RepeatKind.monthly, monthStart: a, monthEnd: b < a ? a : b);
  cut(RegExp(' (?:in |on |during )?the first $_num days of (?:every|each|the) month\\b'),
      (m) => monthly(1, _toInt(m.group(1)) ?? 1));
  cut(RegExp(' (?:on |from |between )?(?:the )?$_num$_ord(?: day)? (?:to|till|until|through|and|-) (?:the )?$_num$_ord(?: day)?(?: day)? (?:of )?(?:every|each) month\\b'),
      (m) => monthly(_toInt(m.group(1)) ?? 1, _toInt(m.group(2)) ?? 1));
  cut(RegExp(' (?:every|each) month (?:on |from |between )?(?:the )?$_num$_ord(?: day)?(?: (?:to|till|until|through|and|-) (?:the )?$_num$_ord(?: day)?)?\\b'),
      (m) {
    final a = _toInt(m.group(1)) ?? 1;
    monthly(a, _toInt(m.group(2)) ?? a);
  });
  cut(RegExp(' (?:on )?(?:the )?$_num$_ord(?: day)? of (?:every|each) month\\b'),
      (m) {
    final a = _toInt(m.group(1)) ?? 1;
    monthly(a, a);
  });
  cut(RegExp(' monthly(?: on (?:the )?$_num$_ord)?\\b'), (m) {
    final a = _toInt(m.group(1)) ?? clock.day;
    monthly(a, a);
  });

  // 3. Weekly and daily.
  cut(RegExp(' (?:every|each) ((?:(?:$_dayNames)s?(?: and | or | )?)+)'), (m) {
    final days = RegExp(_dayNames)
        .allMatches(m.group(1)!)
        .map((d) => _weekdays[d.group(0)]!)
        .toSet();
    recurrence = Recurrence(kind: RepeatKind.weekly, weekdays: days);
  });
  cut(RegExp(' (?:every week|weekly)(?: on ((?:(?:$_dayNames)(?: and | )?)+))?'), (m) {
    final days = m.group(1) == null
        ? <int>{}
        : RegExp(_dayNames)
            .allMatches(m.group(1)!)
            .map((d) => _weekdays[d.group(0)]!)
            .toSet();
    recurrence = Recurrence(kind: RepeatKind.weekly, weekdays: days);
  });
  cut(RegExp(r' (?:every ?day|daily|each day|every morning|every evening|every night)\b'),
      (m) {
    recurrence = const Recurrence(kind: RepeatKind.daily);
    final w = m.group(0)!;
    if (w.contains('morning')) hour ??= 8;
    if (w.contains('evening')) hour ??= 18;
    if (w.contains('night')) hour ??= 21;
  });

  // 4. Relative times: "in 2 hours", "in half an hour".
  cut(RegExp(r' in (?:half an? hour|half hour)\b'),
      (m) => relative = const Duration(minutes: 30));
  cut(RegExp(' in $_num ?(minutes?|mins?|hours?|hrs?|days?)\\b'), (m) {
    final n = _toInt(m.group(1)) ?? 1;
    final u = m.group(2)!;
    relative = u.startsWith('d')
        ? Duration(days: n)
        : u.startsWith('h')
            ? Duration(hours: n)
            : Duration(minutes: n);
  });

  // 5. Clock time.
  String? meridiem;
  cut(RegExp(r' (?:at |by |around )?(\d{1,2})(?:[:.](\d{2}))? ?(a\.?m\.?|p\.?m\.?|o.?clock)(?= |$)'),
      (m) {
    hour = int.parse(m.group(1)!);
    minute = m.group(2) == null ? 0 : int.parse(m.group(2)!);
    meridiem = m.group(3);
  });
  if (hour == null || minute == null) {
    cut(RegExp(r' (?:at|by|around) (\d{1,2})(?:[:.](\d{2}))?(?= |$)'), (m) {
      hour = int.parse(m.group(1)!);
      minute = m.group(2) == null ? 0 : int.parse(m.group(2)!);
    });
  }
  cut(RegExp(r' (?:at )?noon\b'), (m) {
    hour = 12;
    minute = 0;
    meridiem = 'noon';
  });
  cut(RegExp(r' (?:at )?midnight\b'), (m) {
    hour = 0;
    minute = 0;
    meridiem = 'midnight';
  });
  bool pmHint = false, amHint = false;
  cut(RegExp(r' (?:in the |this )?(afternoon|evening)\b'), (m) => pmHint = true);
  cut(RegExp(r' (?:at night|tonight)\b'), (m) {
    pmHint = true;
    date ??= DateTime(clock.year, clock.month, clock.day);
    hour ??= 20;
  });
  cut(RegExp(r' (?:in the |this )?morning\b'), (m) => amHint = true);

  if (hour != null) {
    final mer = meridiem ?? '';
    if (mer.startsWith('p') && hour! < 12) hour = hour! + 12;
    if (mer.startsWith('a') && hour == 12) hour = 0;
    if (mer.isEmpty || mer.startsWith('o')) {
      if (pmHint && hour! < 12) {
        hour = hour! + 12;
      } else if (!amHint && hour! >= 1 && hour! <= 6) {
        // "at 5" almost always means 5 pm.
        hour = hour! + 12;
      }
    }
    minute ??= 0;
  } else if (amHint) {
    hour = 8;
    minute = 0;
  } else if (pmHint) {
    hour = 17;
    minute = 0;
  }

  // 6. Dates.
  DateTime day0(DateTime d) => DateTime(d.year, d.month, d.day);
  final today = day0(clock);
  cut(RegExp(r' (?:the )?day after tomorrow\b'),
      (m) => date = today.add(const Duration(days: 2)));
  cut(RegExp(r' tomorrow\b'), (m) => date = today.add(const Duration(days: 1)));
  cut(RegExp(r' today\b'), (m) => date = today);
  cut(RegExp(' (?:on )?(next |this |coming )?($_dayNames)\\b'), (m) {
    final want = _weekdays[m.group(2)]!;
    var diff = (want - today.weekday) % 7;
    if (m.group(1)?.trim() == 'next' && diff == 0) diff = 7;
    date = today.add(Duration(days: diff));
  });
  int yearFor(int month, int dayOfMonth, String? y) {
    if (y != null) {
      final n = int.parse(y);
      return n < 100 ? 2000 + n : n;
    }
    final candidate = DateTime(today.year, month, dayOfMonth);
    return candidate.isBefore(today) ? today.year + 1 : today.year;
  }

  cut(RegExp(' (?:on )?(?:the )?(\\d{1,2})$_ord (?:of )?($_monthNames)(?: (\\d{4}))?\\b'),
      (m) {
    final d = int.parse(m.group(1)!), mo = _months[m.group(2)]!;
    date = DateTime(yearFor(mo, d, m.group(3)), mo, d);
  });
  cut(RegExp(' (?:on )?($_monthNames) (\\d{1,2})$_ord(?: (\\d{4}))?\\b'), (m) {
    final d = int.parse(m.group(2)!), mo = _months[m.group(1)]!;
    date = DateTime(yearFor(mo, d, m.group(3)), mo, d);
  });
  cut(RegExp(r' (?:on )?(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?\b'), (m) {
    // Day/month order, as used in Bangladesh.
    final d = int.parse(m.group(1)!), mo = int.parse(m.group(2)!);
    if (mo >= 1 && mo <= 12 && d >= 1 && d <= 31) {
      date = DateTime(yearFor(mo, d, m.group(3)), mo, d);
    }
  });
  cut(RegExp(' on the (\\d{1,2})$_ord\\b'), (m) {
    final d = int.parse(m.group(1)!);
    var c = DateTime(today.year, today.month, d);
    if (c.isBefore(today)) c = DateTime(today.year, today.month + 1, d);
    date = c;
  });

  // 7. Work out the due time.
  DateTime? due;
  if (relative != null) {
    due = clock.add(relative!);
  } else if (recurrence.repeats) {
    due = firstOccurrence(recurrence, clock, hour ?? defaultHour, minute ?? 0);
  } else if (date != null) {
    due = DateTime(date!.year, date!.month, date!.day, hour ?? defaultHour,
        minute ?? 0);
  } else if (hour != null) {
    due = firstOccurrence(Recurrence.none, clock, hour!, minute!);
  } else if (interval != null) {
    due = clock.add(const Duration(minutes: 1));
  }

  return ParsedTask(
    title: _cleanTitle(s),
    dueAt: due,
    recurrence: recurrence,
    intervalMinutes: interval,
  );
}

String _cleanTitle(String s) {
  var t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  final lead = RegExp(
      r'^(?:(?:please|ok|okay|hey|add|a|new|task|reminder|set|create|remind me|'
      r'remind|me|to|that|i have to|i need to|i must|i should|i want to|'
      r'i have|i need|i will|i)\b ?)+');
  t = t.replaceFirst(lead, '');
  final trail = RegExp(
      r'(?: (?:please|on|at|by|the|of|and|for|from|to|in|every|remind me))+$');
  t = t.replaceFirst(trail, '').trim();
  if (t.isEmpty) return 'New task';
  return t[0].toUpperCase() + t.substring(1);
}

/// What the person said in reply to a ringing alarm.
sealed class RingCommand {
  const RingCommand();
}

class DoneCommand extends RingCommand {
  const DoneCommand();
}

class SnoozeCommand extends RingCommand {
  /// Null means "use the default snooze time".
  final int? minutes;
  const SnoozeCommand(this.minutes);
}

class UnknownCommand extends RingCommand {
  const UnknownCommand();
}

RingCommand parseRingCommand(String input) {
  final s = ' ${normalizeDigits(input).toLowerCase().trim()} ';

  final amount = RegExp(
          '(?:in |after |for )?(half an? hour|half hour|$_num ?(minutes?|mins?|hours?|hrs?|ঘন্টা|ঘণ্টা|মিনিট))')
      .firstMatch(s);
  if (amount != null) {
    if (amount.group(1)!.startsWith('half')) return const SnoozeCommand(30);
    final n = _toInt(amount.group(2)) ?? 1;
    final u = amount.group(3)!;
    final hours = u.startsWith('h') || u.startsWith('ঘ');
    return SnoozeCommand(hours ? n * 60 : n);
  }
  if (RegExp(r'\b(?:not yet|not done|later|snooze|remind me|wait|busy|after)\b')
          .hasMatch(s) ||
      s.contains('পরে') ||
      s.contains('এখন না')) {
    return const SnoozeCommand(null);
  }
  if (RegExp(r'\b(?:done|did it|finished|finish|complete|completed|yes|ok|okay|'
              r'stop|paid|handled|taken care)\b')
          .hasMatch(s) ||
      s.contains('হয়ে গেছে') ||
      s.contains('হয়েছে') ||
      s.contains('করেছি') ||
      s.contains('শেষ') ||
      s.contains('ডান')) {
    return const DoneCommand();
  }
  return const UnknownCommand();
}
