import 'package:team_basket/domain/domain.dart';

/// 인증 사용자 액션 및 시스템 이벤트.
sealed class AuthIntent {
  const AuthIntent();
}

/// 앱 시작 시 로그인 상태 스트림 구독 시작.
final class AuthStarted extends AuthIntent {
  const AuthStarted();
}

/// Repository 로그인 상태 변경 수신.
final class AuthUserChanged extends AuthIntent {
  const AuthUserChanged(this.user);

  final AuthUser? user;
}

/// 소셜 로그인 버튼 선택.
final class AuthSignInRequested extends AuthIntent {
  const AuthSignInRequested(this.provider);

  final SocialProvider provider;
}

/// 로그아웃 요청.
final class AuthSignOutRequested extends AuthIntent {
  const AuthSignOutRequested();
}
