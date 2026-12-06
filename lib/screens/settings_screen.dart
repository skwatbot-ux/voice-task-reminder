import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../services/native.dart';
import '../services/settings.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.settings;
    void update(void Function() f) {
      f();
      state.saveSettings();
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const _Header('Reminders'),
          ListTile(
            leading: const Icon(Icons.repeat),
            title: const Text('Ring again every'),
            subtitle: const Text('Until the task is marked done'),
            trailing: _MinutesDropdown(
              value: s.intervalMinutes,
              onChanged: (v) => update(() => s.intervalMinutes = v),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.snooze),
            title: const Text('Default snooze'),
            subtitle: const Text('When you just say "later" or "snooze"'),
            trailing: _MinutesDropdown(
              value: s.snoozeMinutes,
              onChanged: (v) => update(() => s.snoozeMinutes = v),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Ring for'),
            subtitle: const Text('If you don\'t answer, it snoozes itself'),
            trailing: DropdownButton<int>(
              value: s.ringSeconds,
              items: const [30, 60, 120, 300]
                  .map((v) => DropdownMenuItem(
                      value: v,
                      child: Text(v < 60 ? '$v sec' : '${v ~/ 60} min')))
                  .toList(),
              onChanged: (v) => update(() => s.ringSeconds = v!),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.wb_sunny_outlined),
            title: const Text('Time for tasks without a time'),
            trailing: DropdownButton<int>(
              value: s.defaultHour,
              items: [
                for (var h = 5; h <= 22; h++)
                  DropdownMenuItem(
                      value: h,
                      child: Text(TimeOfDay(hour: h, minute: 0).format(context))),
              ],
              onChanged: (v) => update(() => s.defaultHour = v!),
            ),
          ),
          const _Header('Voice'),
          SwitchListTile(
            secondary: const Icon(Icons.record_voice_over_outlined),
            title: const Text('Read the task aloud and listen for a reply'),
            subtitle: const Text('Say "done" or "remind me in 1 hour"'),
            value: s.readAloud,
            onChanged: (v) => update(() => s.readAloud = v),
          ),
          if (Platform.isAndroid)
            SwitchListTile(
              secondary: const Icon(Icons.headphones_outlined),
              title: const Text('Use earphones or car audio when connected'),
              subtitle: const Text('Otherwise alarms always play on the phone speaker'),
              value: s.useEarphones,
              onChanged: (v) => update(() => s.useEarphones = v),
            ),
          ListTile(
            leading: const Icon(Icons.translate),
            title: const Text('Voice language'),
            trailing: DropdownButton<String>(
              value: s.speechLocale,
              items: const [
                DropdownMenuItem(value: 'en-US', child: Text('English')),
                DropdownMenuItem(value: 'bn-BD', child: Text('বাংলা')),
              ],
              onChanged: (v) => update(() => s.speechLocale = v!),
            ),
          ),
          if (Platform.isAndroid) ...[
            const _Header('Driving and calls'),
            ListTile(
              leading: const Icon(Icons.directions_car_outlined),
              title: const Text('While Google Maps is navigating'),
              subtitle: Text(s.whileDriving == 'speak'
                  ? 'Read the task softly through the car audio, no loud alarm'
                  : 'Stay silent until navigation ends'),
              trailing: DropdownButton<String>(
                value: s.whileDriving,
                items: const [
                  DropdownMenuItem(value: 'speak', child: Text('Speak softly')),
                  DropdownMenuItem(value: 'wait', child: Text('Stay silent')),
                ],
                onChanged: (v) => update(() => s.whileDriving = v!),
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.phone_in_talk_outlined),
              title: const Text('Wait while I\'m on a call'),
              subtitle: const Text('Rings after the call ends'),
              value: s.quietOnCalls,
              onChanged: (v) => update(() => s.quietOnCalls = v),
            ),
          ],
          const _Header('Phone permissions'),
          if (Platform.isAndroid) const _NotificationAccessTile(),
          const _PermissionTile(
            icon: Icons.notifications_outlined,
            title: 'Notifications',
            permission: Permission.notification,
          ),
          if (Platform.isAndroid)
            const _PermissionTile(
              icon: Icons.alarm_on_outlined,
              title: 'Alarms & reminders',
              permission: Permission.scheduleExactAlarm,
            ),
          const _PermissionTile(
            icon: Icons.mic_none,
            title: 'Microphone',
            permission: Permission.microphone,
          ),
          if (Platform.isIOS)
            const _PermissionTile(
              icon: Icons.hearing,
              title: 'Speech recognition',
              permission: Permission.speech,
            ),
          if (Platform.isAndroid)
            const _PermissionTile(
              icon: Icons.battery_alert_outlined,
              title: 'Ignore battery optimisation',
              subtitle: 'Helps alarms ring on time on some phones',
              permission: Permission.ignoreBatteryOptimizations,
            ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );
}

class _MinutesDropdown extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _MinutesDropdown({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final choices = {...AppSettings.intervalChoices, value}.toList()..sort();
    return DropdownButton<int>(
      value: value,
      items: [
        for (final m in choices)
          DropdownMenuItem(value: m, child: Text(formatMinutes(m))),
      ],
      onChanged: (v) => onChanged(v!),
    );
  }
}

class _PermissionTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Permission permission;
  const _PermissionTile({
    required this.icon,
    required this.title,
    required this.permission,
    this.subtitle,
  });

  @override
  State<_PermissionTile> createState() => _PermissionTileState();
}

class _PermissionTileState extends State<_PermissionTile> {
  PermissionStatus? _status;

  @override
  void initState() {
    super.initState();
    widget.permission.status.then((s) => mounted ? setState(() => _status = s) : null);
  }

  @override
  Widget build(BuildContext context) {
    final granted = _status?.isGranted ?? false;
    return ListTile(
      leading: Icon(widget.icon),
      title: Text(widget.title),
      subtitle: widget.subtitle == null ? null : Text(widget.subtitle!),
      trailing: granted
          ? const Icon(Icons.check_circle, color: Colors.green)
          : FilledButton.tonal(
              onPressed: () async {
                var s = await widget.permission.request();
                if (s.isPermanentlyDenied) {
                  await openAppSettings();
                  s = await widget.permission.status;
                }
                if (mounted) setState(() => _status = s);
              },
              child: const Text('Allow'),
            ),
    );
  }
}

/// Notification access lets the app read WhatsApp/email notifications for
/// suggestions and see when navigation is running.
class _NotificationAccessTile extends StatefulWidget {
  const _NotificationAccessTile();

  @override
  State<_NotificationAccessTile> createState() => _NotificationAccessTileState();
}

class _NotificationAccessTileState extends State<_NotificationAccessTile>
    with WidgetsBindingObserver {
  bool _granted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final g = await NativeBridge.hasNotificationAccess();
    if (mounted) setState(() => _granted = g);
  }

  @override
  Widget build(BuildContext context) => ListTile(
        leading: const Icon(Icons.mark_email_unread_outlined),
        title: const Text('Notification access'),
        subtitle: const Text('For WhatsApp/email suggestions and driving mode'),
        trailing: _granted
            ? const Icon(Icons.check_circle, color: Colors.green)
            : FilledButton.tonal(
                onPressed: NativeBridge.openNotificationAccess,
                child: const Text('Allow'),
              ),
      );
}
