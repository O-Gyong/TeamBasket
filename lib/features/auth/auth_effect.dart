/// 인증 일회성 사이드 이펙트.
sealed class AuthEffect {
  const AuthEffect();
}

/// 로그인/로그아웃 실패 메시지 표시.
final class AuthShowErrorEffect extends AuthEffect {
  const AuthShowErrorEffect(this.message);

  final String message;
}
