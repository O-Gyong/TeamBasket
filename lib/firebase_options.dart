import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase 플랫폼별 초기화 옵션.
///
/// 앱이 쓰는 프로젝트는 `teambasket-3e077`입니다 (`AGENTS.md` 3장).
/// 값은 Firebase CLI `apps:sdkconfig`로 받은 웹·Android 앱 등록 정보입니다 (#16).
/// Realtime Database는 쓰지 않으므로 `databaseURL`은 넣지 않습니다.
class DefaultFirebaseOptions {
  const DefaultFirebaseOptions._();

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyBHqwUi0i8CJCMuZ3PgcU_GeXFZHeowxxU',
    appId: '1:644959323009:web:ed5794c5f19e3aaef59e80',
    messagingSenderId: '644959323009',
    projectId: 'teambasket-3e077',
    authDomain: 'teambasket-3e077.firebaseapp.com',
    storageBucket: 'teambasket-3e077.firebasestorage.app',
    measurementId: 'G-RKDL9NKBE6',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBX5Eu_9F8le8iECJM1xiFNilBS9wpbfUQ',
    appId: '1:644959323009:android:c3ef77dcb432ba85f59e80',
    messagingSenderId: '644959323009',
    projectId: 'teambasket-3e077',
    storageBucket: 'teambasket-3e077.firebasestorage.app',
  );
}
