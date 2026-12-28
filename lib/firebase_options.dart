import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase 플랫폼별 초기화 옵션.
///
/// 앱이 쓰는 프로젝트는 `teambasket-3e077`입니다 (`AGENTS.md` 3장).
/// **아래 값은 아직 옛 ICF 프로젝트(`icf-inchangfriend`)의 것이라 교체가 필요합니다.**
/// Firebase CLI 로그인 뒤 `flutterfire configure --project teambasket-3e077`를 실행하면
/// 이 파일과 `android/app/google-services.json`이 새 프로젝트 값으로 다시 생성됩니다 (#16).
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
    apiKey: 'AIzaSyBGqADhFYbr_7KI590WHmt1MHGXexOa79E',
    appId: '1:680680923499:web:84f36425015960c9ff2c2e',
    messagingSenderId: '680680923499',
    projectId: 'icf-inchangfriend',
    authDomain: 'icf-inchangfriend.firebaseapp.com',
    databaseURL: 'https://icf-inchangfriend-default-rtdb.firebaseio.com',
    storageBucket: 'icf-inchangfriend.firebasestorage.app',
    measurementId: 'G-QFS6X2EF5X',
  );

  // Android 앱(`com.teambasket.app`)은 새 프로젝트에 등록 후 `flutterfire configure`로 갱신합니다.
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBGqADhFYbr_7KI590WHmt1MHGXexOa79E',
    appId: '1:680680923499:android:84f36425015960c9ff2c2e',
    messagingSenderId: '680680923499',
    projectId: 'icf-inchangfriend',
    databaseURL: 'https://icf-inchangfriend-default-rtdb.firebaseio.com',
    storageBucket: 'icf-inchangfriend.firebasestorage.app',
  );
}
