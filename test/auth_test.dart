import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:team_basket/core/theme/theme_controller.dart';
import 'package:team_basket/data/data.dart';
import 'package:team_basket/domain/domain.dart';
import 'package:team_basket/features/auth/auth.dart';
import 'package:team_basket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 메모리 기반 가짜 AuthRepository (Firebase 없이 로그인 흐름 검증).
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AuthUser? initialUser}) : _user = initialUser;

  AuthUser? _user;
  final _controller = StreamController<AuthUser?>.broadcast();
  final signInCalls = <SocialProvider>[];
  int signOutCalls = 0;

  /// 다음 signIn 호출에서 던질 예외 (null이면 성공).
  AuthException? nextError;

  @override
  AuthUser? get currentUser => _user;

  @override
  Stream<AuthUser?> authStateChanges() async* {
    yield _user;
    yield* _controller.stream;
  }

  @override
  Future<void> signIn(SocialProvider provider) async {
    signInCalls.add(provider);
    final error = nextError;
    if (error != null) {
      nextError = null;
      throw error;
    }
    _setUser(
      AuthUser(
        uid: '${provider.id}:1',
        displayName: '테스트 ${provider.label}',
        provider: provider,
      ),
    );
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _setUser(null);
  }

  void _setUser(AuthUser? user) {
    _user = user;
    _controller.add(user);
  }
}

