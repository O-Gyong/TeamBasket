import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:team_basket/data/config/auth_config.dart';
import 'package:team_basket/data/datasources/social_oauth_datasource.dart';
import 'package:team_basket/domain/entities/auth_user.dart';
import 'package:team_basket/domain/repositories/auth_repository.dart';

/// Firebase Auth 기반 [AuthRepository] 구현체.
///
/// - 구글: Firebase Auth 기본 제공 (Web 팝업 / Android `google_sign_in`)
/// - 카카오·네이버: [SocialOAuthDataSource]로 인가 코드를 받은 뒤
///   Cloud Functions `socialSignIn`이 발급한 Custom Token으로 로그인
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    required AuthConfig config,
    FirebaseAuth? auth,
    FirebaseFunctions? functions,
    SocialOAuthDataSource? oauth,
    bool? isWeb,
  }) : _config = config,
       _auth = auth ?? FirebaseAuth.instance,
       _functions =
           functions ??
           FirebaseFunctions.instanceFor(region: config.functionsRegion),
       _oauth = oauth ?? SocialOAuthDataSource(config: config),
       _isWeb = isWeb ?? kIsWeb;

  static const _socialSignInFunction = 'socialSignIn';

  final AuthConfig _config;
  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;
  final SocialOAuthDataSource _oauth;
  final bool _isWeb;

  Future<void>? _googleInit;

  @override
  AuthUser? get currentUser => _toAuthUser(_auth.currentUser);

  @override
  Stream<AuthUser?> authStateChanges() =>
      _auth.authStateChanges().map(_toAuthUser);

  @override
  Future<void> signIn(SocialProvider provider) async {
    try {
      switch (provider) {
        case SocialProvider.google:
          await _signInWithGoogle();
        case SocialProvider.kakao:
        case SocialProvider.naver:
          await _signInWithCustomToken(provider);
      }
    } on AuthException {
      rethrow;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthCancelledException();
      }
      throw AuthFailureException(
        '구글 로그인에 실패했습니다: ${e.description ?? e.code.name}',
      );
    } on FirebaseFunctionsException catch (e) {
      throw AuthFailureException(
        '${provider.label} 로그인 서버 오류: ${e.message ?? e.code}',
      );
    } on FirebaseAuthException catch (e) {
      if (const {
        'popup-closed-by-user',
        'cancelled-popup-request',
        'web-context-cancelled',
      }.contains(e.code)) {
        throw const AuthCancelledException();
      }
      throw AuthFailureException(
        '${provider.label} 로그인에 실패했습니다: ${e.message ?? e.code}',
      );
    } catch (e) {
      throw AuthFailureException('${provider.label} 로그인 중 오류가 발생했습니다: $e');
    }
  }

  Future<void> _signInWithGoogle() async {
    if (_isWeb) {
      await _auth.signInWithPopup(GoogleAuthProvider());
      return;
    }

    final missing = _config.missingKeysFor(SocialProvider.google, isWeb: false);
    if (missing.isNotEmpty) {
      throw AuthFailureException('구글 로그인 설정이 비어 있습니다: ${missing.join(', ')}');
    }

    await _ensureGoogleInitialized();

    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const AuthFailureException('구글 로그인 토큰을 받지 못했습니다.');
    }
    await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  Future<void> _signInWithCustomToken(SocialProvider provider) async {
    final authorization = await _oauth.authorize(provider);

    final result = await _functions
        .httpsCallable(_socialSignInFunction)
        .call<Map<String, dynamic>>({
          'provider': provider.id,
          'code': authorization.code,
          'state': authorization.state,
          'redirectUri': authorization.redirectUri,
        });

    final token = result.data['token'];
    if (token is! String || token.isEmpty) {
      throw AuthFailureException('${provider.label} 로그인 토큰을 받지 못했습니다.');
    }
    await _auth.signInWithCustomToken(token);
  }

  /// `google_sign_in` 초기화를 1회만 수행합니다. 실패하면 캐시를 비워 다음 시도에서 재시도합니다.
  Future<void> _ensureGoogleInitialized() {
    final pending = _googleInit ??= GoogleSignIn.instance
        .initialize(serverClientId: _config.googleServerClientId)
        .onError<Object>((error, stackTrace) {
          _googleInit = null;
          throw error;
        });
    return pending;
  }

  @override
  Future<void> signOut() async {
    // 앱 재시작 후에는 세션만 복원되어 google_sign_in이 초기화되지 않은 상태일 수 있으므로,
    // 구글 계정이면 초기화한 뒤 로그아웃해 다음 로그인 때 계정 선택 화면이 다시 뜨게 합니다.
    final isGoogleUser = currentUser?.provider == SocialProvider.google;
    if (!_isWeb && isGoogleUser && _config.googleServerClientId.isNotEmpty) {
      try {
        await _ensureGoogleInitialized();
        await GoogleSignIn.instance.signOut();
      } catch (e) {
        debugPrint('구글 로그아웃 실패(무시): $e');
      }
    }
    await _auth.signOut();
  }

  static AuthUser? _toAuthUser(User? user) {
    if (user == null) return null;
    return AuthUser(
      uid: user.uid,
      displayName: user.displayName,
      photoUrl: user.photoURL,
      provider: providerOf(
        uid: user.uid,
        providerIds: user.providerData.map((p) => p.providerId),
      ),
    );
  }

  /// uid 접두어(`kakao:` / `naver:`) 또는 Firebase providerId로 로그인 제공자를 판별합니다.
  @visibleForTesting
  static SocialProvider? providerOf({
    required String uid,
    required Iterable<String> providerIds,
  }) {
    if (uid.startsWith('${SocialProvider.kakao.id}:')) {
      return SocialProvider.kakao;
    }
    if (uid.startsWith('${SocialProvider.naver.id}:')) {
      return SocialProvider.naver;
    }
    if (providerIds.contains(GoogleAuthProvider.PROVIDER_ID)) {
      return SocialProvider.google;
    }
    return null;
  }
}
