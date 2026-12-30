import 'package:team_basket/domain/domain.dart';

/// 확인이 필요한 팀 관리 작업.
enum TeamConfirmAction {
  regenerateInviteCode,
  removeMember,
  transferOwnership,
  leaveTeam,
  deleteTeam,
}

/// 팀 관리 화면 사용자 액션·시스템 이벤트 (`sealed class`).
sealed class TeamIntent {
  const TeamIntent();
}

/// 화면 진입: 팀 정보·멤버·가입 요청 구독을 시작합니다.
final class TeamStarted extends TeamIntent {
  const TeamStarted();
}

/// 팀 데이터 스냅샷(팀 문서·내 역할)이 바뀌었습니다.
final class TeamSnapshotChanged extends TeamIntent {
  const TeamSnapshotChanged(this.snapshot);

  final TeamSnapshot snapshot;
}

final class TeamMembersChanged extends TeamIntent {
  const TeamMembersChanged(this.members);

  final List<TeamMember> members;
}

final class TeamRequestsChanged extends TeamIntent {
  const TeamRequestsChanged(this.requests);

  final List<JoinRequest> requests;
}

final class TeamStreamFailed extends TeamIntent {
  const TeamStreamFailed(this.message);

  final String message;
}

final class TeamAcceptRequested extends TeamIntent {
  const TeamAcceptRequested(this.request);

  final JoinRequest request;
}

final class TeamRejectRequested extends TeamIntent {
  const TeamRejectRequested(this.request);

  final JoinRequest request;
}

final class TeamCopyInviteCodeRequested extends TeamIntent {
  const TeamCopyInviteCodeRequested();
}

final class TeamRegenerateInviteCodeRequested extends TeamIntent {
  const TeamRegenerateInviteCodeRequested();
}

final class TeamRenameRequested extends TeamIntent {
  const TeamRenameRequested();
}

final class TeamRenameSubmitted extends TeamIntent {
  const TeamRenameSubmitted(this.name);

  final String name;
}

/// 같은 이름의 팀이 있다는 안내를 보고도 [name]으로 바꾸기로 했습니다.
final class TeamDuplicateRenameConfirmed extends TeamIntent {
  const TeamDuplicateRenameConfirmed(this.name);

  final String name;
}

final class TeamRemoveMemberRequested extends TeamIntent {
  const TeamRemoveMemberRequested(this.member);

  final TeamMember member;
}

final class TeamTransferOwnershipRequested extends TeamIntent {
  const TeamTransferOwnershipRequested(this.member);

  final TeamMember member;
}

final class TeamLeaveRequested extends TeamIntent {
  const TeamLeaveRequested();
}

final class TeamDeleteRequested extends TeamIntent {
  const TeamDeleteRequested();
}

/// 확인 다이얼로그에서 [action]을 승인했습니다.
final class TeamActionConfirmed extends TeamIntent {
  const TeamActionConfirmed(this.action, {this.member});

  final TeamConfirmAction action;

  /// 내보내기·위임 대상.
  final TeamMember? member;
}
