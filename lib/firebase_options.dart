import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase(`icf-inchangfriend`) 플랫폼별 초기화 옵션.
///
/// - Web: 기존 운영 웹(`c:\AI Project\ICF\js\firebase-service.js`)과 동일한 설정을 사용하여
///   동일한 Firestore(`icf-data/*`)와 Storage(`image/*`)를 실시간으로 공유합니다.
/// - Android: Firebase Console에서 Android 앱(`com.teambasket.app`) 등록 또는
///   `flutterfire configure` 실행 시 발급되는 Android `appId`로 교체해 사용할 수 있습니다.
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

  // Android 앱(`com.teambasket.app`) 등록 후 `flutterfire configure`로 갱신 가능.
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBGqADhFYbr_7KI590WHmt1MHGXexOa79E',
    appId: '1:680680923499:android:84f36425015960c9ff2c2e',
    messagingSenderId: '680680923499',
    projectId: 'icf-inchangfriend',
    databaseURL: 'https://icf-inchangfriend-default-rtdb.firebaseio.com',
    storageBucket: 'icf-inchangfriend.firebasestorage.app',
  );
}
