import 'package:equatable/equatable.dart';

/// 지원하는 소셜 로그인 제공자.
///
/// - [google]: Firebase Auth 기본 제공 (Google 로그인)
/// - [kakao], [naver]: OAuth 인가 코드 → Cloud Functions → Firebase Custom Token
enum SocialProvider {
  google('google', '구글'),
  kakao('kakao', '카카오'),
  naver('naver', '네이버');

  const SocialProvider(this.id, this.label);

  /// Cloud Functions / uid 접두어에 사용하는 식별자.
  final String id;

  /// 화면 표시용 이름.
  final String label;
}

/// 로그인한 사용자 도메인 엔티티 (Firebase `User`와 분리된 순수 Dart 모델).
class AuthUser extends Equatable {
  const AuthUser({
    required this.uid,
    this.displayName,
    this.photoUrl,
    this.provider,
  });

  final String uid;
  final String? displayName;
  final String? photoUrl;
  final SocialProvider? provider;

  /// 표시 이름이 없을 때를 대비한 안전한 이름.
  String get nameOrDefault {
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return provider == null ? '팀원' : '${provider!.label} 사용자';
  }

  @override
  List<Object?> get props => [uid, displayName, photoUrl, provider];
}

/// 로그인 과정에서 발생하는 도메인 예외.
sealed class AuthException implements Exception {
  const AuthException();
}

/// 사용자가 로그인 창을 닫거나 취소한 경우.
final class AuthCancelledException extends AuthException {
  const AuthCancelledException();

  @override
  String toString() => 'AuthCancelledException';
}

/// 설정 누락, 네트워크 오류, 서버 검증 실패 등.
final class AuthFailureException extends AuthException {
  const AuthFailureException(this.message);

  final String message;

  @override
  String toString() => 'AuthFailureException($message)';
}
