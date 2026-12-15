import 'package:equatable/equatable.dart';

/// 현재 이용약관 버전. 바뀌면 기존 사용자도 다시 동의해야 합니다.
///
/// 약관 본문은 #23에서 확정합니다.
abstract final class TermsPolicy {
  static const String currentVersion = '2026-12';
}

/// 사용자 문서 `users/{uid}` (본인만 읽고 씀).
class UserProfile extends Equatable {
  const UserProfile({
    required this.uid,
    this.displayName,
    this.photoUrl,
    this.termsAcceptedAt,
    this.termsVersion,
    this.currentTeamId,
  });

  final String uid;
  final String? displayName;
  final String? photoUrl;
  final DateTime? termsAcceptedAt;
  final String? termsVersion;

  /// 마지막으로 사용한 팀. 앱 시작 시 이 팀을 우선 엽니다.
  final String? currentTeamId;

  /// 현재 버전 약관에 동의했는지.
  bool get hasAcceptedCurrentTerms =>
      termsAcceptedAt != null && termsVersion == TermsPolicy.currentVersion;

  UserProfile copyWith({
    DateTime? termsAcceptedAt,
    String? termsVersion,
    String? currentTeamId,
  }) {
    return UserProfile(
      uid: uid,
      displayName: displayName,
      photoUrl: photoUrl,
      termsAcceptedAt: termsAcceptedAt ?? this.termsAcceptedAt,
      termsVersion: termsVersion ?? this.termsVersion,
      currentTeamId: currentTeamId ?? this.currentTeamId,
    );
  }

  @override
  List<Object?> get props => [
    uid,
    displayName,
    photoUrl,
    termsAcceptedAt,
    termsVersion,
    currentTeamId,
  ];
}
