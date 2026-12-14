import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:team_basket/data/config/auth_config.dart';
import 'package:team_basket/domain/entities/auth_user.dart';

/// 브라우저 인증 창을 띄우고 최종 콜백 URL을 돌려주는 함수 (테스트 주입용).
typedef WebAuthLauncher = Future<String> Function({
  required String url,
  required String callbackUrlScheme,
});

/// 카카오/네이버 OAuth 인가 코드 결과.
class OAuthAuthorization {
  const OAuthAuthorization({
    required this.code,
    required this.state,
    required this.redirectUri,
  });

  final String code;
  final String state;

  /// 토큰 교환 시 인가 요청과 동일하게 보내야 하는 redirect_uri.
  final String redirectUri;
}

/// 카카오/네이버 OAuth 2.0 인가 코드(Authorization Code) 흐름 데이터소스.
///
/// - Web: 같은 출처의 `auth.html`로 돌아와 `postMessage`로 결과 전달
/// - Android: Cloud Functions `oauthRedirect`(HTTPS)가 `teambasket://oauth?...`로 중계
///
/// 받은 인가 코드는 앱에서 토큰으로 바꾸지 않고 Cloud Functions에 넘깁니다
/// (client secret이 앱에 들어가지 않도록).
class SocialOAuthDataSource {
  SocialOAuthDataSource({
    required this._config,
    bool? isWeb,
    this._webBase,
    WebAuthLauncher? launcher,
    Random? random,
  }) : _isWeb = isWeb ?? kIsWeb,
       _launcher = launcher ?? _defaultLauncher,
       _random = random ?? Random.secure();

  final AuthConfig _config;
  final bool _isWeb;
  final Uri? _webBase;
  final WebAuthLauncher _launcher;
  final Random _random;

  /// 웹 로그인 팝업 응답 대기 상한 (초).
  static const webTimeoutSeconds = 120;

  static Future<String> _defaultLauncher({
    required String url,
    required String callbackUrlScheme,
  }) {
    return FlutterWebAuth2.authenticate(
      url: url,
      callbackUrlScheme: callbackUrlScheme,
      // Web은 팝업이 닫혀도 감지하지 못하고 timeout까지 대기하므로 기본 5분 → 2분으로 단축합니다.
      options: const FlutterWebAuth2Options(timeout: webTimeoutSeconds),
    );
  }

  /// 현재 플랫폼에서 사용할 redirect_uri.
  String get redirectUri {
    if (_isWeb) {
      // 앱이 서빙되는 경로 기준 `auth.html` (쿼리·해시는 resolve 시 제거됨).
      return (_webBase ?? Uri.base).resolve('auth.html').toString();
    }
    return _config.nativeRedirectUri;
  }

  /// 인가 요청 URL을 만듭니다.
  Uri buildAuthorizeUri(
    SocialProvider provider, {
    required String redirectUri,
    required String state,
  }) {
    return switch (provider) {
      SocialProvider.kakao => Uri.https('kauth.kakao.com', '/oauth/authorize', {
        'response_type': 'code',
        'client_id': _config.kakaoRestApiKey,
        'redirect_uri': redirectUri,
        'state': state,
      }),
      SocialProvider.naver => Uri.https(
        'nid.naver.com',
        '/oauth2.0/authorize',
        {
          'response_type': 'code',
          'client_id': _config.naverClientId,
          'redirect_uri': redirectUri,
          'state': state,
        },
      ),
      SocialProvider.google => throw ArgumentError.value(
        provider,
        'provider',
        '구글 로그인은 Firebase Auth 기본 제공 흐름을 사용합니다.',
      ),
    };
  }

  /// 콜백 URL에서 인가 코드를 꺼내고 state(CSRF 방지 값)를 검증합니다.
  String parseCallback(String callbackUrl, {required String expectedState}) {
    final params = Uri.parse(callbackUrl).queryParameters;

    final error = params['error'];
    if (error != null && error.isNotEmpty) {
      // 카카오: access_denied / 네이버: access_denied (사용자가 동의 화면에서 취소)
      if (error == 'access_denied' || error == 'user_cancel') {
        throw const AuthCancelledException();
      }
      final description = params['error_description'];
      throw AuthFailureException(
        '로그인이 거부되었습니다 ($error${description == null ? '' : ': $description'})',
      );
    }

    if (params['state'] != expectedState) {
      throw const AuthFailureException('로그인 요청 검증(state)에 실패했습니다. 다시 시도해 주세요.');
    }

    final code = params['code'];
    if (code == null || code.isEmpty) {
      throw const AuthFailureException('로그인 응답에 인가 코드가 없습니다.');
    }
    return code;
  }

  /// 로그인 창을 띄우고 인가 코드를 받아옵니다.
  Future<OAuthAuthorization> authorize(SocialProvider provider) async {
    final missing = _config.missingKeysFor(provider, isWeb: _isWeb);
    if (missing.isNotEmpty) {
      throw AuthFailureException(
        '${provider.label} 로그인 설정이 비어 있습니다: ${missing.join(', ')}',
      );
    }

    final state = _generateState();
    final redirect = redirectUri;
    final url = buildAuthorizeUri(
      provider,
      redirectUri: redirect,
      state: state,
    );

    final String callbackUrl;
    try {
      callbackUrl = await _launcher(
        url: url.toString(),
        callbackUrlScheme: _config.callbackScheme,
      );
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') throw const AuthCancelledException();
      if (_isTimeout(e)) {
        throw AuthFailureException(
          '${provider.label} 로그인 응답이 없어 취소되었습니다. 로그인 창을 닫았다면 다시 시도해 주세요.',
        );
      }
      throw AuthFailureException(
        '${provider.label} 로그인 창을 열지 못했습니다: ${e.message}',
      );
    }

    final code = parseCallback(callbackUrl, expectedState: state);
    return OAuthAuthorization(code: code, state: state, redirectUri: redirect);
  }

  static bool _isTimeout(PlatformException e) =>
      e.code == 'timeout' ||
      (e.message?.toLowerCase().contains('timeout') ?? false);

  String _generateState() {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    return List.generate(
      32,
      (_) => chars[_random.nextInt(chars.length)],
    ).join();
  }
}
