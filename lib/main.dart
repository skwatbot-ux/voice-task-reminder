import 'dart:async';

import 'package:alarm/utils/alarm_set.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'calling/call_screen.dart';
import 'calling/calling_service.dart';
import 'screens/home_screen.dart';
import 'screens/ring_screen.dart';
import 'screens/voice_add_sheet.dart';
import 'services/alarms.dart';
import 'services/native.dart';

final navigatorKey = GlobalKey<NavigatorState>();

/// Selected tab on the home screen
/// (0 tasks, 1 notes, 2 calls, 3 suggestions, 4 done).
final homeTab = ValueNotifier<int>(0);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Alarms.init();
  final state = await AppState.load();
  final calls = CallingService();
  // Calling must never stop reminders from working, so failures are ignored.
  calls.init().catchError((Object _) {});
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: state),
      ChangeNotifierProvider.value(value: calls),
    ],
    child: const ReminderApp(),
  ));
}

class ReminderApp extends StatefulWidget {
  const ReminderApp({super.key});

  @override
  State<ReminderApp> createState() => _ReminderAppState();
}

class _ReminderAppState extends State<ReminderApp> with WidgetsBindingObserver {
  StreamSubscription<AlarmSet>? _ringSub;
  StreamSubscription<String>? _answerSub;
  final Set<int> _showing = {};

  @override
  void initState() {
    super.initState();
    _ringSub = Alarms.ringing.listen(_onRinging);
    final calls = context.read<CallingService>();
    _answerSub = calls.answeredCalls.stream.listen((callId) async {
      while (navigatorKey.currentState == null) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await navigatorKey.currentState!.push(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => CallScreen(title: 'Call', join: () => calls.joinCall(callId)),
      ));
    });
    WidgetsBinding.instance.addObserver(this);
    NativeBridge.onLaunchAction(_onLaunch);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onLaunch());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _onLaunch();
  }

  /// Picks up new message suggestions, shared text, and notification taps.
  Future<void> _onLaunch() async {
    final state = context.read<AppState>();
    if (_launching) return;
    _launching = true;
    try {
      await _handleLaunch(state);
    } finally {
      _launching = false;
    }
  }

  bool _launching = false;

  Future<void> _handleLaunch(AppState state) async {
    await state.importMessages();
    final a = await NativeBridge.takeLaunchAction();
    if (a.openSuggestions) {
      navigatorKey.currentState?.popUntil((r) => r.isFirst);
      homeTab.value = 3;
    }
    final shared = a.sharedText;
    final ctx = navigatorKey.currentContext;
    if (shared != null && shared.trim().isNotEmpty && ctx != null && ctx.mounted) {
      await showVoiceAddSheet(ctx, initialText: shared);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ringSub?.cancel();
    _answerSub?.cancel();
    super.dispose();
  }

  Future<void> _onRinging(AlarmSet set) async {
    final state = context.read<AppState>();
    for (final alarm in set.alarms) {
      if (_showing.contains(alarm.id)) continue;
      _showing.add(alarm.id);
      if (await state.handleQuietModes(alarm.id)) {
        _showing.remove(alarm.id);
        continue;
      }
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
