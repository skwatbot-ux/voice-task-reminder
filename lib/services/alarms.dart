import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:alarm/utils/alarm_set.dart';
import 'package:material_ui/material_ui.dart' show Color;

import '../models.dart';
import 'settings.dart';

/// Wraps the alarm plugin. One alarm per task; the alarm id is the task id.
class Alarms {
  static Future<void> init() => Alarm.init();

  static Stream<AlarmSet> get ringing => Alarm.ringing;

  static Stream<AlarmEvent> get events => Alarm.events;

  /// Schedules (or replaces) the alarm for [task], or removes it when the
  /// task has nothing left to ring for.
  static Future<void> schedule(Task task, AppSettings s) async {
    final id = task.id;
    if (id == null) return;
    final at = task.nextRingAt ?? task.dueAt;
    if (task.done || at == null) {
      await Alarm.stop(id);
      return;
    }
    final soonest = DateTime.now().add(const Duration(seconds: 5));
    final interval = task.intervalMinutes ?? s.intervalMinutes;
    await Alarm.set(
      alarmSettings: AlarmSettings(
        id: id,
        dateTime: at.isBefore(soonest) ? soonest : at,
        assetAudioPath: null, // the phone's own alarm sound
        loopAudio: true,
        vibrate: true,
        warningNotificationOnKill: false,
        androidFullScreenIntent: true,
        allowAlarmOverlap: false,
        allowSameSecondScheduling: true,
        preferConnectedAudioDevice: s.useEarphones,
        androidSnoozeDuration: Duration(minutes: interval),
        payload: '$id',
        volumeSettings: VolumeSettings.fade(
          volume: null,
          fadeDuration: const Duration(seconds: 4),
        ),
        notificationSettings: NotificationSettings(
          title: 'Task reminder',
          body: task.title,
          // No stop button: a task only stops ringing when it is marked done
          // in the app, or snoozed.
          androidSnoozeButton: 'Snooze ${formatMinutes(interval)}',
          androidStopAlarmOnDismiss: false,
          iconColor: const Color(0xff1565c0),
        ),
      ),
    );
  }

  static Future<void> cancel(int id) => Alarm.stop(id);

  /// Silences a ringing alarm without changing the task.
  static Future<void> silence(int id) => Alarm.stop(id);

  static Future<bool> exists(int id) async => await Alarm.getAlarm(id) != null;
}