const _config = AuthConfig(
  kakaoRestApiKey: 'kakao-rest-key',
  naverClientId: 'naver-client-id',
  nativeRedirectUri: 'https://fn.example.com/oauthRedirect',
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SocialOAuthDataSource', () {
    test('builds Kakao / Naver authorize URLs with code flow and state', () {
      final ds = SocialOAuthDataSource(config: _config, isWeb: false);

      final kakao = ds.buildAuthorizeUri(
        SocialProvider.kakao,
        redirectUri: ds.redirectUri,
        state: 'st',
      );
      expect(kakao.host, 'kauth.kakao.com');
      expect(kakao.path, '/oauth/authorize');
      expect(kakao.queryParameters, {
        'response_type': 'code',
        'client_id': 'kakao-rest-key',
        'redirect_uri': 'https://fn.example.com/oauthRedirect',
        'state': 'st',
      });

      final naver = ds.buildAuthorizeUri(
        SocialProvider.naver,
        redirectUri: ds.redirectUri,
        state: 'st',
      );
      expect(naver.host, 'nid.naver.com');
      expect(naver.path, '/oauth2.0/authorize');
      expect(naver.queryParameters['client_id'], 'naver-client-id');

      expect(
        () => ds.buildAuthorizeUri(
          SocialProvider.google,
          redirectUri: 'x',
          state: 'st',
        ),
        throwsArgumentError,
      );
    });

    test('web redirect URI points to auth.html next to the served app', () {
      final ds = SocialOAuthDataSource(
        config: _config,
        isWeb: true,
        webBase: Uri.parse('https://icf.example.com/app/?v=2#/schedule'),
      );
      expect(ds.redirectUri, 'https://icf.example.com/app/auth.html');

      final local = SocialOAuthDataSource(
        config: _config,
        isWeb: true,
        webBase: Uri.parse('http://localhost:5000/'),
      );
      expect(local.redirectUri, 'http://localhost:5000/auth.html');
    });

    test('parseCallback validates state and maps provider errors', () {
      final ds = SocialOAuthDataSource(config: _config, isWeb: false);

      expect(
        ds.parseCallback(
          'teambasket://oauth?code=abc&state=s1',
          expectedState: 's1',
        ),
        'abc',
      );
      expect(
        () => ds.parseCallback(
          'teambasket://oauth?code=abc&state=forged',
          expectedState: 's1',
        ),
        throwsA(isA<AuthFailureException>()),
      );
      expect(
        () => ds.parseCallback(
          'teambasket://oauth?error=access_denied&state=s1',
          expectedState: 's1',
        ),
        throwsA(isA<AuthCancelledException>()),
      );
      expect(
        () => ds.parseCallback(
          'teambasket://oauth?error=invalid_request&error_description=bad',
          expectedState: 's1',
        ),
        throwsA(
          isA<AuthFailureException>().having(
            (e) => e.message,
            'message',
            contains('invalid_request'),
          ),
        ),
      );
      expect(
        () => ds.parseCallback('teambasket://oauth?state=s1', expectedState: 's1'),
        throwsA(isA<AuthFailureException>()),
      );
    });

    test('authorize launches the browser and returns the code', () async {
      String? launchedUrl;
      String? launchedScheme;
      final ds = SocialOAuthDataSource(
        config: _config,
        isWeb: false,
        random: Random(1),
        launcher: ({required url, required callbackUrlScheme}) async {
          launchedUrl = url;
          launchedScheme = callbackUrlScheme;
          final state = Uri.parse(url).queryParameters['state'];
          return 'teambasket://oauth?code=the-code&state=$state';
        },
      );

      final result = await ds.authorize(SocialProvider.naver);

      expect(result.code, 'the-code');
      expect(result.state, hasLength(32));
      expect(result.redirectUri, 'https://fn.example.com/oauthRedirect');
      expect(launchedScheme, 'teambasket');
      expect(Uri.parse(launchedUrl!).queryParameters['state'], result.state);
    });

    test('authorize maps a closed browser to AuthCancelledException', () {
      final ds = SocialOAuthDataSource(
        config: _config,
        isWeb: false,
        launcher: ({required url, required callbackUrlScheme}) =>
            throw PlatformException(code: 'CANCELED'),
      );
      expect(
        ds.authorize(SocialProvider.kakao),
        throwsA(isA<AuthCancelledException>()),
      );
    });

    test('authorize maps a web popup timeout to a friendly failure', () {
      final ds = SocialOAuthDataSource(
        config: _config,
        isWeb: false,
        launcher: ({required url, required callbackUrlScheme}) =>
            throw PlatformException(
              code: 'error',
              message: 'Timeout waiting for callback value',
            ),
      );
      expect(
        ds.authorize(SocialProvider.naver),
        throwsA(
          isA<AuthFailureException>().having(
            (e) => e.message,
            'message',
            contains('응답이 없어'),
          ),
        ),
      );
    });

    test('authorize fails fast when client config is missing', () {
      final ds = SocialOAuthDataSource(
        config: const AuthConfig(),
        isWeb: false,
        launcher: ({required url, required callbackUrlScheme}) =>
            fail('launcher should not be called'),
      );
      expect(
        ds.authorize(SocialProvider.kakao),
        throwsA(
          isA<AuthFailureException>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('KAKAO_REST_API_KEY'),
              contains('OAUTH_NATIVE_REDIRECT_URI'),
            ),
          ),
        ),
      );
    });
  });

  group('FirebaseAuthRepository.providerOf', () {
    test('detects custom-token uid prefixes and Google provider data', () {
      expect(
        FirebaseAuthRepository.providerOf(
          uid: 'kakao:123',
          providerIds: const [],
        ),
        SocialProvider.kakao,
      );
      expect(
        FirebaseAuthRepository.providerOf(
          uid: 'naver:abc',
          providerIds: const [],
        ),
        SocialProvider.naver,
      );
      expect(
        FirebaseAuthRepository.providerOf(
          uid: 'xYz123',
          providerIds: const ['google.com'],
        ),
        SocialProvider.google,
      );
      expect(
        FirebaseAuthRepository.providerOf(uid: 'xYz', providerIds: const []),
        isNull,
      );
    });
  });

  group('AuthBloc', () {
    test('moves unknown → signedOut → signedIn → signedOut', () async {
      final repo = FakeAuthRepository();
      final bloc = AuthBloc(repository: repo);
      addTearDown(bloc.close);

      expect(bloc.state.status, AuthStatus.unknown);
      bloc.dispatch(const AuthStarted());
      await pumpEventQueue();
      expect(bloc.state.status, AuthStatus.signedOut);

      bloc.dispatch(const AuthSignInRequested(SocialProvider.kakao));
      await pumpEventQueue();
      expect(bloc.state.status, AuthStatus.signedIn);
      expect(bloc.state.user?.provider, SocialProvider.kakao);
      expect(bloc.state.pendingProvider, isNull);
      expect(repo.signInCalls, [SocialProvider.kakao]);

      bloc.dispatch(const AuthSignOutRequested());
      await pumpEventQueue();
      expect(bloc.state.status, AuthStatus.signedOut);
      expect(bloc.state.user, isNull);
      expect(bloc.state.isSigningOut, isFalse);
    });

    test('restores an existing session immediately', () async {
      final bloc = AuthBloc(
        repository: FakeAuthRepository(
          initialUser: const AuthUser(uid: 'naver:1'),
        ),
      );
      addTearDown(bloc.close);

      bloc.dispatch(const AuthStarted());
      await pumpEventQueue();
      expect(bloc.state.status, AuthStatus.signedIn);
    });

    test(
      'emits an error effect on failure and stays silent on cancel',
      () async {
        final repo = FakeAuthRepository();
        final bloc = AuthBloc(repository: repo);
        addTearDown(bloc.close);
        final effects = <AuthEffect>[];
        final sub = bloc.effects.listen(effects.add);
        addTearDown(sub.cancel);

        bloc.dispatch(const AuthStarted());
        repo.nextError = const AuthCancelledException();
        bloc.dispatch(const AuthSignInRequested(SocialProvider.naver));
        await pumpEventQueue();
        expect(effects, isEmpty);
        expect(bloc.state.status, AuthStatus.signedOut);
        expect(bloc.state.pendingProvider, isNull);

        repo.nextError = const AuthFailureException('서버 오류');
        bloc.dispatch(const AuthSignInRequested(SocialProvider.naver));
        await pumpEventQueue();
        expect(effects, hasLength(1));
        expect((effects.single as AuthShowErrorEffect).message, '서버 오류');
        expect(bloc.state.status, AuthStatus.signedOut);
      },
    );
  });

  group('IcfApp auth gate', () {
    testWidgets(
      'shows login, signs in with Kakao, and signs out from sidebar',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final repo = FakeAuthRepository();
        await tester.pumpWidget(
          IcfApp(
            themeController: ThemeController(),
            authRepository: repo,
            today: DateTime(2026, 12, 3),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('login-page')), findsOneWidget);
        expect(find.byKey(const Key('desktop-sidebar')), findsNothing);
        expect(find.byKey(const Key('btn-login-google')), findsOneWidget);
        expect(find.byKey(const Key('btn-login-naver')), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn-login-kakao')));
        await tester.pumpAndSettle();

        expect(repo.signInCalls, [SocialProvider.kakao]);
        expect(find.byKey(const Key('login-page')), findsNothing);
        expect(find.byKey(const Key('desktop-sidebar')), findsOneWidget);
        expect(find.byKey(const Key('sidebar-account')), findsOneWidget);
        expect(find.text('테스트 카카오'), findsOneWidget);
        expect(find.text('카카오 계정으로 로그인됨'), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn-sign-out')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn-sign-out-confirm')));
        await tester.pumpAndSettle();

        expect(repo.signOutCalls, 1);
        expect(find.byKey(const Key('login-page')), findsOneWidget);
      },
    );

    testWidgets('shows a snackbar when sign-in fails', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = FakeAuthRepository()
        ..nextError = const AuthFailureException('네이버 로그인 서버 오류');
      await tester.pumpWidget(
        IcfApp(themeController: ThemeController(), authRepository: repo),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn-login-naver')));
      await tester.pumpAndSettle();

      expect(find.text('네이버 로그인 서버 오류'), findsOneWidget);
      expect(find.byKey(const Key('login-page')), findsOneWidget);
    });

    testWidgets('mobile More hub shows the account card with sign-out', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final repo = FakeAuthRepository(
        initialUser: const AuthUser(
          uid: 'naver:7',
          displayName: '농구왕',
          provider: SocialProvider.naver,
        ),
      );
      await tester.pumpWidget(
        IcfApp(themeController: ThemeController(), authRepository: repo),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('더보기'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('more-account-card')), findsOneWidget);
      expect(find.text('농구왕'), findsOneWidget);
      expect(find.text('네이버 계정으로 로그인됨'), findsOneWidget);

      await tester.tap(find.byKey(const Key('more-sign-out')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn-sign-out-confirm')));
      await tester.pumpAndSettle();

      expect(repo.signOutCalls, 1);
      expect(find.byKey(const Key('login-page')), findsOneWidget);

      // 다시 로그인하면 '더보기'가 아니라 홈(대시보드) 탭에서 시작해야 합니다.
      await tester.tap(find.byKey(const Key('btn-login-google')));
      await tester.pumpAndSettle();
      final nav = tester.widget<NavigationBar>(
        find.byKey(const Key('mobile-bottom-nav')),
      );
      expect(nav.selectedIndex, 0);
      expect(find.byKey(const Key('more-account-card')), findsNothing);
    });

    testWidgets('without an AuthRepository the app opens directly', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(IcfApp(themeController: ThemeController()));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('login-page')), findsNothing);
      expect(find.byKey(const Key('mobile-bottom-nav')), findsOneWidget);
    });
  });
}
