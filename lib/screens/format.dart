import 'package:intl/intl.dart';

String formatDue(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(d.year, d.month, d.day);
  final time = DateFormat.jm().format(d);
  final diff = day.difference(today).inDays;
  if (diff == 0) return 'Today, $time';
  if (diff == 1) return 'Tomorrow, $time';
  if (diff == -1) return 'Yesterday, $time';
  if (diff > 1 && diff < 7) return '${DateFormat.EEEE().format(d)}, $time';
  final sameYear = d.year == n.year;
  return '${(sameYear ? DateFormat('d MMM') : DateFormat('d MMM y')).format(d)}, $time';
}
