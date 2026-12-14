import 'package:team_basket/domain/entities/auth_user.dart';

/// 소셜 로그인 / 로그아웃 도메인 Repository 인터페이스.
///
/// 구현체는 실패 시 [AuthCancelledException] 또는 [AuthFailureException]을 던집니다.
abstract interface class AuthRepository {
  AuthUser? get currentUser;

  /// 로그인 상태 변경 스트림 (로그아웃 시 `null`).
  Stream<AuthUser?> authStateChanges();

  Future<void> signIn(SocialProvider provider);

  Future<void> signOut();
}
