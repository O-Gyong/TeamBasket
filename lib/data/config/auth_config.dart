import 'package:team_basket/domain/entities/auth_user.dart';

/// 소셜 로그인 클라이언트 설정.
///
/// 모두 공개되어도 되는 값(클라이언트 ID, 리다이렉트 URI)만 담습니다.
/// client secret은 앱에 넣지 않고 Cloud Functions Secret Manager에만 둡니다.
///
/// 빌드 시 주입: `flutter run --dart-define-from-file=config/auth.json`
/// (예시: `config/auth.example.json`)
class AuthConfig {
  const AuthConfig({
    this.kakaoRestApiKey = '',
    this.naverClientId = '',
    this.googleServerClientId = '',
    this.nativeRedirectUri = '',
    this.callbackScheme = defaultCallbackScheme,
    this.functionsRegion = defaultFunctionsRegion,
  });

  factory AuthConfig.fromEnvironment() {
    return const AuthConfig(
      kakaoRestApiKey: String.fromEnvironment('KAKAO_REST_API_KEY'),
      naverClientId: String.fromEnvironment('NAVER_CLIENT_ID'),
      googleServerClientId: String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'),
      nativeRedirectUri: String.fromEnvironment('OAUTH_NATIVE_REDIRECT_URI'),
      callbackScheme: String.fromEnvironment(
        'OAUTH_CALLBACK_SCHEME',
        defaultValue: defaultCallbackScheme,
      ),
      functionsRegion: String.fromEnvironment(
        'FUNCTIONS_REGION',
        defaultValue: defaultFunctionsRegion,
      ),
    );
  }

  static const defaultCallbackScheme = 'teambasket';
  static const defaultFunctionsRegion = 'asia-northeast3';

  /// 개발용: `--dart-define=SKIP_AUTH=true`면 로그인 게이트를 건너뛰고 바로 홈으로 진입합니다.
  ///
  /// 소셜 로그인 키를 아직 설정하지 않았을 때 화면 확인용으로만 쓰며,
  /// 릴리즈 빌드에서는 무시됩니다(`main.dart` 참고).
  static const bool skipAuth = bool.fromEnvironment('SKIP_AUTH');

  /// 카카오 REST API 키 (OAuth `client_id`).
  final String kakaoRestApiKey;

  /// 네이버 애플리케이션 Client ID.
  final String naverClientId;

  /// Android 구글 로그인용 Web OAuth 클라이언트 ID (Firebase 콘솔에서 자동 생성).
  final String googleServerClientId;

  /// Android에서 카카오/네이버가 돌려보낼 HTTPS 주소
  /// (Cloud Functions `oauthRedirect` → `teambasket://oauth?...` 로 중계).
  final String nativeRedirectUri;

  /// Android 앱으로 복귀할 커스텀 스킴 (`AndroidManifest.xml`과 일치해야 함).
  final String callbackScheme;

  /// Cloud Functions 배포 리전.
  final String functionsRegion;

  /// 해당 제공자 로그인에 필요한 클라이언트 설정이 비어 있으면 그 이름 목록을 반환합니다.
  List<String> missingKeysFor(SocialProvider provider, {required bool isWeb}) {
    final missing = <String>[];
    switch (provider) {
      case SocialProvider.google:
        if (!isWeb && googleServerClientId.isEmpty) {
          missing.add('GOOGLE_SERVER_CLIENT_ID');
        }
      case SocialProvider.kakao:
        if (kakaoRestApiKey.isEmpty) missing.add('KAKAO_REST_API_KEY');
        if (!isWeb && nativeRedirectUri.isEmpty) {
          missing.add('OAUTH_NATIVE_REDIRECT_URI');
        }
      case SocialProvider.naver:
        if (naverClientId.isEmpty) missing.add('NAVER_CLIENT_ID');
        if (!isWeb && nativeRedirectUri.isEmpty) {
          missing.add('OAUTH_NATIVE_REDIRECT_URI');
        }
    }
    return missing;
  }
}
