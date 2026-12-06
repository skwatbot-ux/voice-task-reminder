import 'dart:io';

import 'package:firebase_core/firebase_core.dart';

// Filled in from google-services.json / GoogleService-Info.plist. These
// values identify the Firebase project; they are not secrets (access is
// controlled by sign-in and firestore.rules).
const FirebaseOptions? _android = null;
const FirebaseOptions? _ios = null;

FirebaseOptions? get firebaseOptions => Platform.isAndroid
    ? _android
    : Platform.isIOS
        ? _ios
        : null;
