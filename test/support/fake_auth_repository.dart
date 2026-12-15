import 'dart:async';

import 'package:team_basket/domain/domain.dart';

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
