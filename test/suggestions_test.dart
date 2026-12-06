import 'package:flutter_test/flutter_test.dart';
import 'package:voice_task_reminder/models.dart';
import 'package:voice_task_reminder/screens/suggestions_tab.dart';

void main() {
  test('WhatsApp message becomes a dated draft task', () {
    final s = Suggestion(
      source: 'WhatsApp',
      sender: 'School',
      text: 'Parents meeting tomorrow at 10 am in the main hall',
      receivedAt: DateTime.now(),
    );
    final t = draftFromMessage(s, 9);
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    expect(t.dueAt, DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 10));
    expect(t.title, startsWith('Parents meeting'));
    expect(t.details, contains('School (WhatsApp)'));
  });
}
