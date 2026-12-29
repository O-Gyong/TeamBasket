import 'package:team_basket/domain/domain.dart';

/// 온보딩 사용자 액션 및 시스템 이벤트.
sealed class OnboardingIntent {
  const OnboardingIntent();
}

/// 로그인 직후 사용자 문서·소속 팀 확인 시작.
final class OnboardingStarted extends OnboardingIntent {
  const OnboardingStarted();
}

/// 실패 화면에서 다시 시도.
final class OnboardingRetried extends OnboardingIntent {
  const OnboardingRetried();
}

/// 약관 동의 체크박스 변경.
final class OnboardingTermsToggled extends OnboardingIntent {
  const OnboardingTermsToggled(this.checked);

  final bool checked;
}

/// 약관 동의 후 계속.
final class OnboardingTermsAccepted extends OnboardingIntent {
  const OnboardingTermsAccepted();
}

/// '팀 만들기' 선택.
final class OnboardingCreateSelected extends OnboardingIntent {
  const OnboardingCreateSelected();
}

/// '초대 코드로 참여' 선택.
final class OnboardingJoinSelected extends OnboardingIntent {
  const OnboardingJoinSelected();
}

/// 입력 화면에서 선택 화면으로 돌아가기.
final class OnboardingBackToChoice extends OnboardingIntent {
  const OnboardingBackToChoice();
}

/// 팀 이름 입력 후 팀 만들기.
final class OnboardingTeamNameSubmitted extends OnboardingIntent {
  const OnboardingTeamNameSubmitted(this.name);

  final String name;
}

/// 팀 이름 입력값 변경 (같은 이름 안내 초기화).
final class OnboardingTeamNameEdited extends OnboardingIntent {
  const OnboardingTeamNameEdited();
}

/// 같은 이름의 팀이 있다는 안내를 보고도 그대로 만들기.
final class OnboardingDuplicateNameConfirmed extends OnboardingIntent {
  const OnboardingDuplicateNameConfirmed();
}

/// 초대 코드 입력 후 확인.
final class OnboardingInviteCodeSubmitted extends OnboardingIntent {
  const OnboardingInviteCodeSubmitted(this.code);

  final String code;
}

/// 초대 코드 입력값 변경 (확인한 팀 미리보기 초기화).
final class OnboardingInviteCodeEdited extends OnboardingIntent {
  const OnboardingInviteCodeEdited();
}

/// 확인한 팀에 가입 요청 보내기.
final class OnboardingJoinConfirmed extends OnboardingIntent {
  const OnboardingJoinConfirmed();
}

/// 대기 중인 요청 취소 또는 거절 안내 확인 (요청 삭제).
final class OnboardingJoinRequestDismissed extends OnboardingIntent {
  const OnboardingJoinRequestDismissed();
}

/// (시스템) 내 소속 팀 목록 수신.
final class OnboardingMembershipsChanged extends OnboardingIntent {
  const OnboardingMembershipsChanged(this.memberships);

  final List<TeamMember> memberships;
}

/// (시스템) 내 가입 요청 목록 수신.
final class OnboardingJoinRequestsChanged extends OnboardingIntent {
  const OnboardingJoinRequestsChanged(this.requests);

  final List<JoinRequest> requests;
}

/// (시스템) 실시간 구독 실패.
final class OnboardingStreamFailed extends OnboardingIntent {
  const OnboardingStreamFailed(this.message);

  final String message;
}
