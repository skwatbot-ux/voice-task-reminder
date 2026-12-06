import 'dart:io';

import 'package:flutter/services.dart';

/// Android-only features implemented in Kotlin (MainActivity.kt and
/// MessageListenerService.kt). On iPhone every call returns a safe default.
class NativeBridge {
  static const _ch = MethodChannel('app/native');

  static bool get supported => Platform.isAndroid;

  /// Called when the app is opened from a share or a suggestion notification
  /// while it is already running.
  static void onLaunchAction(Future<void> Function() handler) {
    if (!supported) return;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'launchAction') await handler();
    });
  }

  static Future<bool> hasNotificationAccess() async =>
      supported && (await _ch.invokeMethod<bool>('hasNotificationAccess') ?? false);

  static Future<void> openNotificationAccess() async {
    if (supported) await _ch.invokeMethod<void>('openNotificationAccess');
  }

  static Future<List<Map<String, Object?>>> takePendingMessages() async {
    if (!supported) return [];
    final list = await _ch.invokeMethod<List<Object?>>('takePendingMessages') ?? [];
    return list
        .whereType<Map<Object?, Object?>>()
        .map((m) => m.map((k, v) => MapEntry('$k', v)))
        .toList();
  }

  static Future<bool> isInCall() async =>
      supported && (await _ch.invokeMethod<bool>('isInCall') ?? false);

  static Future<bool> isNavigating() async =>
      supported && (await _ch.invokeMethod<bool>('isNavigating') ?? false);

  /// What the app was opened for: shared text and/or the suggestions list.
  static Future<({String? sharedText, bool openSuggestions})> takeLaunchAction() async {
    if (!supported) return (sharedText: null, openSuggestions: false);
    final m = await _ch.invokeMethod<Map<Object?, Object?>>('takeLaunchAction') ?? {};
    return (
      sharedText: m['sharedText'] as String?,
      openSuggestions: m['openSuggestions'] == true,
    );
  }
}
