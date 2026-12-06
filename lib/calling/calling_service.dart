import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

import 'firebase_config.dart';

class Member {
  final String uid;
  final String name;
  final String email;
  final String role; // admin, member, pending, removed

  const Member(this.uid, this.name, this.email, this.role);

  factory Member.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return Member(d.id, m['name'] as String? ?? 'Member',
        m['email'] as String? ?? '', m['role'] as String? ?? 'pending');
  }

  bool get canCall => role == 'admin' || role == 'member';
}

/// Everything needed to join a LiveKit room.
class CallJoin {
  final String callId;
  final String url;
  final String token;
  final bool video;
  const CallJoin(this.callId, this.url, this.token, this.video);
}

/// Shows the phone's incoming-call screen for a call push message.
Future<void> showIncomingCall(Map<String, dynamic> data) async {
  final callId = data['callId'] as String?;
  if (callId == null) return;
  if (data['type'] == 'call_ended') {
    await FlutterCallkitIncoming.endCall(callId);
    return;
  }
  if (data['type'] != 'call') return;
  final video = data['video'] == '1';
  await FlutterCallkitIncoming.showCallkitIncoming(CallKitParams(
    id: callId,
    nameCaller: data['fromName'] as String? ?? 'Someone',
    appName: 'Task Reminder',
    handle: video ? 'Video call' : 'Audio call',
    type: video ? 1 : 0,
    duration: 45000,
    extra: {'callId': callId, 'video': video},
    missedCallNotification: const NotificationParams(
      showNotification: true,
      subtitle: 'Missed call',
    ),
    android: const AndroidParams(
      isCustomNotification: true,
      isShowLogo: false,
      backgroundColor: '#0d47a1',
      actionColor: '#4CAF50',
      textColor: '#ffffff',
      isShowFullLockedScreen: true,
      incomingCallNotificationChannelName: 'Incoming calls',
      missedCallNotificationChannelName: 'Missed calls',
      textAccept: 'Answer',
      textDecline: 'Decline',
    ),
    ios: const IOSParams(supportsVideo: true, handleType: 'generic'),
  ));
}

/// Runs in the background when a push arrives while the app is closed.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  final options = firebaseOptions;
  if (options == null) return;
  await Firebase.initializeApp(options: options);
  await showIncomingCall(message.data);
}

/// Sign-in, member approval and call setup, backed by Firebase.
class CallingService extends ChangeNotifier {
  bool get available => firebaseOptions != null;
  bool ready = false;

  User? user;
  Member? me;
  List<Member> members = [];

  /// Call ids the person answered; the app opens the call screen for each.
  final answeredCalls = StreamController<String>.broadcast();

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _meSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _membersSub;

  FirebaseFunctions get _fn =>
      FirebaseFunctions.instanceFor(region: 'asia-south1');

  Future<void> init() async {
    if (!available || ready) return;
    await Firebase.initializeApp(options: firebaseOptions);
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
    FirebaseMessaging.onMessage.listen((m) => showIncomingCall(m.data));
    FlutterCallkitIncoming.onEvent.listen(_onCallEvent);
    FirebaseAuth.instance.authStateChanges().listen(_onAuth);
    ready = true;
    notifyListeners();
    // A call answered from the lock screen before the app was running.
    for (final c in await FlutterCallkitIncoming.activeCalls()) {
      if (c.isAccepted) answeredCalls.add(c.id);
    }
  }

  void _onCallEvent(CallEvent? e) {
    switch (e) {
      case CallEventActionCallAccept(:final callKitParams):
        answeredCalls.add(callKitParams.id);
      case CallEventActionCallDecline(:final callKitParams):
        endCall(callKitParams.id);
      default:
        break;
    }
  }

  Future<void> _onAuth(User? u) async {
    user = u;
    await _meSub?.cancel();
    await _membersSub?.cancel();
    me = null;
    members = [];
    notifyListeners();
    if (u == null) return;
    _meSub = FirebaseFirestore.instance
        .doc('users/${u.uid}')
        .snapshots()
        .listen((d) {
      final wasApproved = me?.canCall ?? false;
      me = d.exists ? Member.fromDoc(d) : null;
      if (me?.canCall == true && !wasApproved) _listenMembers();
      notifyListeners();
    });
    await _registerPushToken();
  }

  void _listenMembers() {
    _membersSub?.cancel();
    _membersSub = FirebaseFirestore.instance
        .collection('users')
        .snapshots()
        .listen((q) {
      members = q.docs.map(Member.fromDoc).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      notifyListeners();
    }, onError: (_) {});
  }

  Future<void> _registerPushToken() async {
    final u = user;
    if (u == null) return;
    await FirebaseMessaging.instance.requestPermission();
    await FlutterCallkitIncoming.requestNotificationPermission({
      'title': 'Notification permission',
      'rationaleMessagePermission': 'Needed to show incoming calls.',
    });
    // The server sends to FCM registration tokens.
    // ignore: deprecated_member_use
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return;
    try {
      await FirebaseFirestore.instance.doc('users/${u.uid}').update({'fcmToken': token});
    } catch (_) {
      // The profile may not exist yet; register() runs right after sign-up.
    }
    // ignore: deprecated_member_use
    FirebaseMessaging.instance.onTokenRefresh.listen((t) => FirebaseFirestore
        .instance
        .doc('users/${u.uid}')
        .update({'fcmToken': t}).catchError((_) {}));
  }

  Future<void> signUp(String name, String email, String password) async {
    final cred = await FirebaseAuth.instance
        .createUserWithEmailAndPassword(email: email, password: password);
    await cred.user?.updateDisplayName(name);
    await _fn.httpsCallable('register').call({'name': name});
    await _registerPushToken();
  }

  Future<void> signIn(String email, String password) async {
    await FirebaseAuth.instance
        .signInWithEmailAndPassword(email: email, password: password);
    // Make sure a profile exists (e.g. if sign-up was interrupted).
    await _fn.httpsCallable('register').call({'name': user?.displayName ?? ''});
    await _registerPushToken();
  }

  Future<void> resetPassword(String email) =>
      FirebaseAuth.instance.sendPasswordResetEmail(email: email);

  Future<void> signOut() async {
    final u = user;
    if (u != null) {
      await FirebaseFirestore.instance
          .doc('users/${u.uid}')
          .update({'fcmToken': FieldValue.delete()}).catchError((_) {});
    }
    await FirebaseAuth.instance.signOut();
  }

  Future<void> setRole(String uid, String role) =>
      _fn.httpsCallable('setRole').call({'targetUid': uid, 'role': role});

  Future<CallJoin> startCall(List<String> to, {required bool video}) async {
    final r = await _fn.httpsCallable('startCall').call({'to': to, 'video': video});
    final m = Map<String, dynamic>.from(r.data as Map);
    return CallJoin(m['callId'] as String, m['url'] as String, m['token'] as String, video);
  }

  Future<CallJoin> joinCall(String callId) async {
    final r = await _fn.httpsCallable('joinCall').call({'callId': callId});
    final m = Map<String, dynamic>.from(r.data as Map);
    return CallJoin(m['callId'] as String, m['url'] as String, m['token'] as String,
        m['video'] == true);
  }

  Future<void> endCall(String callId) async {
    await FlutterCallkitIncoming.endCall(callId);
    try {
      await _fn.httpsCallable('endCall').call({'callId': callId});
    } catch (_) {}
  }

  /// Fires when the call document says the call is over.
  Stream<bool> callEnded(String callId) => FirebaseFirestore.instance
      .doc('calls/$callId')
      .snapshots()
      .map((d) => !d.exists || d.get('status') == 'ended');
}
