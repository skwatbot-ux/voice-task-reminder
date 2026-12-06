import 'package:shared_preferences/shared_preferences.dart';

/// User preferences, stored on the phone.
class AppSettings {
  /// Minutes between rings until a task is done.
  int intervalMinutes;

  /// Default snooze when the reply is just "later" or "snooze".
  int snoozeMinutes;

  /// How long an alarm rings before it snoozes itself by [intervalMinutes].
  int ringSeconds;

  /// Speak the task aloud when the alarm rings, then listen for a reply.
  bool readAloud;

  /// Play alarms through earphones or car Bluetooth when connected (Android).
  bool useEarphones;

  /// Speech language: 'en-US' or 'bn-BD'.
  String speechLocale;

  /// Hour used when a task has a date but no time.
  int defaultHour;

  /// While navigating: 'speak' reads the task aloud softly instead of the
  /// alarm; 'wait' stays silent until navigation ends.
  String whileDriving;

  /// Hold alarms during a phone or internet call and ring after it ends.
  bool quietOnCalls;

  AppSettings({
    this.intervalMinutes = 30,
    this.snoozeMinutes = 30,
    this.ringSeconds = 60,
    this.readAloud = true,
    this.useEarphones = true,
    this.speechLocale = 'en-US',
    this.defaultHour = 9,
    this.whileDriving = 'speak',
    this.quietOnCalls = true,
  });

  static const intervalChoices = [5, 10, 15, 20, 30, 45, 60, 90, 120];

  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return AppSettings(
      intervalMinutes: p.getInt('intervalMinutes') ?? 30,
      snoozeMinutes: p.getInt('snoozeMinutes') ?? 30,
      ringSeconds: p.getInt('ringSeconds') ?? 60,
      readAloud: p.getBool('readAloud') ?? true,
      useEarphones: p.getBool('useEarphones') ?? true,
      speechLocale: p.getString('speechLocale') ?? 'en-US',
      defaultHour: p.getInt('defaultHour') ?? 9,
      whileDriving: p.getString('whileDriving') ?? 'speak',
      quietOnCalls: p.getBool('quietOnCalls') ?? true,
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('intervalMinutes', intervalMinutes);
    await p.setInt('snoozeMinutes', snoozeMinutes);
    await p.setInt('ringSeconds', ringSeconds);
    await p.setBool('readAloud', readAloud);
    await p.setBool('useEarphones', useEarphones);
    await p.setString('speechLocale', speechLocale);
    await p.setInt('defaultHour', defaultHour);
    await p.setString('whileDriving', whileDriving);
    await p.setBool('quietOnCalls', quietOnCalls);
  }
}

String formatMinutes(int m) {
  if (m < 60) return '$m min';
  if (m % 60 == 0) return m == 60 ? '1 hour' : '${m ~/ 60} hours';
  return '${m ~/ 60} h ${m % 60} min';
}
