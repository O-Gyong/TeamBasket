import 'package:equatable/equatable.dart';
import 'package:team_basket/domain/domain.dart';

/// 팀 관리 화면 단일 불변 상태 (#19).
class TeamState extends Equatable {
  const TeamState({
    required this.myUid,
    this.teamId,
    this.team,
    this.myRole,
    this.members = const [],
    this.requests = const [],
    this.isLoadingMembers = true,
    this.isBusy = false,
    this.loadError,
  });

  /// 로그인한 내 uid.
  final String myUid;

  /// 관리 중인 팀 ID (`null`이면 열린 팀 없음).
  final String? teamId;
  final Team? team;
  final TeamRole? myRole;

  /// 멤버 목록 (팀장 → 운영진 → 팀원).
  final List<TeamMember> members;

  /// 대기 중인 가입 요청 (팀장·운영진에게만 채워집니다).
  final List<JoinRequest> requests;
  final bool isLoadingMembers;

  /// 수락·내보내기 등 서버 작업이 진행 중인지 (버튼 중복 누름 방지).
  final bool isBusy;

  /// 멤버·요청 목록을 불러오지 못했을 때의 안내.
  final String? loadError;

  bool get canManageRequests => TeamPermissions.canManageRequests(myRole);
  bool get canManageInviteCode => TeamPermissions.canManageInviteCode(myRole);
  bool get canEditTeam => TeamPermissions.canEditTeam(myRole);
  bool get canLeave => TeamPermissions.canLeave(myRole);

  /// 팀 삭제 확인은 팀 이름 입력으로 하므로, 팀 문서가 아직 없으면 삭제할 수 없습니다.
  bool get canDeleteTeam =>
      TeamPermissions.canDeleteTeam(myRole) &&
      (team?.name.trim().isNotEmpty ?? false);

  bool canRemove(TeamMember member) => TeamPermissions.canRemoveMember(
    actor: myRole,
    actorUid: myUid,
    target: member,
  );

  bool canTransferTo(TeamMember member) => TeamPermissions.canTransferOwnership(
    actor: myRole,
    actorUid: myUid,
    target: member,
  );

  TeamState copyWith({
    String? teamId,
    Team? team,
    TeamRole? myRole,
    bool clearMyRole = false,
    List<TeamMember>? members,
    List<JoinRequest>? requests,
    bool? isLoadingMembers,
    bool? isBusy,
    String? loadError,
    bool clearLoadError = false,
  }) {
    return TeamState(
      myUid: myUid,
      teamId: teamId ?? this.teamId,
      team: team ?? this.team,
      myRole: clearMyRole ? null : (myRole ?? this.myRole),
      members: members ?? this.members,
      requests: requests ?? this.requests,
      isLoadingMembers: isLoadingMembers ?? this.isLoadingMembers,
      isBusy: isBusy ?? this.isBusy,
      loadError: clearLoadError ? null : (loadError ?? this.loadError),
    );
  }

  @override
  List<Object?> get props => [
    myUid,
    teamId,
    team,
    myRole,
    members,
    requests,
    isLoadingMembers,
    isBusy,
    loadError,
  ];
}

/// 화면에 보여 줄 멤버 이름.
String memberNameOf(String? displayName) {
  final name = displayName?.trim();
  return (name == null || name.isEmpty) ? '이름 없음' : name;
}
