// Firebase config for the many-hands-klwillet project (from `firebase apps:sdkconfig`).
// These values are public by design; firestore.rules protects the data.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => kIsWeb
      ? web
      : defaultTargetPlatform == TargetPlatform.iOS
      ? ios
      : android;

  // The same web app the website uses (src/firebase.config.js).
  static const web = FirebaseOptions(
    apiKey: 'AIzaSyA87YZQs8mknhqR4CP3rwveSqwTz3rzRVY',
    appId: '1:1052005674085:web:8abcae86d1157d04db6a8c',
    messagingSenderId: '1052005674085',
    projectId: 'many-hands-klwillet',
    authDomain: 'many-hands-klwillet.firebaseapp.com',
    storageBucket: 'many-hands-klwillet.firebasestorage.app',
  );

  static const android = FirebaseOptions(
    apiKey: 'AIzaSyCFel4sePVLhkb9qZhNVdy6UAXt2ODceqQ',
    appId: '1:1052005674085:android:d128577daa79760adb6a8c',
    messagingSenderId: '1052005674085',
    projectId: 'many-hands-klwillet',
    storageBucket: 'many-hands-klwillet.firebasestorage.app',
  );

  static const ios = FirebaseOptions(
    apiKey: 'AIzaSyClIpaBtf6U-opNTliGrCZOLCPt3XeZXjU',
    appId: '1:1052005674085:ios:f1c2284475ffc05bdb6a8c',
    messagingSenderId: '1052005674085',
    projectId: 'many-hands-klwillet',
    storageBucket: 'many-hands-klwillet.firebasestorage.app',
    iosBundleId: 'com.klwillet.manyHands',
  );
}
