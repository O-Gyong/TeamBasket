import 'package:team_basket/domain/entities/entities.dart';

/// 역할별 팀 관리 권한 (`docs/team-data-design.md` 6장 매트릭스).
///
/// 화면은 이 판단으로 버튼을 보여 주거나 숨기고, 최종 판단은 보안 규칙(#20)이 합니다.
abstract final class TeamPermissions {
  /// 다른 사람의 항목을 삭제하려 할 때 보여 주는 안내.
  static const String deleteDeniedMessage =
      '본인이 작성한 항목만 삭제할 수 있습니다. 다른 사람의 항목은 팀장이 삭제할 수 있습니다.';

  /// 가입 요청 수락·거절.
  static bool canManageRequests(TeamRole? role) => role?.isStaff ?? false;

  /// 초대 코드 확인·재발급.
  static bool canManageInviteCode(TeamRole? role) => role?.isStaff ?? false;

  /// 팀 이름·로고 수정.
  static bool canEditTeam(TeamRole? role) => role?.isStaff ?? false;

  /// [actor]가 [target]을 내보낼 수 있는지. 자신과 팀장은 내보낼 수 없습니다.
  static bool canRemoveMember({
    required TeamRole? actor,
    required String actorUid,
    required TeamMember target,
  }) {
    if (target.uid == actorUid || target.role == TeamRole.owner) return false;
    return switch (actor) {
      TeamRole.owner => true,
      TeamRole.manager => target.role == TeamRole.member,
      _ => false,
    };
  }

  /// 팀장만 다른 멤버에게 팀장을 넘길 수 있습니다.
  static bool canTransferOwnership({
    required TeamRole? actor,
    required String actorUid,
    required TeamMember target,
  }) => actor == TeamRole.owner && target.uid != actorUid;

  /// 팀장은 위임하거나 팀을 삭제하기 전에는 나갈 수 없습니다.
  static bool canLeave(TeamRole? role) =>
      role != null && role != TeamRole.owner;

  /// 팀 삭제는 팀장만 합니다.
  static bool canDeleteTeam(TeamRole? role) => role == TeamRole.owner;
}

/// 멤버 목록 표시 순서: 팀장 → 운영진 → 팀원, 같은 역할은 먼저 가입한 순.
List<TeamMember> sortTeamMembers(Iterable<TeamMember> members) {
  int rank(TeamRole role) => switch (role) {
    TeamRole.owner => 0,
    TeamRole.manager => 1,
    TeamRole.member => 2,
  };
  final sorted = members.toList();
  sorted.sort((a, b) {
    final byRole = rank(a.role).compareTo(rank(b.role));
    if (byRole != 0) return byRole;
    final aj = a.joinedAt, bj = b.joinedAt;
    if (aj == null && bj == null) return 0;
    if (aj == null) return 1; // 방금 수락돼 서버 시각이 아직 없는 멤버는 맨 뒤
    if (bj == null) return -1;
    return aj.compareTo(bj);
  });
  return List.unmodifiable(sorted);
}
