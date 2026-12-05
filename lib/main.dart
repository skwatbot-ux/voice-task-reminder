import 'dart:async';

import 'package:alarm/utils/alarm_set.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'screens/home_screen.dart';
import 'screens/ring_screen.dart';
import 'services/alarms.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Alarms.init();
  final state = await AppState.load();
  runApp(ChangeNotifierProvider.value(value: state, child: const ReminderApp()));
}

class ReminderApp extends StatefulWidget {
  const ReminderApp({super.key});

  @override
  State<ReminderApp> createState() => _ReminderAppState();
}

class _ReminderAppState extends State<ReminderApp> {
  StreamSubscription<AlarmSet>? _ringSub;
  final Set<int> _showing = {};

  @override
  void initState() {
    super.initState();
    _ringSub = Alarms.ringing.listen(_onRinging);
  }

  @override
  void dispose() {
    _ringSub?.cancel();
    super.dispose();
  }

  Future<void> _onRinging(AlarmSet set) async {
    for (final alarm in set.alarms) {
      if (_showing.contains(alarm.id)) continue;
      _showing.add(alarm.id);
      // Wait for the first frame when the alarm launched the app.
      while (navigatorKey.currentState == null) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await navigatorKey.currentState!.push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => RingScreen(alarmId: alarm.id),
      ));
      _showing.remove(alarm.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Voice Task Reminder',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff1565c0)),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xff1565c0), brightness: Brightness.dark),
      ),
      home: const HomeScreen(),
    );
  }
}
